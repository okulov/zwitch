import Testing
@testable import ZwitchCore

@Suite("Strings")
struct StringsTests {

    @Test("найденное обновление: в строке новая и установленная версии на своих местах, EN")
    func updateReadyEN() {
        #expect(Strings(.en).updateReady("0.2.0", installed: "0.1.9") == "Version 0.2.0 is available (you have 0.1.9)")
    }

    @Test("найденное обновление: в строке новая и установленная версии на своих местах, RU")
    func updateReadyRU() {
        #expect(Strings(.ru).updateReady("0.2.0", installed: "0.1.9") == "Доступна версия 0.2.0, установлена 0.1.9")
    }

    @Test("кнопка установки: EN и RU")
    func installButton() {
        #expect(Strings(.en).installUpdateEllipsis == "Install…")
        #expect(Strings(.ru).installUpdateEllipsis == "Установить…")
    }
}
