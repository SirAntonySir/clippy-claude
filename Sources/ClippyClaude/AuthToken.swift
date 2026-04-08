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
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        current = bytes.map { String(format: "%02x", $0) }.joined()

        let dir = (tokenPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: tokenPath, contents: current.data(using: .utf8))
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tokenPath)
    }

    static func cleanup() {
        try? FileManager.default.removeItem(atPath: tokenPath)
    }
}
