import SwiftUI
import EnvVaultCore
import AppKit

struct EntryRowView: View {
    let entry: VaultEntry
    @State private var isRevealed = false
    @State private var isCopied = false

    var maskedValue: String {
        if entry.value.count <= 4 {
            return String(repeating: "\u{2022}", count: entry.value.count)
        }
        return String(entry.value.prefix(2)) + String(repeating: "\u{2022}", count: min(entry.value.count - 2, 20))
    }

    var body: some View {
        HStack(spacing: 0) {
            Text(entry.key)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(.primary)
                .frame(minWidth: 180, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)

            Text("=")
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(.quaternary)

            Text(isRevealed ? entry.value : maskedValue)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(isRevealed ? .primary : .secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
                .onTapGesture {
                    copyToClipboard(entry.value)
                    withAnimation(.easeInOut(duration: 0.15)) { isCopied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        withAnimation { isCopied = false }
                    }
                }

            HStack(spacing: 4) {
                if isCopied {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.green)
                        .transition(.scale.combined(with: .opacity))
                }

                Button(action: { isRevealed.toggle() }) {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(isRevealed ? "Hide value" : "Reveal value")
            }
            .frame(width: 52)
            .padding(.trailing, 8)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .contextMenu {
            Button("Copy Key") { copyToClipboard(entry.key) }
            Button("Copy Value") { copyToClipboard(entry.value) }
            Divider()
            Button(isRevealed ? "Hide Value" : "Reveal Value") {
                isRevealed.toggle()
            }
        }
    }

    private func copyToClipboard(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
    }
}
