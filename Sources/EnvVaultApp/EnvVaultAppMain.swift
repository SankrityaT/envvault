import SwiftUI
import EnvVaultCore

@main
struct EnvVaultApp: App {
    @StateObject private var viewModel = AppViewModel()

    var body: some Scene {
        WindowGroup {
            Group {
                if viewModel.isUnlocked {
                    ContentView()
                        .environmentObject(viewModel)
                } else {
                    UnlockView()
                        .environmentObject(viewModel)
                }
            }
            .frame(minWidth: 800, minHeight: 500)
        }
        .defaultSize(width: 1000, height: 650)
    }
}

struct ContentView: View {
    @EnvironmentObject var viewModel: AppViewModel
    @State private var showingSearch = false

    var body: some View {
        NavigationSplitView {
            SidebarView()
        } detail: {
            if showingSearch {
                SearchResultsView()
            } else if viewModel.selectedProject != nil {
                ProjectDetailView()
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)
                    Text("Select a project")
                        .font(.system(size: 18, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                Button(action: { showingSearch.toggle() }) {
                    Image(systemName: showingSearch ? "magnifyingglass.circle.fill" : "magnifyingglass")
                }
                .keyboardShortcut("f", modifiers: .command)
                .help("Search")

                if let projectId = viewModel.selectedProjectId {
                    Button(action: { viewModel.syncProject(projectId) }) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                    .help("Sync from disk")

                    Button(action: { viewModel.restoreProject(projectId) }) {
                        Image(systemName: "arrow.down.doc")
                    }
                    .help("Restore to disk")
                }

                Button(action: { viewModel.showingSettings = true }) {
                    Image(systemName: "gear")
                }
                .help("Settings")
            }
        }
        .sheet(isPresented: $viewModel.showingSettings) {
            SettingsView()
                .environmentObject(viewModel)
        }
        .alert("Error", isPresented: .init(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
}
