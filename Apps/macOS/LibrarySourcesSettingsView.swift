import SwiftUI
import AppKit
import RebornZuneCore

@MainActor
struct LibrarySourcesSettingsView: View {
    let library: LibraryCoordinator
    @State private var sourceToRemove: LibrarySourceState?
    @State private var operationError: String?

    var body: some View {
        Form {
            Section {
                if library.sources.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        ResonantText("No Library Sources", style: .title2)
                        ResonantText("Add a folder to build your Library. Reborn Zune never recreates a removed source automatically.", style: .body, color: ResonantColors.ink2)
                        ResonantButton("Add Library Source…", variant: .secondary, size: .s, action: addSource)
                    }
                    .padding(.vertical, 8)
                } else {
                    ForEach(library.sources) { source in
                        sourceRow(source)
                    }
                }
            } header: {
                ResonantText("Library Sources", style: .labelM, color: ResonantColors.ink2)
            } footer: {
                ResonantText("Every source is scanned recursively. Sources cannot contain or overlap one another.", style: .body, color: ResonantColors.ink2)
            }

            Section {
                HStack {
                    ResonantButton("Add Library Source…", variant: .secondary, size: .s, action: addSource)
                        .disabled(library.isScanning)
                    Spacer()
                    ResonantButton("Scan All Sources Now", variant: .secondary, size: .s) {
                        Task { await library.refresh() }
                    }
                    .disabled(library.isScanning || library.sources.isEmpty)
                }
                if library.isScanning {
                    HStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.small)
                        ResonantText("Discovered \(library.discoveredTrackCount) tracks", style: .numeric, color: ResonantColors.ink2)
                        Spacer()
                        ResonantButton("Cancel", variant: .ghost, size: .s) { library.cancelScan() }
                    }
                }
                if let scanError = library.scanError {
                    HStack(alignment: .top) {
                        ResonantText(scanError, style: .body, color: ResonantColors.danger)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        ResonantButton("Retry", variant: .ghost, size: .s) { Task { await library.retry() } }
                            .disabled(library.isScanning)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 640, height: 460)
        .alert("Remove Library Source?", isPresented: removalBinding, presenting: sourceToRemove) { source in
            Button("Cancel", role: .cancel) {}
            Button("Remove Source", role: .destructive) {
                Task {
                    do { try await library.removeSource(source.path) }
                    catch { operationError = error.localizedDescription }
                }
            }
        } message: { source in
            ResonantText("This removes \(source.path), its tracks, and linked app data from Reborn Zune. Audio files on disk are not deleted.", style: .body)
        }
        .alert("Library Source", isPresented: errorBinding) {
            Button("OK") {}
        } message: {
            ResonantText(operationError ?? "", style: .body)
        }
    }

    private func sourceRow(_ source: LibrarySourceState) -> some View {
        let availability = source.isAvailable ? "Available" : "Unavailable"
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                ResonantText(source.path, style: .body)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                ResonantText("\(availability) · \(source.committedTrackCount) tracks", style: .numeric, color: source.isAvailable ? ResonantColors.ink2 : ResonantColors.accent)
            }
            Spacer(minLength: 16)
            if library.sourcePathsRequiringAuthorization.contains(source.path) || !source.isAvailable {
                ResonantButton("Grant Access…", variant: .ghost, size: .s) { grantAccess(to: source) }
                    .disabled(library.isScanning)
            }
            ResonantButton("Remove…", variant: .ghost, size: .s, role: .destructive) {
                sourceToRemove = source
            }
            .disabled(library.isScanning)
        }
        .padding(.vertical, 6)
    }

    private var removalBinding: Binding<Bool> {
        Binding(get: { sourceToRemove != nil }, set: { if !$0 { sourceToRemove = nil } })
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { operationError != nil }, set: { if !$0 { operationError = nil } })
    }

    private func grantAccess(to source: LibrarySourceState) {
        MacLibraryAuthorization.requestAccess(to: source.path, library: library) {
            operationError = $0
        }
    }

    private func addSource() {
        let panel = NSOpenPanel()
        panel.title = "Add Library Source"
        panel.prompt = "Add Source"
        panel.message = "Choose a folder to scan recursively."
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do { try await library.addSource(url) }
                catch { operationError = error.localizedDescription }
            }
        }
    }
}
