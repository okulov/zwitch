import Testing
import Foundation
@testable import ZwitchCore

@Suite("ZwitchConfig — Codable round-trip и обратная совместимость")
struct ZwitchConfigTests {

    @Test("round-trip сохраняет все поля")
    func roundTrip() throws {
        let cfg = ZwitchConfig(trigger: .rightCommand, language: .ru, launchAtLogin: true)
        let data = try JSONEncoder().encode(cfg)
        let back = try JSONDecoder().decode(ZwitchConfig.self, from: data)
        #expect(back == cfg)
    }

    @Test("дефолты: пустой JSON → fn/en/false")
    func defaultsFromEmpty() throws {
        let cfg = try JSONDecoder().decode(ZwitchConfig.self, from: Data("{}".utf8))
        #expect(cfg.trigger == .fn)
        #expect(cfg.language == .en)
        #expect(cfg.launchAtLogin == false)
        #expect(cfg.showMenuBarIcon == true)
    }

    @Test("старый конфиг с layoutIDs декодится, лишнее поле игнорируется")
    func legacyLayoutIDsIgnored() throws {
        let json = #"{"trigger":"capsLock","layoutIDs":["com.apple.keylayout.ABC"],"language":"ru"}"#
        let cfg = try JSONDecoder().decode(ZwitchConfig.self, from: Data(json.utf8))
        #expect(cfg.trigger == .capsLock)
        #expect(cfg.language == .ru)
        #expect(cfg.launchAtLogin == false)   // отсутствует → дефолт
    }

    @Test("частичный конфig: только trigger → остальное дефолт")
    func partialConfig() throws {
        let cfg = try JSONDecoder().decode(ZwitchConfig.self, from: Data(#"{"trigger":"rightCommand"}"#.utf8))
        #expect(cfg.trigger == .rightCommand)
        #expect(cfg.language == .en)
    }

    @Test("старый конфиг без showMenuBarIcon → иконка видна")
    func legacyShowsIcon() throws {
        let json = #"{"language":"system","launchAtLogin":true,"trigger":"capsLock"}"#
        let cfg = try JSONDecoder().decode(ZwitchConfig.self, from: Data(json.utf8))
        #expect(cfg.showMenuBarIcon == true)
        #expect(cfg.trigger == .capsLock)
    }

    @Test("скрытая иконка переживает round-trip")
    func hiddenIconRoundTrip() throws {
        let cfg = ZwitchConfig(trigger: .fn, language: .en, launchAtLogin: false, showMenuBarIcon: false)
        let back = try JSONDecoder().decode(ZwitchConfig.self, from: JSONEncoder().encode(cfg))
        #expect(back.showMenuBarIcon == false)
    }
}
