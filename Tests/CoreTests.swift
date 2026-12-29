import XCTest
@testable import StockConverter

final class CoreTests: XCTestCase {
    func testParse() {
        XCTAssertEqual(Num.parse("1,5"), 1.5)
        XCTAssertEqual(Num.parse(" 66 430 "), 66430)
        XCTAssertEqual(Num.parse(".5"), 0.5)
        XCTAssertEqual(Num.parse("2."), 2)
        for bad in ["", "abc", "1.2.3", "-1", "1,234.5", "nan", "inf"] { XCTAssertNil(Num.parse(bad), bad) }
    }

    func testFormat() {
        XCTAssertEqual(Num.format(0), "0")
        XCTAssertEqual(Num.format(15.053439), "15.053")
        XCTAssertEqual(Num.format(100000), "100000")
        XCTAssertEqual(Num.format(1234567), "1234600")
        XCTAssertEqual(Num.format(0.000015053), "0.000015053")
        XCTAssertEqual(Num.plain(12345.67), "12345.67")
        XCTAssertEqual(Num.plain(66430), "66430")
        XCTAssertEqual(Num.grouped(12345.67), "12\u{00A0}345.67")
        XCTAssertEqual(Num.grouped(500), "500")
    }

    // expected values come from the web version's own code (Tests/web-values.json)
    func testSameResultsAsWebVersion() throws {
        struct Case: Decodable { var mw, value, from, mass, molar, result: String }
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "web-values", withExtension: "json"))
        let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: url))
        XCTAssertGreaterThan(cases.count, 100)
        for c in cases {
            var converter = Converter()
            converter.setMassUnit(try XCTUnwrap(MassUnit(rawValue: c.mass)))
            converter.setMolarUnit(try XCTUnwrap(MolarUnit(rawValue: c.molar)))
            converter.setMW(c.mw)
            if c.from == "mass" { converter.setMass(c.value) } else { converter.setMolar(c.value) }
            XCTAssertEqual(c.from == "mass" ? converter.molarText : converter.massText, c.result, "\(c)")
        }
    }

    func testUnitChangeKeepsQuantity() {
        var c = Converter()
        c.setMolar("10")
        XCTAssertEqual(c.massText, "0.6643")
        c.setMolarUnit(.nM)
        XCTAssertEqual(c.molarText, "10000")
        c.setMassUnit(.ugPerML)
        XCTAssertEqual(c.massText, "664.3")
        c.setMolarUnit(.uM)
        XCTAssertEqual(c.molarText, "10")
    }

    func testChangingProteinKeepsTypedField() {
        var c = Converter()
        c.setMolar("10")
        c.setMW("26900")
        XCTAssertEqual(c.molarText, "10")
        XCTAssertEqual(c.massText, "0.269")
        c.setMW("")
        XCTAssertEqual(c.massText, "")
        c.setMW("26900")
        XCTAssertEqual(c.massText, "0.269")
    }

    func testKeypad() {
        var c = Converter()
        c.press(.digit(2), replacing: true)
        for key in [Converter.Key.point, .point, .digit(5)] { c.press(key) }
        XCTAssertEqual(c.massText, "2.5")
        XCTAssertEqual(c.molarText, "37.634")
        for _ in 1...5 { c.press(.delete) }
        XCTAssertEqual(c.massText, "0")
        XCTAssertEqual(c.molarText, "0")
        c.press(.digit(0)); c.press(.digit(7))
        XCTAssertEqual(c.massText, "7")
        c.press(.point, replacing: true)
        XCTAssertEqual(c.massText, "0.")
        c.press(.clear)
        XCTAssertEqual(c.massText, "0")
        for _ in 1...20 { c.press(.digit(1)) }
        XCTAssertEqual(c.massText.count, 12)
        // a number saved by the earlier version, typed with a comma
        c.setMass("1,5"); c.press(.digit(2))
        XCTAssertEqual(c.massText, "1.52")
    }

    func testActivatingTheOtherFieldKeepsQuantity() {
        var c = Converter()
        c.activate(.molar)
        XCTAssertEqual(c.source, .molar)
        XCTAssertEqual(c.molarText, "15.053")
        c.setMassUnit(.ugPerML)
        XCTAssertEqual(c.massText, "1000") // not 999.97, from the rounded 15.053
        // now the molar side stays put when the protein changes
        c.setMW("26900")
        XCTAssertEqual(c.molarText, "15.053")
        XCTAssertEqual(c.massText, "404.94")
    }

    func testImportLines() {
        let p = ProteinList.parse("""
        My construct, 28500
        Other protein, 42.5 kDa
        Czech decimal, 28,5 kDa
        Tabbed\t12345.67
        Semi;12,5 kDa
        Only spaces 12500 Da
        GFP v1,26900
        nonsense
        """)
        XCTAssertEqual(p.proteins.map(\.name), ["My construct", "Other protein", "Czech decimal", "Tabbed", "Semi", "Only spaces", "GFP v1"])
        XCTAssertEqual(p.proteins.map(\.mw), [28500, 42500, 28500, 12345.67, 12500, 12500, 26900])
        XCTAssertEqual(p.skipped, 1)
    }

    func testWebExportAndRoundTrip() throws {
        let web = #"{"app":"Protein Stock Converter","proteins":[{"name":"BSA","mw":66430},{"name":"Example","mw":12345.67}]}"#
        XCTAssertEqual(ProteinList.parse(web).proteins.map(\.mw), [66430, 12345.67])
        let list = [Protein(name: "BSA", mw: 66430), Protein(name: "Example", mw: 12345.67)]
        let back = ProteinList.parse(String(decoding: try ProteinList.export(list), as: UTF8.self))
        XCTAssertEqual(back.proteins.map(\.name), list.map(\.name))
        XCTAssertEqual(back.proteins.map(\.mw), list.map(\.mw))
    }

    @MainActor func testStoreRemembers() throws {
        let suite = "test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = Store(defaults: defaults)
        XCTAssertEqual(store.selected?.name, "BSA")
        XCTAssertTrue(store.put(Protein(name: "New", mw: 12345)))
        XCTAssertFalse(store.put(Protein(name: "new", mw: 12345)))
        store.remove(store.proteins[0])
        store.converter.setMolar("5")
        let again = Store(defaults: defaults)
        XCTAssertEqual(again.proteins, store.proteins)
        XCTAssertEqual(again.converter, store.converter)
        XCTAssertEqual(again.add(Protein.defaults), 1)
    }
}
