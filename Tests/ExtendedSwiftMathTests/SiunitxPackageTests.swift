import XCTest
@testable import ExtendedSwiftMath

/// Tests for the commands of the LaTeX `siunitx` package.
///
/// The expected values were made with siunitx 3.4.14 of TeX Live 2026: `lualatex` typeset each formula, and a filter
/// printed the list of its math atoms (characters with their class, spaces, scripts and fractions), which was then
/// written as the LaTeX of this library. Where a test follows another source, its comment says so.
final class SiunitxPackageTests: XCTestCase {

    // MARK: - Options

    private func options(_ text: String) throws -> MTSiunitxOptions {
        var options = MTSiunitxOptions()
        try options.set(text)
        return options
    }

    private func optionError(_ text: String) -> String? {
        do {
            _ = try self.options(text)
            return nil
        } catch {
            return (error as? MTSiunitxError)?.message
        }
    }

    func testSettingsAreSplitAtCommasOutsideBraces() {
        func check(_ text: String, _ expected: [[String?]], line: UInt = #line) {
            XCTAssertEqual(MTSiunitxOptions.settings(in: text).map { [$0.name, $0.value] }, expected, line: line)
        }
        check("", [])
        check(" , ,", [])
        check("a", [["a", nil]])
        check(" a = 1 ,\n b= x y ,", [["a", "1"], ["b", "x y"]])
        check(#"a={1,2}, b = {{,}}, c = {1}{2}"#, [["a", "1,2"], ["b", "{,}"], ["c", "{1}{2}"]])
        check(#"a = \,, b = \ , c = \{, d = {x = y}"#, [["a", #"\,"#], ["b", #"\ "#], ["c", #"\{"#], ["d", "x = y"]])
        check(#"a = { and }, b =, c = \\ "#, [["a", " and "], ["b", ""], ["c", #"\\"#]])
        check("a = b = c, {d", [["a", "b = c"], ["{d", nil]])
        check("= 1", [["", "1"]])
    }

    func testOptionsOfEveryKind() throws {
        let options = try self.options(#"""
            round-mode = places, round-precision = 3, round-pad = false, retain-explicit-plus, group-digits,
            output-decimal-marker = {,}, exponent-thresholds = -2:5, uncertainty-mode = compact-marker, fixed-exponent = -6,
            list-units = bracket, product-units = bracket-power, range-phrase = --, angle-symbol-second = s, fill-angle-minutes,
            duration-mode = component, angle-mode = arc
            """#)
        XCTAssertEqual(options.roundMode, .places)
        XCTAssertEqual(options.roundPrecision, 3)
        XCTAssertFalse(options.roundPads)
        XCTAssertTrue(options.retainsExplicitPlus)
        XCTAssertEqual(options.groupedDigits, .all)
        XCTAssertEqual(options.decimalMarker, ",")
        XCTAssertEqual(options.exponentThresholds, -2 ... 5)
        XCTAssertEqual(options.uncertaintyMode, .compactMarker)
        XCTAssertEqual(options.fixedExponent, -6)
        XCTAssertEqual(options.list.units, .bracket)
        XCTAssertEqual(options.product.units, .bracketPower)
        XCTAssertEqual(options.rangePhrase, "--")
        XCTAssertEqual(options.angle.units, [#"\degree"#, #"\arcminute"#, "s"])
        XCTAssertEqual(options.angle.fills, [false, true, false])
        XCTAssertEqual(options.angle.mode, .components)
        XCTAssertEqual(options.duration.mode, .components)
    }

    func testOptionsThatSetOthers() throws {
        var options = try self.options("per-mode = symbol, digit-group-size = 4, print-implicit-plus")
        XCTAssertEqual(options.displayPerMode, .symbol)
        XCTAssertEqual(options.inlinePerMode, .symbol)
        XCTAssertEqual(options.firstGroupSize, 4)
        XCTAssertEqual(options.otherGroupSize, 4)
        XCTAssertTrue(options.printsMantissaPlus && options.printsExponentPlus)
        try options.set("print-exponent-implicit-plus = false, digit-group-other-size = 2")
        XCTAssertTrue(options.printsMantissaPlus)
        XCTAssertFalse(options.printsExponentPlus)
        XCTAssertEqual(options.firstGroupSize, 4)
        XCTAssertEqual(options.otherGroupSize, 2)
    }

    /// The names of version 2 of the package, from its emulation of that version.
    func testOldNamesOfOptions() throws {
        let options = try self.options(#"""
            per-mode = symbol-or-fraction, separate-uncertainty, scientific-notation = engineering, group-digits = false,
            add-decimal-zero, omit-uncertainty, number-unit-product = \cdot, exponent-to-prefix, multi-part-units = single,
            qualifier-mode = space, add-arc-second-zero, range-units = brackets, group-four-digits = true, add-integer-zero = false
            """#)
        XCTAssertEqual(options.displayPerMode, .fraction)
        XCTAssertEqual(options.inlinePerMode, .symbol)
        XCTAssertEqual(options.uncertaintyMode, .separate)
        XCTAssertEqual(options.exponentMode, .engineering)
        XCTAssertEqual(options.groupedDigits, .none)
        XCTAssertEqual(options.minimumDecimalDigits, 1)
        XCTAssertTrue(options.dropsUncertainty)
        XCTAssertEqual(options.quantityProduct, #"\cdot"#)
        XCTAssertEqual(options.prefixMode, .combineExponent)
        XCTAssertEqual(options.separateUncertaintyUnits, .single)
        XCTAssertEqual(options.qualifierMode, .phrase)
        XCTAssertEqual(options.qualifierPhrase, #"\ "#)
        XCTAssertTrue(options.angle.fills[2])
        XCTAssertEqual(options.range.units, .bracket)
        XCTAssertEqual(options.groupMinimumDigits, 4)
        XCTAssertTrue(options.printsZeroInteger)

        let german = try self.options("locale = DE")
        XCTAssertEqual(german.decimalMarker, ",")
        XCTAssertEqual(german.exponentProduct, #"\cdot"#)
        XCTAssertEqual(german.unitProduct, #"\,"#)
    }

    /// Options without a meaning in a formula occur in real documents, so they must not be errors.
    func testIgnoredOptions() {
        XCTAssertNil(self.optionError(#"""
            mode = text, color = red, negative-color = blue, detect-all, table-format = 2.3(1)e2, free-standing-units,
            unit-font-command = \mathsf, allow-quantity-breaks = true, load-configurations = abbreviations, explicit-sign = -
            """#))
    }

    func testInvalidOptions() {
        XCTAssertEqual(self.optionError("round-modus = places"), "Unknown option round-modus of siunitx")
        XCTAssertEqual(self.optionError("table-formt = 1.2"), "Unknown option table-formt of siunitx")
        XCTAssertEqual(self.optionError("= 1"), "Unknown option  of siunitx")
        XCTAssertEqual(self.optionError("round-mode = place"), "Invalid value 'place' of the option round-mode of siunitx")
        XCTAssertEqual(self.optionError("round-mode"), "Invalid value '' of the option round-mode of siunitx")
        XCTAssertEqual(self.optionError("round-pad = no"), "Invalid value 'no' of the option round-pad of siunitx")
        XCTAssertEqual(self.optionError("scientific-notation = x"), "Invalid value 'x' of the option scientific-notation of siunitx")
        for value in ["x", "", "1.5", "99999999999", "--1"] {
            XCTAssertEqual(self.optionError("round-precision = \(value)"),
                           "Invalid value '\(value)' of the option round-precision of siunitx")
        }
        for value in ["3", "a:b", "1:2:3", "3:-3", ":"] { XCTAssertNotNil(self.optionError("exponent-thresholds = \(value)"), value) }
        XCTAssertNotNil(self.optionError("list-units = power"), "Only a product can have powers")
        XCTAssertNotNil(self.optionError("angle-mode = component"), "The name for durations")
        XCTAssertNotNil(self.optionError("angle-mode = components"))
    }

    /// Ignoring an option that changes the content would silently show something else.
    func testUnsupportedOptions() {
        XCTAssertEqual(self.optionError("evaluate-expression"), "The option evaluate-expression of siunitx is not supported")
        for option in ["angle-symbol-over-decimal", "complex-mode = polar", "zero-decimal-as-symbol", "input-digits = 01",
                       "uncertainty-descriptors = {sys, stat}", #"fraction-command = \sfrac"#, "compound-units = single"] {
            XCTAssertTrue(self.optionError(option)?.hasSuffix("of siunitx is not supported") ?? false, option)
        }
        XCTAssertNil(self.optionError(#"evaluate-expression = false, complex-mode = input, input-signs = +-\mp \pm"#), "The defaults")
    }
}
