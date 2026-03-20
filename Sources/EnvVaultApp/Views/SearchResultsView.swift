import SwiftUI
import EnvVaultCore

struct SearchResultsView: View {
    @EnvironmentObject var viewModel: AppViewModel
    @State private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 14))

                TextField("Search keys and values across all projects...", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, design: .rounded))
                    .onSubmit { performSearch() }
                    .onChange(of: query) { _ in performSearch() }

                if !query.isEmpty {
                    Button(action: { query = ""; viewModel.searchResults = [] }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(.bar)

            Divider()

            if viewModel.searchResults.isEmpty && !query.isEmpty {
                emptyState(icon: "magnifyingglass", text: "No results for \"\(query)\"")
            } else if viewModel.searchResults.isEmpty {
                emptyState(icon: "magnifyingglass", text: "Search across all projects")
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(viewModel.searchResults) { entry in
                            VStack(alignment: .leading, spacing: 4) {
                                let projectName = viewModel.projects.first { $0.id == entry.projectId }?.displayName ?? "Unknown"
                                HStack(spacing: 6) {
                                    Text(projectName)
                                        .font(.system(size: 11, weight: .medium, design: .rounded))
                                        .foregroundStyle(.blue)
                                    FileBadge(name: entry.sourceFile)
                                }
                                .padding(.leading, 12)
                                .padding(.top, 8)

                                EntryRowView(entry: entry)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
        }
        .background(.background)
    }

    private func emptyState(icon: String, text: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text(text)
                .font(.system(size: 14, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func performSearch() {
        viewModel.searchQuery = query
        viewModel.performSearch()
    }
}
