import Foundation
import CryptoKit

public struct ExportBundle: Codable {
    public var projects: [VaultProject]
    public var entries: [VaultEntry]

    public init(projects: [VaultProject], entries: [VaultEntry]) {
        self.projects = projects
        self.entries = entries
    }
}

public enum ExportError: Error, LocalizedError {
    case encryptionFailed
    case decryptionFailed
    case wrongPassword
    case invalidFormat

    public var errorDescription: String? {
        switch self {
        case .encryptionFailed: return "Failed to encrypt vault data"
        case .decryptionFailed: return "Failed to decrypt vault data"
        case .wrongPassword: return "Wrong password for import file"
        case .invalidFormat: return "Invalid export file format"
        }
    }
}

public enum ExportManager {
    public static func export(bundle: ExportBundle, to path: String, password: String) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let plaintext = try encoder.encode(bundle)

        // Generate random salt and store it with the ciphertext
        var salt = Data(count: 32)
        _ = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }

        let key = deriveKey(from: password, salt: salt)
        let nonce = AES.GCM.Nonce()
        let sealed = try AES.GCM.seal(plaintext, using: key, nonce: nonce)

        guard let combined = sealed.combined else {
            throw ExportError.encryptionFailed
        }

        // File format: [32 bytes salt][rest is AES-GCM combined]
        let output = salt + combined
        try output.write(to: URL(fileURLWithPath: path))
    }

    public static func importBundle(from path: String, password: String) throws -> ExportBundle {
        let data = try Data(contentsOf: URL(fileURLWithPath: path))

        guard data.count > 32 else {
            throw ExportError.invalidFormat
        }

        let salt = data.prefix(32)
        let ciphertext = data.dropFirst(32)

        let key = deriveKey(from: password, salt: Data(salt))

        do {
            let sealedBox = try AES.GCM.SealedBox(combined: ciphertext)
            let plaintext = try AES.GCM.open(sealedBox, using: key)

            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(ExportBundle.self, from: plaintext)
        } catch CryptoKitError.authenticationFailure {
            throw ExportError.wrongPassword
        } catch is DecodingError {
            throw ExportError.invalidFormat
        }
    }

    private static func deriveKey(from password: String, salt: Data) -> SymmetricKey {
        // HKDF key derivation with salt
        let passwordData = Data(password.utf8)
        let inputKey = SymmetricKey(data: passwordData)
        let derivedKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: inputKey,
            salt: salt,
            info: Data("com.envvault.export".utf8),
            outputByteCount: 32
        )
        return derivedKey
    }
}
