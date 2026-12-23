import XCTest
@testable import ExtendedSwiftMath

/// Tests for the commands of the LaTeX `siunitx` package.
///
/// The expected values were made with siunitx 3.4.14 of TeX Live 2026: `lualatex` typeset each formula, and a filter
/// printed the list of its math atoms (characters with their class, spaces, scripts and fractions), which was then
/// written as the LaTeX of this library. Where a test follows another source, its comment says so.
final class SiunitxPackageTests: XCTestCase {

    // MARK: - Helpers

    /// What a list contains, with the types and font styles, independently of how it is written.
    private static func outline(_ list: MTMathList?) -> String {
        (list?.atoms ?? []).map { atom in
            var text = "\(atom.type) \(atom.nucleus) \(atom.fontStyle.rawValue)"
            switch atom {
            case let fraction as MTFraction: text += outline(fraction.numerator) + "/" + outline(fraction.denominator)
            case let radical as MTRadical: text += outline(radical.radicand)
            case let accent as MTAccent: text += outline(accent.innerList)
            case let space as MTMathSpace: text += "\(space.space)"
            default: break
            }
            return "(\(text)^\(outline(atom.superScript))_\(outline(atom.subScript)))"
        }.joined()
    }

    /// Compares each formula with the expected LaTeX. Checks that parsing this again gives the same atoms.
    private func check(_ examples: [(String, String)], file: StaticString = #filePath, line: UInt = #line) {
        for (formula, expected) in examples {
            var error: NSError?
            let list = MTMathListBuilder.build(fromString: formula, error: &error)
            XCTAssertNil(error, formula, file: file, line: line)
            let latex = MTMathListBuilder.mathListToString(list)
            XCTAssertEqual(latex, expected, formula, file: file, line: line)
            let again = MTMathListBuilder.build(fromString: latex, error: &error)
            XCTAssertNil(error, latex, file: file, line: line)
            XCTAssertEqual(Self.outline(again), Self.outline(list), formula, file: file, line: line)
        }
    }

    private func error(_ formula: String) -> String? {
        var error: NSError?
        let list = MTMathListBuilder.build(fromString: formula, error: &error)
        XCTAssertEqual(list == nil, error != nil, formula)
        return error?.localizedDescription
    }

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

    // MARK: - Numbers

    func testNumbers() {
        check([
            (#"\num{123}"#, "123"),
            (#"\num{1234}"#, "1234"),
            (#"\num{12345}"#, #"12\, 345"#),
            (#"\num{0.123}"#, "0.123"),
            (#"\num{0,1234}"#, "0.1234"),
            (#"\num{.12345}"#, #"0.123\, 45"#),
            (#"\num{3.45d-4}"#, #"3.45\times 10^{-4}"#),
            (#"\num{-e10}"#, "-10^{10}"),
            (#"\num{ 1 000 }"#, "1000"),
            (#"\num{1\,000}"#, "1000"),
            (#"\num{0012.50}"#, "12.50"),
            (#"\num{5.}"#, "5"),
            (#"\num{.}"#, "0"),
            (#"\num{+345}"#, "345"),
            (#"\num{-0.0}"#, "0.0"),
            (#"\num{1e-0}"#, "1"),
            (#"\num{1E+007}"#, #"1\times 10^{7}"#),
            (#"\num{}"#, ""),
            (#"\num{-+5e\pm3}"#, #"\mp 5\times 10^{\pm 3}"#),
            (#"x\num{-1,5}"#, "x-1.5"),
            (#"\num{1}+2"#, "1+2"),
            (#"2^\num{1.5}"#, "2^{1.5}"),
            (#"\num{12}^2"#, "12^{2}"),
        ])
    }

    func testComparators() {
        check([
            (#"\num{< 10}"#, "{<}10"),
            (#"\num{>> 5}"#, #"{\gg }5"#),
            (#"\num{\le 0.12}"#, #"{\leq }0.12"#),
            (#"\num{>=-3}"#, #"{\geq }{-}3"#),
            (#"\num{~1e3}"#, #"{\sim }1\times 10^{3}"#),
            (#"\num{\approx +4}"#, #"{\approx }4"#),
        ])
    }

    func testUncertainties() {
        check([
            (#"\num{9.99(9)}"#, "9.99(9)"),
            (#"\num{9.99 +- 0.09}"#, "9.99(9)"),
            (#"\num{9.99 \pm 0.09}"#, "9.99(9)"),
            (#"\num{123 +- 4.5}"#, "123.0(45)"),
            (#"\num{12.3 +- 6}"#, "12.3(60)"),
            (#"\num{123.4(12)}"#, "123.4(12)"),
            (#"\num{123.4(1.2)}"#, "123.4(12)"),
            (#"\num{123.4(12)(45)}"#, #"123.4\pm 1.2\pm 4.5"#),
            (#"\num{123.4 \pm 1.2 \pm 4.5}"#, #"123.4\pm 1.2\pm 4.5"#),
            (#"\num{10.56(12:34)}"#, "10.56{}^{+0.12}_{-0.34}"),
            (#"\num{123.4(4.6:7.8)}"#, "123.4{}^{+4.6}_{-7.8}"),
            (#"\num{10.56(1:2)(3)}"#, #"10.56{}^{+0.01}_{-0.02}\pm 0.03"#),
            (#"\num{6.45(2)(3:4)}"#, #"6.45\pm 0.02{}^{+0.03}_{-0.04}"#),
            (#"\num{123.4(1.23)}"#, "123.40(123)"),
            (#"\num{12.3(0)}"#, "12.3"),
            (#"\num{12.3(00:4)}"#, "12.3{}^{+0.0}_{-0.4}"),
            (#"\num{5.(3)}"#, "5.0(3)"),
        ])
    }

    func testUncertaintyOptions() {
        check([
            (#"\num[uncertainty-mode=full]{123.45(120)}"#, "123.45(1.20)"),
            (#"\num[uncertainty-mode=full]{0.035(14)}"#, "0.035(0.014)"),
            (#"\num[uncertainty-mode=compact-marker]{123.45(120)}"#, "123.45(1.20)"),
            (#"\num[uncertainty-mode=compact-marker]{0.035(14)}"#, "0.035(14)"),
            (#"\num[uncertainty-mode=compact-marker]{123(14)}"#, "123(14)"),
            (#"\num[uncertainty-separator=\,]{1.234(5)}"#, #"1.234\, (5)"#),
            (#"\num[output-open-uncertainty=\lbrace,output-close-uncertainty=\rbrace]{1.234(5)}"#, #"1.234\{ 5\} "#),
            (#"\num[uncertainty-mode=separate]{1.2(3)}"#, #"1.2\pm 0.3"#),
            (#"\num[uncertainty-mode=separate]{1.2(3)e4}"#, #"(1.2\pm 0.3)\times 10^{4}"#),
            (#"\num[separate-uncertainty,bracket-ambiguous-numbers=false]{1.2(3)e4}"#, #"1.2\pm 0.3\times 10^{4}"#),
            (#"\num[separate-uncertainty,tight-spacing]{1.2(3)e4}"#, #"(1.2{\pm }0.3){\times }10^{4}"#),
            (#"\num[uncertainty-mode=separate]{123.4(12)(4:5)e3}"#, #"(123.4\pm 1.2{}^{+0.4}_{-0.5})\times 10^{3}"#),
            (#"\num{10.56(2:2)}"#, "10.56{}^{+0.02}_{-0.02}"),
            (#"\num[simplify-uncertainty]{10.56(2:2)}"#, #"10.56\pm 0.02"#),
            (#"\num[drop-uncertainty]{0.01(2)}"#, "0.01"),
            (#"\num[retain-zero-uncertainty]{12.3(0)}"#, "12.3(0)"),
        ])
    }

    func testRetaining() {
        check([
            (#"\num[retain-explicit-decimal-marker]{10.}"#, "10."),
            (#"\num[retain-explicit-decimal-marker]{10}"#, "10"),
            (#"\num[retain-explicit-plus]{+345}"#, "+345"),
            (#"\num[retain-explicit-plus]{1e+5}"#, #"1\times 10^{+5}"#),
            (#"\num[retain-negative-zero]{-0}"#, "-0"),
        ])
    }

    func testExponentModes() {
        check([
            (#"\num[exponent-mode=scientific]{0.001}"#, #"1\times 10^{-3}"#),
            (#"\num[exponent-mode=scientific]{0.0100}"#, #"1.00\times 10^{-2}"#),
            (#"\num[exponent-mode=scientific]{1200}"#, #"1.200\times 10^{3}"#),
            (#"\num[exponent-mode=scientific]{1.5}"#, "1.5"),
            (#"\num[exponent-mode=scientific]{12e+3}"#, #"1.2\times 10^{4}"#),
            (#"\num[exponent-mode=scientific]{0}"#, "0"),
            (#"\num[exponent-mode=engineering]{0.001}"#, #"1\times 10^{-3}"#),
            (#"\num[exponent-mode=engineering]{0.0100}"#, #"10.0\times 10^{-3}"#),
            (#"\num[exponent-mode=engineering]{1200}"#, #"1.200\times 10^{3}"#),
            (#"\num[exponent-mode=engineering]{0.12e-4}"#, #"12\times 10^{-6}"#),
            (#"\num[exponent-mode=engineering]{1(1)e5}"#, #"100(100)\times 10^{3}"#),
            (#"\num[exponent-mode=fixed,fixed-exponent=2]{0.001}"#, #"0.000\, 01\times 10^{2}"#),
            (#"\num[exponent-mode=fixed,fixed-exponent=2]{0.0100}"#, #"0.000\, 100\times 10^{2}"#),
            (#"\num[exponent-mode=fixed,fixed-exponent=2]{1200}"#, #"12.00\times 10^{2}"#),
            (#"\num[exponent-mode=fixed]{1.23e4}"#, #"12\, 300"#),
            (#"\num[exponent-mode=fixed]{1.2(3)e4}"#, #"12\, 000(3000)"#),
            (#"\num[exponent-mode=fixed]{1.2e-2}"#, "0.012"),
            (#"\num[exponent-mode=threshold]{0.001}"#, #"1\times 10^{-3}"#),
            (#"\num[exponent-mode=threshold]{0.012}"#, "0.012"),
            (#"\num[exponent-mode=threshold]{123}"#, "123"),
            (#"\num[exponent-mode=threshold]{1234}"#, #"1.234\times 10^{3}"#),
            (#"\num[exponent-mode=threshold]{12e2}"#, #"1.2\times 10^{3}"#),
            (#"\num[exponent-mode=threshold,exponent-thresholds=-2:2]{0.012}"#, #"1.2\times 10^{-2}"#),
            (#"\num[exponent-mode=threshold,exponent-thresholds=-2:2]{12}"#, "12"),
            (#"\num[drop-exponent]{0.01e3}"#, "0.01"),
        ])
    }

    func testRoundingPlaces() {
        check([
            (#"\num[round-mode=places,round-precision=3]{1.23456}"#, "1.235"),
            (#"\num[round-mode=places,round-precision=3]{14.23}"#, "14.230"),
            (#"\num[round-mode=places,round-precision=3]{0.12345(9)}"#, #"0.123\, 45(9)"#),
            (#"\num[round-mode=places,round-precision=3]{0.9996}"#, "1.000"),
            (#"\num[round-mode=places,round-precision=0]{9.5}"#, "10"),
            (#"\num[round-mode=places,round-precision=-1]{153.2}"#, "150"),
            (#"\num[round-mode=places,round-precision=-3]{153.2}"#, "0"),
            (#"\num[round-mode=places,round-precision=-4]{153.2}"#, "0"),
            (#"\num[round-mode=places,round-pad=false]{1.5}"#, "1.5"),
            (#"\num[round-mode=places]{0}"#, "0.00"),
            (#"\num[round-mode=places]{-0.001}"#, "0.00"),
            (#"\num[round-mode=places,round-zero-positive=false]{-0.001}"#, "-0.00"),
            (#"\num[round-mode=places,round-minimum=0.01]{0.0055}"#, "0.01"),
            (#"\num[round-mode=places,round-minimum=0.01]{0.0045}"#, "{<}0.01"),
            (#"\num[round-mode=places,round-minimum=0.01]{-0.0045}"#, "{>}{-}0.01"),
            (#"\num[round-mode=places,round-precision=1]{1.25e3}"#, #"1.3\times 10^{3}"#),
            (#"\num[round-mode=places,round-precision=3,exponent-mode=scientific]{999.9999}"#, #"1.000\times 10^{3}"#),
            (#"\num[round-mode=places,round-precision=1,exponent-mode=engineering]{999.99}"#, #"1.0\times 10^{3}"#),
        ])
    }

    func testRoundingFigures() {
        check([
            (#"\num[round-mode=figures,round-precision=3]{1.23456}"#, "1.23"),
            (#"\num[round-mode=figures,round-precision=3]{14.23}"#, "14.2"),
            (#"\num[round-mode=figures,round-precision=3]{0.12345(9)}"#, #"0.123\, 45(9)"#),
            (#"\num[round-mode=figures,round-precision=4]{12.3}"#, "12.30"),
            (#"\num[round-mode=figures,round-precision=4,round-pad=false]{12.3}"#, "12.3"),
            (#"\num[round-mode=figures,round-precision=2]{12345}"#, #"12\, 000"#),
            (#"\num[round-mode=figures,round-precision=3]{999.9}"#, "1000"),
            (#"\num[round-mode=figures,round-precision=2]{0.0995}"#, "0.10"),
            (#"\num[round-mode=figures,round-precision=2]{0}"#, "0"),
            (#"\num[round-mode=figures,round-precision=0]{12}"#, "0"),
            (#"\num[round-mode=figures,round-precision=-2]{12}"#, "0"),
        ])
    }

    func testRoundingUncertainty() {
        check([
            (#"\num[round-mode=uncertainty,round-precision=1]{0.12345(9)}"#, #"0.123\, 45(9)"#),
            (#"\num[round-mode=uncertainty,round-precision=1]{0.12345(23)}"#, "0.1235(2)"),
            (#"\num[round-mode=uncertainty,round-precision=1]{0.12345(234)}"#, "0.123(2)"),
            (#"\num[round-mode=uncertainty,round-precision=1]{1.23456(97)}"#, "1.235(1)"),
            (#"\num[round-mode=uncertainty,round-precision=1]{12345(234)}"#, #"12\, 300(200)"#),
            (#"\num[round-mode=uncertainty,round-precision=1]{123.4(567)}"#, "120(60)"),
            (#"\num[round-mode=uncertainty,round-precision=1]{9.96(23)}"#, "10.0(2)"),
            (#"\num[round-mode=uncertainty,round-precision=0]{9.96(23)}"#, "9.96"),
            (#"\num[round-mode=uncertainty,round-precision=1]{9.96(23:45)}"#, "9.96{}^{+0.23}_{-0.45}"),
            (#"\num[round-mode=uncertainty]{0.123(141)}"#, "0.12(14)"),
            (#"\num[round-mode=uncertainty,uncertainty-round-direction=up]{0.123(141)}"#, "0.12(15)"),
            (#"\num[round-mode=uncertainty]{1.234}"#, "1.234"),
        ])
    }

    func testRoundingDirections() {
        check([
            (#"\num[round-mode=places,round-direction=down]{0.054}"#, "0.05"),
            (#"\num[round-mode=places,round-direction=down]{0.046}"#, "0.04"),
            (#"\num[round-mode=places,round-direction=up]{0.054}"#, "0.06"),
            (#"\num[round-mode=places,round-direction=up]{0.046}"#, "0.05"),
            (#"\num[round-mode=places,round-direction=up]{0.0400}"#, "0.04"),
            (#"\num[round-mode=figures,round-precision=1]{0.055}"#, "0.06"),
            (#"\num[round-mode=figures,round-precision=1]{0.045}"#, "0.05"),
            (#"\num[round-mode=figures,round-precision=1,round-half=even]{0.055}"#, "0.06"),
            (#"\num[round-mode=figures,round-precision=1,round-half=even]{0.045}"#, "0.04"),
            (#"\num[round-mode=figures,round-precision=1,round-half=even]{0.0451}"#, "0.05"),
        ])
    }

    func testDigitsAreAddedAndDropped() {
        check([
            (#"\num[drop-zero-decimal]{2.0}"#, "2"),
            (#"\num[drop-zero-decimal]{2.1}"#, "2.1"),
            (#"\num[drop-zero-decimal]{2.0(1)}"#, "2.0(1)"),
            (#"\num[minimum-integer-digits=2]{123}"#, "123"),
            (#"\num[minimum-integer-digits=4]{123}"#, "0123"),
            (#"\num[minimum-decimal-digits=2]{0.123}"#, "0.123"),
            (#"\num[minimum-decimal-digits=4]{0.123}"#, "0.1230"),
            (#"\num[minimum-decimal-digits=4]{0.12(3)}"#, "0.1200(300)"),
        ])
    }

    func testGroups() {
        check([
            (#"\num{12345.67890}"#, #"12\, 345.678\, 90"#),
            (#"\num[group-digits=none]{12345.67890}"#, "12345.67890"),
            (#"\num[group-digits=decimal]{12345.67890}"#, #"12345.678\, 90"#),
            (#"\num[group-digits=integer]{12345.67890}"#, #"12\, 345.67890"#),
            (#"\num[group-separator={,}]{12345}"#, "12{,}345"),
            (#"\num[group-separator=\ ]{12345}"#, #"12\  345"#),
            (#"\num[group-separator=]{12345}"#, "12345"),
            (#"\num[group-minimum-digits=4]{1234.5678}"#, #"1\, 234.567\, 8"#),
            (#"\num[digit-group-size=5]{1234567890}"#, #"12345\, 67890"#),
            (#"\num[digit-group-other-size=2]{1234567890}"#, #"1\, 23\, 45\, 67\, 890"#),
            (#"\num[digit-group-first-size=4,digit-group-other-size=2]{12345678.123456789}"#, #"12\, 34\, 5678.1234\, 56\, 78\, 9"#),
            (#"\num[digit-group-size=1]{12345}"#, #"1\, 2\, 3\, 4\, 5"#),
            (#"\num{1e12345}"#, #"1\times 10^{12\, 345}"#),
        ])
    }

    func testMarkersAndProducts() {
        check([
            (#"\num[output-decimal-marker={,}]{1.23}"#, "1{,}23"),
            (#"\num[output-decimal-marker=\cdot]{1.23}"#, #"1\cdot 23"#),
            (#"\num[exponent-product=\cdot]{1e2}"#, #"1\cdot 10^{2}"#),
            (#"\num[exponent-base=2]{1e2}"#, #"1\times 2^{2}"#),
            (#"\num[output-exponent-marker=e]{1e2}"#, "1e2"),
            (#"\num[output-exponent-marker=\mathrm{E}]{1.5e-2}"#, #"1.5\mathrm{E}{-}2"#),
            (#"\num[tight-spacing=true]{2e3}"#, #"2{\times }10^{3}"#),
            (#"\num[locale=DE]{12345.6e7}"#, #"12\, 345{,}6\cdot 10^{7}"#),
        ])
    }

    func testSignsAndBrackets() {
        check([
            (#"\num[bracket-negative-numbers]{-15673}"#, #"(15\, 673)"#),
            (#"\num[bracket-negative-numbers]{-15(3)e-3}"#, #"(15(3)\times 10^{-3})"#),
            (#"\num[bracket-negative-numbers]{15}"#, "15"),
            (#"\num[print-implicit-plus]{345e3}"#, #"+345\times 10^{+3}"#),
            (#"\num[print-mantissa-implicit-plus]{345e3}"#, #"+345\times 10^{3}"#),
            (#"\num[print-exponent-implicit-plus]{345e3}"#, #"345\times 10^{+3}"#),
        ])
    }

    func testUnityAndZero() {
        check([
            (#"\num[print-unity-mantissa=false]{1e4}"#, "10^{4}"),
            (#"\num[print-unity-mantissa=false]{-1e4}"#, "-10^{4}"),
            (#"\num[print-unity-mantissa=false]{1.0e4}"#, #"1.0\times 10^{4}"#),
            (#"\num[print-unity-mantissa=false]{1}"#, "1"),
            (#"\num[print-zero-exponent=true]{444e0}"#, #"444\times 10^{0}"#),
            (#"\num[print-zero-exponent=true]{444}"#, #"444\times 10^{0}"#),
            (#"\num[print-zero-integer=false]{0.123}"#, ".123"),
            (#"\num[print-zero-integer=false]{-0.5(1)}"#, "-.5(1)"),
        ])
    }

    func testUnparsedNumbers() {
        check([
            (#"\num[parse-numbers=false]{\sqrt{2}}"#, #"\sqrt{2}"#),
            (#"\num[parse-numbers=false]{x^2, 5}"#, "x^{2},5"),
        ])
    }

    func testInvalidNumbers() {
        for number in ["abc", "1e", "e", "--1", "-", "<", "1.2.3", "1(", "1()", "1)", "1(2)3", "1(2)(", "1(2:3:4)", "1(-2)", "1(2:)",
                       "1.5(1:3.4)", "1(2) +- 0.4", "1 +- 0.4(3)", "1 +-", "1~000", #"1\times 10^3"#, #"\sqrt{2}"#, "٣", "1e1.5"] {
            XCTAssertEqual(self.error("\\num{\(number)}"), "Invalid number '\(number)'")
        }
        XCTAssertEqual(self.error(#"\num"#), #"Missing { after \num"#)
        XCTAssertEqual(self.error(#"\num 1"#), #"Missing { after \num"#)
        XCTAssertEqual(self.error(#"\num{1"#), "Missing closing brace")
        XCTAssertEqual(self.error(#"\num[round-mode=places{1}"#), #"Missing ] after \num"#)
        XCTAssertEqual(self.error(#"\num[foo=1]{2}"#), "Unknown option foo of siunitx")
        XCTAssertEqual(self.error(#"\num[exponent-product=\foo]{2e3}"#), #"Invalid command \foo"#)
        XCTAssertEqual(self.error(#"\num[parse-numbers=false]{}}"#), "Mismatched braces.")
    }

    /// The package itself loses digits or gives a different value here, so the results are ours.
    func testNumbersThatThePackageGetsWrong() {
        check([
            // An uncertainty with fewer decimals than the number
            (#"\num{123.45(1.2)}"#, "123.45(120)"),
            // Rounding up adds a digit in front
            (#"\num[round-mode=uncertainty]{1.23456(998)}"#, "1.235(10)"),
            (#"\num[round-mode=uncertainty]{1.234(9980)}"#, "1(10)"),
            (#"\num[round-mode=uncertainty,round-precision=1,exponent-mode=scientific]{99.8(13)}"#, #"1.00(1)\times 10^{2}"#),
            (#"\num[round-mode=figures,round-precision=3,exponent-mode=scientific]{999.9}"#, #"1.00\times 10^{3}"#),
            (#"\num[round-mode=figures,round-precision=3,exponent-mode=engineering]{999.9}"#, #"1.00\times 10^{3}"#),
            (#"\num[round-mode=figures,round-precision=3,exponent-mode=threshold]{999.9}"#, #"1.00\times 10^{3}"#),
            // A power of ten without a number in front
            (#"\num[exponent-mode=scientific]{e3}"#, "10^{3}"),
            (#"\num[exponent-mode=threshold]{e2}"#, "100"),
            (#"\num[exponent-mode=engineering]{e4}"#, #"10\times 10^{3}"#),
            (#"\num[exponent-mode=fixed,fixed-exponent=4]{e3}"#, #"0.1\times 10^{4}"#),
            // Several uncertainties, or different ones, with a changed exponent
            (#"\num[exponent-mode=fixed]{1.2(3:4)e4}"#, #"12\, 000{}^{+3000}_{-4000}"#),
            (#"\num[exponent-mode=fixed]{1.2(3)(4)e4}"#, #"12\, 000\pm 3000\pm 4000"#),
            (#"\num[print-unity-mantissa=false]{1(1)e4}"#, #"1(1)\times 10^{4}"#),
        ])
        // It ignores the second exponent
        XCTAssertEqual(self.error(#"\num{1e2e3}"#), "Invalid number '1e2e3'")
    }

    /// No digit is lost, and no option takes endless time.
    func testLongNumbers() {
        let digits = String(repeating: "1234567890", count: 200)
        check([
            ("\\num[group-digits=none]{\(digits).\(digits)}", "\(digits).\(digits)"),
            ("\\num[group-digits=none,round-mode=places]{\(digits).\(digits)}", "\(digits).12"),
            ("\\num[group-digits=none]{1e\(digits)}", #"1\times 10^{\#(digits)}"#),
            (#"\num[round-mode=places,round-precision=2000000000,round-pad=false]{1.5}"#, "1.5"),
            (#"\num[round-mode=figures,round-precision=-2000000000]{1.5}"#, "0"),
            (#"\num[round-mode=places,round-precision=-2000000000]{1.5}"#, "0"),
            (#"\num[digit-group-size=-5,final-digit-group-min-size=-5]{12345}"#, #"1\, 2\, 3\, 4\, 5"#),
            (#"\num[minimum-integer-digits=-5,minimum-decimal-digits=-5]{1.5}"#, "1.5"),
        ])
        for formula in [#"\num[round-mode=places,round-precision=2000000000]{1.5}"#, #"\num[round-mode=figures,round-precision=1500]{1.5}"#,
                        #"\num[minimum-integer-digits=2000]{1.5}"#, #"\num[minimum-decimal-digits=2000]{1.5}"#,
                        #"\num[exponent-mode=fixed]{1e999999999}"#, #"\num[exponent-mode=fixed]{1e-999999999}"#] {
            XCTAssertEqual(self.error(formula), "A number of siunitx would need too many digits", formula)
        }
        XCTAssertEqual(self.error("\\num[exponent-mode=scientific]{1e\(digits)}"), "The exponent '\(digits)' of siunitx cannot be changed")
        XCTAssertNotNil(self.error(#"\num[exponent-mode=scientific]{1e\pm3}"#))
    }

    /// The options of a command do not reach the ones after it.
    func testOptionsApplyToOneCommand() {
        check([(#"\num[group-digits=none]{12345}\num{12345}"#, #"1234512\, 345"#)])
    }

    /// The last group can be required to have several digits. This follows the manual of version 3.6, because version
    /// 3.4 does not know the option.
    func testShortLastGroup() {
        check([
            (#"\num{0.1234567}"#, #"0.123\, 456\, 7"#),
            (#"\num[final-digit-group-min-size=2]{0.1234567}"#, #"0.123\, 4567"#),
            (#"\num[final-digit-group-min-size=2]{1234567}"#, #"1234\, 567"#),
            (#"\num[final-digit-group-min-size=2]{12345678}"#, #"12\, 345\, 678"#),
        ])
    }

    /// A number inside an option would be written with the same option again, without an end.
    func testCommandInsideAnOption() {
        XCTAssertEqual(self.error(#"\num[group-separator=\num{12345}]{12345}"#),
                       #"\num cannot be part of an option or a unit of siunitx"#)
    }
}
