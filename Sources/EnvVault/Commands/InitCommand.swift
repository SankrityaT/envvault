import ArgumentParser
import EnvVaultCore
import Foundation

struct InitCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "init",
        abstract: "Set up EnvVault and master password"
    )

    @Option(name: .long, help: "Directories to scan for projects (comma-separated)")
    var scanRoots: String?

    mutating func run() throws {
        let vaultPath = NSString(string: "~/.envvault").expandingTildeInPath
        let fm = FileManager.default

        if fm.fileExists(atPath: (vaultPath as NSString).appendingPathComponent("vault.json")) {
            print("EnvVault is already initialized at \(vaultPath)")
            return
        }

        try fm.createDirectory(atPath: vaultPath, withIntermediateDirectories: true)

        print("Set a master password for EnvVault:")
        guard let password = readSecureLine(), !password.isEmpty else {
            print("Error: Could not read password")
            throw ExitCode.failure
        }
        print("Confirm password:")
        guard let confirm = readSecureLine(), confirm == password else {
            print("Error: Passwords don't match")
            throw ExitCode.failure
        }

        let auth = AuthManager(vaultPath: "~/.envvault")
        try auth.setMasterPassword(password)

        var roots: [String] = []
        if let scanRoots = scanRoots {
            roots = scanRoots.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        }
        let config = VaultConfig(scanRoots: roots)
        let configPath = (vaultPath as NSString).appendingPathComponent("config.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        let data = try encoder.encode(config)
        try data.write(to: URL(fileURLWithPath: configPath))

        let _ = VaultStore(vaultPath: vaultPath)

        print("EnvVault initialized at \(vaultPath)")
        if !roots.isEmpty {
            print("Scan roots: \(roots.joined(separator: ", "))")
        }
        print("Run 'envvault add <path>' or 'envvault scan' to import projects.")
    }

    private func readSecureLine() -> String? {
        let password = String(cString: getpass(""))
        return password.isEmpty ? nil : password
    }
}
