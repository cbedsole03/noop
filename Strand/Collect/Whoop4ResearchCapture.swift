import Foundation
import Combine

/// Passive, bounded research recording. Does not change any strap settings or normal ingestion.
/// All data stays in the app container until an explicit local USB export.
@MainActor
final class Whoop4ResearchCapture: ObservableObject {
    static let shared = Whoop4ResearchCapture()
    static let byteLimit = 256 * 1024 * 1024
    static let durations = [1, 8, 24, 72]

    @Published private(set) var active = false
    @Published private(set) var files: [URL] = []
    @Published private(set) var status = "Not recording"
    @Published private(set) var recordedBytes = 0
    @Published private(set) var frameCount = 0
    private var count = 0
    private var pending = Data()
    private var handle: FileHandle?
    private var deadline: Date?
    private var worker: Task<Void, Never>?
    private var writtenBytes = 0
    private var activeFile: URL?

    private init() {}

    private func protectedDirectory(_ url: URL) throws -> URL {
        var dir = url
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        #if os(iOS)
        try fm.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                             ofItemAtPath: dir.path)
        #endif
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try dir.setResourceValues(values)
        return dir
    }

    private func captureDirectory() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        return try protectedDirectory(base.appendingPathComponent("OpenWhoop/Whoop4Research", isDirectory: true))
    }

    func reload() {
        do {
            files = try FileManager.default.contentsOfDirectory(at: captureDirectory(),
                        includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "jsonl" }
                .sorted { $0.lastPathComponent > $1.lastPathComponent }
        } catch { status = "Cannot access capture directory: \(error.localizedDescription)" }
    }

    func start(hours: Int) {
        guard !active, Self.durations.contains(hours) else { return }
        var created: URL?
        do {
            let now = Date()
            let name = "noop-whoop4-\(Int(now.timeIntervalSince1970))-\(UUID().uuidString).jsonl"
            var url = try captureDirectory().appendingPathComponent(name)
            guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
                throw CocoaError(.fileWriteUnknown)
            }
            created = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
            #if os(iOS)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                                   ofItemAtPath: url.path)
            #endif
            handle = try FileHandle(forWritingTo: url)
            activeFile = url
            pending.removeAll(keepingCapacity: true)
            writtenBytes = 0
            recordedBytes = 0
            count = 0
            frameCount = 0
            deadline = now.addingTimeInterval(Double(hours) * 3600)
            active = true
            status = "Recording locally"
            append(["kind": "start", "schema": 1, "family": "whoop4", "hours": hours,
                    "byte_limit": Self.byteLimit, "build": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"], now: now)
            if !active { return }
            worker = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
                    guard let self, self.active else { return }
                    if let deadline = self.deadline, Date() >= deadline {
                        self.stop(reason: "time limit reached")
                        return
                    }
                    self.flush()
                }
            }
        } catch {
            try? handle?.close()
            handle = nil
            activeFile = nil
            if let created { try? FileManager.default.removeItem(at: created) }
            active = false
            status = "Cannot start: \(error.localizedDescription)"
        }
    }

    func record(kind: String, data: Data, characteristic: String) {
        guard active else { return }
        append(["kind": kind, "characteristic": characteristic,
                "base64": data.base64EncodedString(), "length": data.count])
    }

    func recordFrame(_ bytes: [UInt8], characteristic: String, historical: Bool) {
        guard active else { return }
        count += 1
        append(["kind": "frame", "characteristic": characteristic, "historical": historical,
                "base64": Data(bytes).base64EncodedString(), "length": bytes.count])
    }

    func marker(_ text: String) {
        guard active else { return }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        append(["kind": "marker", "text": String(clean.prefix(500))])
        flush()
    }

    private func line(_ record: [String: Any], now: Date) throws -> Data {
        var row = record
        row["received_at_ms"] = Int64(now.timeIntervalSince1970 * 1000)
        var data = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
        data.append(0x0A)
        return data
    }

    private func append(_ record: [String: Any], now: Date = Date()) {
        guard active else { return }
        if let deadline, now >= deadline { stop(reason: "time limit reached"); return }
        do {
            let data = try line(record, now: now)
            // Reserve space for the stop record. Never evict old sessions automatically.
            guard writtenBytes + pending.count + data.count <= Self.byteLimit - 1024 else {
                stop(reason: "storage limit reached")
                return
            }
            pending.append(data)
            if pending.count >= 64 * 1024 { flush() }
        } catch { finish(error: error) }
    }

    private func flush() {
        guard active, let handle else { return }
        do {
            if !pending.isEmpty {
                try handle.write(contentsOf: pending)
                writtenBytes += pending.count
                pending.removeAll(keepingCapacity: true)
            }
            recordedBytes = writtenBytes
            frameCount = count
        } catch { finish(error: error) }
    }

    func stop(reason: String = "user stopped") {
        guard active else { return }
        do {
            let end = try line(["kind": "stop", "reason": reason, "frames_seen": count], now: Date())
            if writtenBytes + pending.count + end.count <= Self.byteLimit { pending.append(end) }
            flush()
            guard active else { return }
            try handle?.synchronize()
            try handle?.close()
            handle = nil
            active = false
            activeFile = nil
            worker?.cancel()
            worker = nil
            deadline = nil
            status = "Stopped: \(reason)"
            reload()
        } catch { finish(error: error) }
    }

    private func finish(error: Error) {
        try? handle?.close()
        handle = nil
        pending.removeAll()
        active = false
        activeFile = nil
        worker?.cancel()
        worker = nil
        deadline = nil
        status = "Capture stopped with an error; file may be incomplete: \(error.localizedDescription)"
        reload()
    }

    /// USB File Sharing is already enabled in upstream project.yml. Never invoke a network share sheet.
    func exportForUSB(_ source: URL) {
        guard source != activeFile, files.contains(source) else { return }
        var created: URL?
        do {
            let docs = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
            var target = try protectedDirectory(docs.appendingPathComponent("NOOPResearch", isDirectory: true))
                .appendingPathComponent(source.lastPathComponent)
            if FileManager.default.fileExists(atPath: target.path) {
                status = "Already exported: Documents/NOOPResearch/\(target.lastPathComponent)"
                return
            }
            created = target
            try FileManager.default.copyItem(at: source, to: target)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try target.setResourceValues(values)
            status = "Exported to Documents/NOOPResearch/\(target.lastPathComponent)"
        } catch {
            if let created { try? FileManager.default.removeItem(at: created) }
            status = "Export failed: \(error.localizedDescription)"
        }
    }

    func deleteSource(_ source: URL) {
        guard source != activeFile, files.contains(source) else { return }
        do {
            try FileManager.default.removeItem(at: source)
            status = "Deleted private capture. Any USB export copy remains until separately removed."
            reload()
        } catch { status = "Delete failed: \(error.localizedDescription)" }
    }
}
