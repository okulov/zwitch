import Testing
import Foundation
@testable import ZwitchCore

@Suite("ZwitchConfig - Codable round-trip and backward compatibility")
struct ZwitchConfigTests {

    @Test("round-trip preserves all fields")
    func roundTrip() throws {
        let cfg = ZwitchConfig(trigger: .rightCommand, language: .ru, launchAtLogin: true)
        let data = try JSONEncoder().encode(cfg)
        let back = try JSONDecoder().decode(ZwitchConfig.self, from: data)
        #expect(back == cfg)
    }

    @Test("defaults: empty JSON → fn/en/false")
    func defaultsFromEmpty() throws {
        let cfg = try JSONDecoder().decode(ZwitchConfig.self, from: Data("{}".utf8))
        #expect(cfg.trigger == .fn)
        #expect(cfg.language == .en)
        #expect(cfg.launchAtLogin == false)
        #expect(cfg.showMenuBarIcon == true)
    }

    @Test("old config with layoutIDs decodes, the extra field is ignored")
    func legacyLayoutIDsIgnored() throws {
        let json = #"{"trigger":"capsLock","layoutIDs":["com.apple.keylayout.ABC"],"language":"ru"}"#
        let cfg = try JSONDecoder().decode(ZwitchConfig.self, from: Data(json.utf8))
        #expect(cfg.trigger == .capsLock)
        #expect(cfg.language == .ru)
        #expect(cfg.launchAtLogin == false)   // missing → default
    }

    @Test("partial config: only trigger → the rest default")
    func partialConfig() throws {
        let cfg = try JSONDecoder().decode(ZwitchConfig.self, from: Data(#"{"trigger":"rightCommand"}"#.utf8))
        #expect(cfg.trigger == .rightCommand)
        #expect(cfg.language == .en)
    }

    @Test("old config without showMenuBarIcon → icon is visible")
    func legacyShowsIcon() throws {
        let json = #"{"language":"system","launchAtLogin":true,"trigger":"capsLock"}"#
        let cfg = try JSONDecoder().decode(ZwitchConfig.self, from: Data(json.utf8))
        #expect(cfg.showMenuBarIcon == true)
        #expect(cfg.trigger == .capsLock)
    }

    @Test("hidden icon survives round-trip")
    func hiddenIconRoundTrip() throws {
        let cfg = ZwitchConfig(trigger: .fn, language: .en, launchAtLogin: false, showMenuBarIcon: false)
        let back = try JSONDecoder().decode(ZwitchConfig.self, from: JSONEncoder().encode(cfg))
        #expect(back.showMenuBarIcon == false)
    }

    @Test("existing installs keep their icon and visibility until the layout indicator is enabled")
    func layoutOptIn() throws {
        for visible in [true, false] {
            let data = Data("{\"showMenuBarIcon\":\(visible)}".utf8)
            var cfg = try JSONDecoder().decode(ZwitchConfig.self, from: data)
            #expect(cfg.showCurrentLayout == false)
            cfg.showCurrentLayout = true
            let saved = try JSONEncoder().encode(cfg)
            let restored = try JSONDecoder().decode(ZwitchConfig.self, from: saved)
            #expect(restored.showCurrentLayout)
            #expect(restored.showsLayoutIndicator == visible)
        }
    }

    @Test("extra input commands and the source name are off on fresh installs and upgrades")
    func inputMenuDefaults() throws {
        let old = Data(#"{"showMenuBarIcon":true,"showCurrentLayout":true}"#.utf8)
        let upgraded = try JSONDecoder().decode(ZwitchConfig.self, from: old)
        #expect(upgraded.showsLayoutIndicator)
        for cfg in [ZwitchConfig(), upgraded] {
            #expect(!cfg.showInputMenu)
            #expect(!cfg.showInputSourceName)
        }
    }

    @Test("extra input commands, icon style and visibility are independent preferences")
    func inputMenuVisibility() throws {
        for visible in [false, true] {
            for indicator in [false, true] {
                for menu in [false, true] {
                    let cfg = ZwitchConfig(showMenuBarIcon: visible, showCurrentLayout: indicator,
                                           showInputMenu: menu, showInputSourceName: true)
                    let restored = try JSONDecoder().decode(ZwitchConfig.self, from: JSONEncoder().encode(cfg))
                    #expect(restored == cfg)
                    #expect(restored.showsInputMenuExtras == (visible && menu))
                    #expect(restored.showsLayoutIndicator == (visible && indicator))
                    #expect(restored.showsInputSourceName == (visible && menu))
                }
            }
        }
        #expect(!ZwitchConfig(showInputMenu: true).showsInputSourceName)
    }
}
