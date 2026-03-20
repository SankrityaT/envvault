import SwiftUI

struct UnlockView: View {
    @EnvironmentObject var viewModel: AppViewModel
    @State private var password = ""
    @State private var showPasswordField = false

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            VStack(spacing: 16) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)

                Text("EnvVault")
                    .font(.system(size: 32, weight: .bold, design: .rounded))

                Text("Your environment variables, secured.")
                    .font(.system(size: 14, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 16) {
                Button(action: {
                    Task { await viewModel.unlockWithBiometrics() }
                }) {
                    Label("Unlock with Touch ID", systemImage: "touchid")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: 280)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button(action: { withAnimation { showPasswordField.toggle() } }) {
                    Text("Use Master Password")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                if showPasswordField {
                    HStack(spacing: 8) {
                        SecureField("Master Password", text: $password)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 240)
                            .onSubmit { viewModel.unlockWithPassword(password) }

                        Button("Unlock") {
                            viewModel.unlockWithPassword(password)
                        }
                        .buttonStyle(.bordered)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .task {
            await viewModel.unlockWithBiometrics()
        }
    }
}
