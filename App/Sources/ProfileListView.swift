import MacTermXCore
import SwiftUI
import UniformTypeIdentifiers

struct ProfileListView: View {
    @ObservedObject var viewModel: ProfilesViewModel
    @Binding var selection: SerialProfile?
    @State private var exportingProfile: SerialProfile?
    @State private var showingImporter = false
    @State private var importError: String?
    @State private var movingProfile: SerialProfile?
    @State private var folderName = ""

    /// Profiles grouped by their folder (the first group tag). Unfiled
    /// profiles come last.
    private var folders: [(name: String, profiles: [SerialProfile])] {
        let grouped = Dictionary(grouping: viewModel.profiles) { $0.groupTags.first ?? "" }
        return grouped
            .map { (name: $0.key, profiles: $0.value.sorted { $0.name < $1.name }) }
            .sorted { lhs, rhs in
                if lhs.name.isEmpty != rhs.name.isEmpty { return rhs.name.isEmpty }
                return lhs.name < rhs.name
            }
    }

    var body: some View {
        List(selection: $selection) {
            ForEach(folders, id: \.name) { folder in
                Section(folder.name.isEmpty ? "Unfiled" : folder.name) {
                    ForEach(folder.profiles, id: \.id) { profile in
                        row(for: profile)
                    }
                }
            }
        }
        .overlay {
            if viewModel.profiles.isEmpty {
                EmptyStateView(
                    title: "No Saved Profiles",
                    systemImage: "tray",
                    message: "Connect to a port and save its settings as a profile."
                )
            }
        }
        .alert("Move to Folder", isPresented: Binding(get: { movingProfile != nil }, set: { if !$0 { movingProfile = nil } })) {
            TextField("Folder name (empty for none)", text: $folderName)
            Button("Move") {
                if let profile = movingProfile {
                    viewModel.setFolder(profile, folder: folderName)
                }
                movingProfile = nil
            }
            Button("Cancel", role: .cancel) { movingProfile = nil }
        } message: {
            Text("Profiles in the same folder are grouped together in the list.")
        }
        .toolbar {
            ToolbarItem {
                Button("Import Profile…", systemImage: "square.and.arrow.down") {
                    showingImporter = true
                }
            }
        }
        .fileExporter(
            isPresented: Binding(get: { exportingProfile != nil }, set: { if !$0 { exportingProfile = nil } }),
            document: exportingProfile.map { ProfileFileDocument(profile: $0) },
            contentType: .json,
            defaultFilename: exportingProfile.map { "\($0.name).json" } ?? "profile.json"
        ) { _ in }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            do {
                _ = try viewModel.importProfile(from: url)
            } catch {
                importError = String(describing: error)
            }
        }
        .alert("Import Failed", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK") { importError = nil }
        } message: {
            Text(importError ?? "")
        }
    }

    @ViewBuilder
    private func row(for profile: SerialProfile) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(profile.name)
            Text("\(profile.serial.baudRate) baud · \(profile.environment.rawValue)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .tag(profile)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(profile.name), \(profile.serial.baudRate) baud, \(profile.environment.rawValue)"))
        .swipeActions {
            Button("Delete", role: .destructive) {
                viewModel.delete(profile)
            }
        }
        .contextMenu {
            Button("Duplicate") { viewModel.duplicate(profile) }
            Button("Move to Folder…") {
                folderName = profile.groupTags.first ?? ""
                movingProfile = profile
            }
            Button("Export…") { exportingProfile = profile }
            Button("Delete", role: .destructive) { viewModel.delete(profile) }
        }
    }
}
