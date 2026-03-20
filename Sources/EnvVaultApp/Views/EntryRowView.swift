import SwiftUI
import EnvVaultCore
import AppKit

struct EntryRowView: View {
    let entry: VaultEntry
    var onUpdate: ((String) -> Void)?
    var onDelete: (() -> Void)?

    @State private var isRevealed = false
    @State private var isCopied = false
    @State private var isEditing = false
    @State private var editValue = ""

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

            if isEditing {
                TextField("Value", text: $editValue, onCommit: {
                    commitEdit()
                })
                .font(.system(size: 13, design: .monospaced))
                .textFieldStyle(.plain)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .padding(.horizontal, 4)
                .onExitCommand { cancelEdit() }
            } else {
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
                    .onTapGesture(count: 2) {
                        startEditing()
                    }
            }

            HStack(spacing: 4) {
                if isCopied {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.green)
                        .transition(.scale.combined(with: .opacity))
                }

                if isEditing {
                    Button(action: { commitEdit() }) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(.green)
                    }
                    .buttonStyle(.plain)
                    .help("Save")

                    Button(action: { cancelEdit() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Cancel")
                } else {
                    Button(action: { startEditing() }) {
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Edit value")

                    Button(action: { isRevealed.toggle() }) {
                        Image(systemName: isRevealed ? "eye.slash" : "eye")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(isRevealed ? "Hide value" : "Reveal value")
                }
            }
            .frame(width: 64)
            .padding(.trailing, 8)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .contextMenu {
            Button("Copy Key") { copyToClipboard(entry.key) }
            Button("Copy Value") { copyToClipboard(entry.value) }
            Divider()
            Button("Edit Value") { startEditing() }
            Button(isRevealed ? "Hide Value" : "Reveal Value") {
                isRevealed.toggle()
            }
            if onDelete != nil {
                Divider()
                Button("Delete", role: .destructive) { onDelete?() }
            }
        }
    }

    private func startEditing() {
        editValue = entry.value
        isRevealed = true
        isEditing = true
    }

    private func commitEdit() {
        if editValue != entry.value {
            onUpdate?(editValue)
        }
        isEditing = false
    }

    private func cancelEdit() {
        isEditing = false
    }

    private func copyToClipboard(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
    }
}
