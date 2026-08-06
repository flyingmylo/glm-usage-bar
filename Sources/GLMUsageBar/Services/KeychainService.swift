import Foundation

/// Stores the API key in a local config file instead of the Keychain.
///
/// Rationale: the Keychain ties item access to the app's code signature.
/// With an ad-hoc signature (which changes on every rebuild) macOS prompts
/// for the login password each time. A plain local file has no such coupling,
/// so the key survives rebuilds with zero prompts. The file is stored under
/// the user's own Application Support directory with 0600 permissions.
enum KeychainService {
    private static let appName = "GLMUsageBar"
    private static let fileName = "config.json"

    private static var configURL: URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        let dir = base.appendingPathComponent(appName, isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent(fileName)
    }

    private struct Config: Codable {
        var apiKey: String?
    }

    @discardableResult
    static func save(apiKey: String) -> Bool {
        var cfg = loadConfig()
        cfg.apiKey = apiKey
        return writeConfig(cfg)
    }

    static func load() -> String? {
        loadConfig().apiKey
    }

    @discardableResult
    static func delete() -> Bool {
        var cfg = loadConfig()
        let existed = cfg.apiKey != nil
        cfg.apiKey = nil
        writeConfig(cfg)
        return existed
    }

    private static func loadConfig() -> Config {
        guard let data = try? Data(contentsOf: configURL) else { return Config() }
        return (try? JSONDecoder().decode(Config.self, from: data)) ?? Config()
    }

    private static func writeConfig(_ cfg: Config) -> Bool {
        guard let data = try? JSONEncoder().encode(cfg) else { return false }
        do {
            try data.write(to: configURL, options: .atomic)
            // Restrict to owner read/write only.
            try FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: 0o600)],
                ofItemAtPath: configURL.path
            )
            return true
        } catch {
            return false
        }
    }
}
