import Foundation
import LocalAuthentication
import CryptoKit

public enum AuthError: Error, LocalizedError {
    case biometricNotAvailable
    case biometricFailed(String)
    case passwordNotSet
    case wrongPassword
    case sessionExpired

    public var errorDescription: String? {
        switch self {
        case .biometricNotAvailable: return "Touch ID is not available"
        case .biometricFailed(let msg): return "Biometric auth failed: \(msg)"
        case .passwordNotSet: return "Master password not set. Run 'envvault init' first."
        case .wrongPassword: return "Incorrect master password"
        case .sessionExpired: return "Session expired, please authenticate again"
        }
    }
}

public final class AuthManager {
    private let keychain: KeychainManager
    private let sessionTimeout: TimeInterval
    private let sessionFilePath: String
    private static let passwordHashKey = "master-password-hash"
    private static let saltKey = "master-password-salt"

    public init(keychain: KeychainManager = KeychainManager(), sessionTimeout: TimeInterval = 300, vaultPath: String = "~/.envvault") {
        self.keychain = keychain
        self.sessionTimeout = sessionTimeout
        let expanded = NSString(string: vaultPath).expandingTildeInPath
        self.sessionFilePath = (expanded as NSString).appendingPathComponent(".session")
    }

    public var isPasswordSet: Bool {
        (try? keychain.load(key: Self.passwordHashKey)) != nil
    }

    public func setMasterPassword(_ password: String) throws {
        let salt = generateSalt()
        let hash = hashPassword(password, salt: salt)
        try keychain.save(key: Self.saltKey, data: salt)
        try keychain.save(key: Self.passwordHashKey, data: hash)
    }

    public func verifyPassword(_ password: String) throws -> Bool {
        let salt = try keychain.load(key: Self.saltKey)
        let storedHash = try keychain.load(key: Self.passwordHashKey)
        let inputHash = hashPassword(password, salt: salt)
        return inputHash == storedHash
    }

    public func authenticateWithBiometrics() async throws {
        let context = LAContext()
        var error: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            throw AuthError.biometricNotAvailable
        }

        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: "Unlock EnvVault"
            )
            if success {
                try updateSession()
            }
        } catch {
            throw AuthError.biometricFailed(error.localizedDescription)
        }
    }

    public func authenticateWithPassword(_ password: String) throws {
        guard isPasswordSet else { throw AuthError.passwordNotSet }
        guard try verifyPassword(password) else { throw AuthError.wrongPassword }
        try updateSession()
    }

    public var hasValidSession: Bool {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: sessionFilePath)),
              let timestamp = String(data: data, encoding: .utf8),
              let time = Double(timestamp) else {
            return false
        }
        return Date().timeIntervalSince1970 - time < sessionTimeout
    }

    private func updateSession() throws {
        let dir = (sessionFilePath as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let timestamp = String(Date().timeIntervalSince1970)
        try timestamp.write(toFile: sessionFilePath, atomically: true, encoding: .utf8)
    }

    private func generateSalt() -> Data {
        var salt = Data(count: 32)
        _ = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }
        return salt
    }

    private func hashPassword(_ password: String, salt: Data) -> Data {
        let passwordData = Data(password.utf8)
        let combined = salt + passwordData
        var hash = combined
        for _ in 0..<100_000 {
            hash = Data(SHA256.hash(data: hash))
        }
        return hash
    }
}
