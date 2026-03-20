import SwiftUI
import EnvVaultCore

struct SidebarView: View {
    @EnvironmentObject var viewModel: AppViewModel
    @State private var showingAddPanel = false

    var body: some View {
        List(selection: $viewModel.selectedProjectId) {
            Section {
                ForEach(viewModel.projects) { project in
                    ProjectRow(project: project)
                        .tag(project.id)
                        .contextMenu {
                            Button("Sync from Disk") { viewModel.syncProject(project.id) }
                            Button("Restore to Disk") { viewModel.restoreProject(project.id) }
                            Divider()
                            Button("Remove", role: .destructive) {
                                viewModel.removeProject(project.id)
                            }
                        }
                }
            } header: {
                HStack {
                    Text("Projects")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                    Spacer()
                    Text("\(viewModel.projects.count)")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .listStyle(.sidebar)
        .onChange(of: viewModel.selectedProjectId) { newValue in
            if let id = newValue {
                viewModel.loadEntries(for: id)
            }
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button(action: { showingAddPanel = true }) {
                    Image(systemName: "plus")
                }
                .help("Add project")
            }
        }
        .fileImporter(
            isPresented: $showingAddPanel,
            allowedContentTypes: [.folder]
        ) { result in
            if case .success(let url) = result {
                viewModel.addProject(at: url.path)
            }
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 250)
    }
}

struct ProjectRow: View {
    let project: VaultProject

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: project.folderExists ? "folder.fill" : "folder.badge.questionmark")
                .foregroundStyle(project.folderExists ? .blue : .orange)
                .font(.system(size: 14))

            VStack(alignment: .leading, spacing: 2) {
                Text(project.displayName)
                    .font(.system(.body, design: .rounded, weight: .medium))
                    .lineLimit(1)

                Text(project.trackedFiles.joined(separator: "  "))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}
