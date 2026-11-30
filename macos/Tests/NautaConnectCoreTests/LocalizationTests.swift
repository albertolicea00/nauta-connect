import XCTest
@testable import NautaConnectCore

final class LocalizationTests: XCTestCase {
    func testBundledLanguagesAndMessages() {
        XCTAssertEqual(Language(rawValue: "en"), .english)
        XCTAssertEqual(Language(rawValue: "es"), .spanish)
        XCTAssertTrue(Language.allCases.contains(.english))
        XCTAssertTrue(Language.allCases.contains(.spanish))

        let previous = L10n.language
        defer { L10n.language = previous }
        L10n.language = .english
        XCTAssertEqual(L10n.t(.save), "Save and Apply")
        L10n.language = .spanish
        XCTAssertEqual(L10n.t(.save), "Guardar y aplicar")
        for key in L10n.Key.allCases {
            XCTAssertNotEqual(L10n.t(key), key.rawValue)
        }
    }
}
