import Foundation
import Security

enum AuthToken {
    static private(set) var current = ""

    private static var tokenPath: String {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/clippy-token").path
    }

    static func generate() {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status != errSecSuccess {
            print("[clippy] Failed to generate secure random token (status: \(status))")
            return
        }
        current = bytes.map { String(format: "%02x", $0) }.joined()

        let dir = (tokenPath as NSString).deletingLastPathComponent
        do {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        } catch {
            print("[clippy] Failed to create token directory: \(error)")
        }
        FileManager.default.createFile(atPath: tokenPath, contents: current.data(using: .utf8))
        do {
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tokenPath)
        } catch {
            print("[clippy] Failed to set token file permissions: \(error)")
        }
    }

    static func cleanup() {
        try? FileManager.default.removeItem(atPath: tokenPath)
    }
}
