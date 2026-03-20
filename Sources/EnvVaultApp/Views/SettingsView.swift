import SwiftUI
import EnvVaultCore

struct SettingsView: View {
    @EnvironmentObject var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var scanRoots = ""

    var body: some View {
        VStack(spacing: 24) {
            Text("Settings")
                .font(.system(size: 18, weight: .bold, design: .rounded))

            VStack(alignment: .leading, spacing: 8) {
                Text("Scan Roots")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                Text("Directories to scan for projects (one per line)")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.secondary)

                TextEditor(text: $scanRoots)
                    .font(.system(size: 13, design: .monospaced))
                    .frame(height: 100)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                    )
            }

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save") {
                    saveSettings()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 420)
        .onAppear { loadSettings() }
    }

    private func loadSettings() {
        let configPath = NSString(string: "~/.envvault/config.json").expandingTildeInPath
        if let data = try? Data(contentsOf: URL(fileURLWithPath: configPath)),
           let config = try? JSONDecoder().decode(VaultConfig.self, from: data) {
            scanRoots = config.scanRoots.joined(separator: "\n")
        }
    }

    private func saveSettings() {
        let roots = scanRoots.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let config = VaultConfig(scanRoots: roots)
        let configPath = NSString(string: "~/.envvault/config.json").expandingTildeInPath
        if let data = try? JSONEncoder().encode(config) {
            try? data.write(to: URL(fileURLWithPath: configPath))
        }
    }
}
