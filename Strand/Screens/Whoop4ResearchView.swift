import SwiftUI
import StrandDesign

struct Whoop4ResearchView: View {
    @EnvironmentObject private var live: LiveState
    @StateObject private var capture = Whoop4ResearchCapture.shared
    @State private var hours = 8
    @State private var marker = ""
    @State private var deleteCandidate: URL?

    var body: some View {
        ScreenScaffold(title: "WHOOP 4 Research", subtitle: "Temporary local packet capture") {
            VStack(alignment: .leading, spacing: NoopMetrics.sectionSpacing) {
                NoopCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(capture.status).font(StrandFont.subhead)
                        Text("Passive capture records incoming BLE notifications and reassembled frames. It does not enable additional sensors. Stops after the selected duration or 256 MiB per session. iOS suspension or termination may interrupt capture; missing data is not filled in.")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                        Picker("Maximum duration", selection: $hours) {
                            ForEach(Whoop4ResearchCapture.durations, id: \.self) { value in
                                Text("\(value) hours").tag(value)
                            }
                        }
                        .disabled(capture.active)
                        if capture.active {
                            Text("\(capture.frameCount) frames · \(capture.recordedBytes / 1024) KiB written")
                                .font(StrandFont.caption)
                            TextField("Activity or reference reading", text: $marker)
                            Button("Add timestamped marker") { capture.marker(marker); marker = "" }
                                .disabled(marker.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            Button("Stop recording", role: .destructive) { capture.stop() }
                        } else {
                            Button("Start passive recording") { capture.start(hours: hours) }
                                .disabled(!live.connected || !live.bonded)
                        }
                        Text("Keep captures private: raw packets may include identifiers, health data and protocol secrets. Export only by deliberate action. Do not upload raw files to GitHub.")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                }
                NoopCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Local captures").font(StrandFont.headline)
                        Text("Stop recording before export or deletion. USB copies appear in the NOOP Documents/NOOPResearch folder. Remove the export copy separately after transferring it to your PC.")
                            .font(StrandFont.caption)
                        ForEach(capture.files, id: \.self) { file in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(file.lastPathComponent).font(StrandFont.caption)
                                Button("Export for USB") { capture.exportForUSB(file) }
                                    .disabled(capture.active)
                                Button("Delete private capture", role: .destructive) { deleteCandidate = file }
                                    .disabled(capture.active)
                            }
                        }
                    }
                }
            }
        }
        .onAppear { capture.reload() }
        .confirmationDialog("Delete private capture?", isPresented: Binding(
            get: { deleteCandidate != nil }, set: { if !$0 { deleteCandidate = nil } }
        ), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let file = deleteCandidate { capture.deleteSource(file) }
                deleteCandidate = nil
            }
            Button("Cancel", role: .cancel) { deleteCandidate = nil }
        } message: {
            Text("This deletes the selected recording, not your normal biometric history or exported copy.")
        }
    }
}
