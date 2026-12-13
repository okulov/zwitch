import Testing
@testable import ZwitchCore

@Suite("Strings")
struct StringsTests {

    @Test("update found: the new and installed versions are in their places in the string, EN")
    func updateReadyEN() {
        #expect(Strings(.en).updateReady("0.2.0", installed: "0.1.9") == "Version 0.2.0 is available (you have 0.1.9)")
    }

    @Test("update found: the new and installed versions are in their places in the string, RU")
    func updateReadyRU() {
        #expect(Strings(.ru).updateReady("0.2.0", installed: "0.1.9") == "Доступна версия 0.2.0, установлена 0.1.9")
    }

    @Test("install button: EN and RU")
    func installButton() {
        #expect(Strings(.en).installUpdateEllipsis == "Install…")
        #expect(Strings(.ru).installUpdateEllipsis == "Установить…")
    }
}
