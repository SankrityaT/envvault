import SwiftUI
import EnvVaultCore

struct ProjectDetailView: View {
    @EnvironmentObject var viewModel: AppViewModel

    var groupedEntries: [(String, [VaultEntry])] {
        let grouped = Dictionary(grouping: viewModel.entries, by: { $0.sourceFile })
        return grouped.sorted { $0.key < $1.key }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let project = viewModel.selectedProject {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(project.displayName)
                            .font(.system(size: 24, weight: .bold, design: .rounded))

                        HStack(spacing: 12) {
                            Label(project.folderPath, systemImage: "folder")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                            if !project.folderExists {
                                Label("Missing", systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                    .padding(.bottom, 8)

                    ForEach(groupedEntries, id: \.0) { fileName, fileEntries in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                FileBadge(name: fileName)
                                Spacer()
                                Text("\(fileEntries.count) entries")
                                    .font(.system(size: 11, design: .rounded))
                                    .foregroundStyle(.tertiary)
                            }

                            VStack(spacing: 1) {
                                ForEach(fileEntries.sorted(by: { $0.key < $1.key })) { entry in
                                    EntryRowView(
                                        entry: entry,
                                        onUpdate: { newValue in viewModel.updateEntry(entry, newValue: newValue) },
                                        onDelete: { viewModel.deleteEntry(entry) }
                                    )
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }

                    if viewModel.entries.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "tray")
                                .font(.system(size: 32))
                                .foregroundStyle(.tertiary)
                            Text("No entries")
                                .font(.system(size: 14, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 48)
                    }
                }
            }
            .padding(24)
        }
        .background(.background)
    }
}

struct FileBadge: View {
    let name: String

    var color: Color {
        switch name {
        case ".env": return .blue
        case ".env.local": return .green
        case ".env.development": return .orange
        case ".env.production": return .red
        case ".env.test", ".env.testing": return .purple
        case ".env.staging": return .yellow
        default: return .gray
        }
    }

    var body: some View {
        Text(name)
            .font(.system(size: 12, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color.opacity(0.12))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }
}
