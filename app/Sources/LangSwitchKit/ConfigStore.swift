import Foundation
import LangSwitchCore

/// Персистентность конфига в UserDefaults (Codable → JSON).
public struct ConfigStore: Sendable {
    static let key = "ZwitchConfig.v1"
    public init() {}

    public func load() -> ZwitchConfig {
        guard let data = UserDefaults.standard.data(forKey: Self.key),
              let cfg = try? JSONDecoder().decode(ZwitchConfig.self, from: data)
        else { return ZwitchConfig() }
        return cfg
    }

    public func save(_ cfg: ZwitchConfig) {
        if let data = try? JSONEncoder().encode(cfg) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
