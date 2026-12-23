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

    // MARK: - Units

    /// Each unit gets its prefix and power, and `\per` only applies to the next unit.
    func testUnits() {
        check([
            (#"\unit{\kilo\gram\metre\per\square\second}"#, #"\mathrm{kg}\, \mathrm{m}\, \mathrm{s}^{-2}"#),
            (#"\unit{\gram\per\cubic\centi\metre}"#, #"\mathrm{g}\, \mathrm{cm}^{-3}"#),
            (#"\unit{\square\volt\cubic\lumen\per\farad}"#, #"\mathrm{V}^{2}\, \mathrm{lm}^{3}\, \mathrm{F}^{-1}"#),
            (#"\unit{\metre\squared\per\gray\cubic\lux}"#, #"\mathrm{m}^{2}\, \mathrm{Gy}^{-1}\, \mathrm{lx}^{3}"#),
            (#"\unit{\henry\second}"#, #"\mathrm{H}\, \mathrm{s}"#),
            (#"\unit{\metre}"#, #"\mathrm{m}"#),
            (#"\unit{\kilogram}"#, #"\mathrm{kg}"#),
            (#"\unit{\per\second}"#, #"\mathrm{s}^{-1}"#),
            (#"\unit{\metre\tothe{1}}"#, #"\mathrm{m}^{1}"#),
            (#"\unit{\metre\raiseto{4.5}\second}"#, #"\mathrm{m}\, \mathrm{s}^{4.5}"#),
            (#"\unit{\raiseto{4.5}\metre\second}"#, #"\mathrm{m}^{4.5}\, \mathrm{s}"#),
            (#"\unit{\metre\tothe{n}}"#, #"\mathrm{m}^{n}"#),
            (#"\unit{\metre\tothe{-2}}"#, #"\mathrm{m}^{-2}"#),
            (#"\unit{\per\metre\tothe{-2}}"#, #"\mathrm{m}^{2}"#),
            (#"\unit{\per\metre\tothe{-1}}"#, #"\mathrm{m}"#),
            (#"\unit{\per\metre\tothe{0.5}}"#, #"\mathrm{m}^{-0.5}"#),
            (#"\unit{\per\kWh}"#, #"\mathrm{kW}^{-1}\, \mathrm{h}"#),
            (#"\unit{\square\kWh}"#, #"\mathrm{kW}^{2}\, \mathrm{h}"#),
            (#"\unit{\kWh}"#, #"\mathrm{kWh}"#),
            (#"\unit{\kWh\metre}"#, #"\mathrm{kW}\, \mathrm{h}\, \mathrm{m}"#),
            (#"\unit{\square\decibel}"#, #"\mathrm{dB}^{2}"#),
            (#"\unit{}"#, ""),
            (#"\unit{ \metre }"#, #"\mathrm{m}"#),
            (#"x\unit{\metre}^2"#, #"x\mathrm{m}^{2}"#),
            (#"\unit{\metre}^2"#, #"\mathrm{m}^{2}"#),
        ])
    }

    func testAllUnits() {
        check([
            (#"\unit{\ampere\candela\kelvin\kilogram\metre\meter\mole\second}"#,
             #"\mathrm{A}\, \mathrm{cd}\, \mathrm{K}\, \mathrm{kg}\, \mathrm{m}\, \mathrm{m}\, \mathrm{mol}\, \mathrm{s}"#),
            (#"\unit{\becquerel\degreeCelsius\coulomb\farad\gray\hertz\henry\joule\lumen\katal\lux}"#,
             #"\mathrm{Bq}\, \mathrm{\degree C}\, \mathrm{C}\, \mathrm{F}\, \mathrm{Gy}\, \mathrm{Hz}\, \mathrm{H}\, \mathrm{J}\, \mathrm{lm}\, \mathrm{kat}\, \mathrm{lx}"#),
            (#"\unit{\newton\ohm\pascal\radian\siemens\sievert\steradian\tesla\volt\watt\weber}"#,
             #"\mathrm{N}\, \mathrm{\Omega }\, \mathrm{Pa}\, \mathrm{rad}\, \mathrm{S}\, \mathrm{Sv}\, \mathrm{sr}\, \mathrm{T}\, \mathrm{V}\, \mathrm{W}\, \mathrm{Wb}"#),
            (#"\unit{\astronomicalunit\bel\decibel\dalton\day\electronvolt\hectare\hour\litre\liter\minute\neper\tonne}"#,
             #"\mathrm{au}\, \mathrm{B}\, \mathrm{dB}\, \mathrm{Da}\, \mathrm{d}\, \mathrm{eV}\, \mathrm{ha}\, \mathrm{h}\, \mathrm{L}\, \mathrm{L}\, \mathrm{min}\, \mathrm{Np}\, \mathrm{t}"#),
            (#"\unit{\arcminute}"#, #"{}^{\mathrm{\prime }}"#),
            (#"\unit{\arcsecond}"#, #"{}^{\mathrm{\prime \prime }}"#),
            (#"\unit{\degree}"#, #"\mathrm{\degree }"#),
            (#"\unit{\percent}"#, #"\mathrm{\% }"#),
            (#"\unit{\degreeCelsius}"#, #"\mathrm{\degree C}"#),
            (#"\unit{\celsius}"#, #"\mathrm{\degree C}"#),
            (#"\unit{\atomicmassunit\bar\barn\knot\mmHg\nauticalmile}"#,
             #"\mathrm{u}\, \mathrm{bar}\, \mathrm{b}\, \mathrm{kn}\, \mathrm{mmHg}\, \mathrm{M}"#),
            (#"\unit{\bohr\clight\electronmass\elementarycharge\hartree}"#,
             #"\mathit{a}_{\mathrm{0}}\, \mathit{c}_{\mathrm{0}}\, \mathit{m}_{\mathrm{e}}\, \mathit{e}\, \mathit{E}_{\mathrm{h}}"#),
            (#"\unit{\planckbar}"#, #"\mathrm{\hbar }"#),
            (#"\unit{\angstrom}"#, #"\mathrm{\angstrom }"#),
            (#"\unit{\kibi\byte\mebi\bit\gibi\bit\tebi\bit\pebi\bit\exbi\bit\zebi\bit\yobi\bit}"#,
             #"\mathrm{KiB}\, \mathrm{Mibit}\, \mathrm{Gibit}\, \mathrm{Tibit}\, \mathrm{Pibit}\, \mathrm{Eibit}\, \mathrm{Zibit}\, \mathrm{Yibit}"#),
            (#"\unit{\quecto\metre\ronto\metre\yocto\metre\zepto\metre\atto\metre\femto\metre\pico\metre\nano\metre\micro\metre\milli\metre\centi\metre\deci\metre}"#,
             #"\mathrm{qm}\, \mathrm{rm}\, \mathrm{ym}\, \mathrm{zm}\, \mathrm{am}\, \mathrm{fm}\, \mathrm{pm}\, \mathrm{nm}\, \mathrm{\mu m}\, \mathrm{mm}\, \mathrm{cm}\, \mathrm{dm}"#),
            (#"\unit{\deca\metre\deka\metre\hecto\metre\kilo\metre\mega\metre\giga\metre\tera\metre\peta\metre\exa\metre\zetta\metre\yotta\metre\ronna\metre\quetta\metre}"#,
             #"\mathrm{dam}\, \mathrm{dam}\, \mathrm{hm}\, \mathrm{km}\, \mathrm{Mm}\, \mathrm{Gm}\, \mathrm{Tm}\, \mathrm{Pm}\, \mathrm{Em}\, \mathrm{Zm}\, \mathrm{Ym}\, \mathrm{Rm}\, \mathrm{Qm}"#),
        ])
    }

    /// The package knows short names of units with common prefixes.
    func testAbbreviations() {
        check([
            (#"\unit{\A\pA\nA\uA\mA\kA\Hz\mHz\kHz\MHz\GHz\THz\mol\fmol\pmol\nmol\umol\mmol\kmol}"#,
             #"\mathrm{A}\, \mathrm{pA}\, \mathrm{nA}\, \mathrm{\mu A}\, \mathrm{mA}\, \mathrm{kA}\, \mathrm{Hz}\, \mathrm{mHz}\, \mathrm{kHz}\, \mathrm{MHz}\, \mathrm{GHz}\, \mathrm{THz}\, \mathrm{mol}\, \mathrm{fmol}\, \mathrm{pmol}\, \mathrm{nmol}\, \mathrm{\mu mol}\, \mathrm{mmol}\, \mathrm{kmol}"#),
            (#"\unit{\V\pV\nV\uV\mV\kV\hl\l\ml\ul\hL\L\mL\uL\fg\pg\ng\ug\mg\g\kg}"#,
             #"\mathrm{V}\, \mathrm{pV}\, \mathrm{nV}\, \mathrm{\mu V}\, \mathrm{mV}\, \mathrm{kV}\, \mathrm{hL}\, \mathrm{L}\, \mathrm{mL}\, \mathrm{\mu L}\, \mathrm{hL}\, \mathrm{L}\, \mathrm{mL}\, \mathrm{\mu L}\, \mathrm{fg}\, \mathrm{pg}\, \mathrm{ng}\, \mathrm{\mu g}\, \mathrm{mg}\, \mathrm{g}\, \mathrm{kg}"#),
            (#"\unit{\W\nW\uW\mW\kW\MW\GW\J\uJ\mJ\kJ\eV\meV\keV\MeV\GeV\TeV\m\pm\nm\um\mm\cm\dm\km}"#,
             #"\mathrm{W}\, \mathrm{nW}\, \mathrm{\mu W}\, \mathrm{mW}\, \mathrm{kW}\, \mathrm{MW}\, \mathrm{GW}\, \mathrm{J}\, \mathrm{\mu J}\, \mathrm{mJ}\, \mathrm{kJ}\, \mathrm{eV}\, \mathrm{meV}\, \mathrm{keV}\, \mathrm{MeV}\, \mathrm{GeV}\, \mathrm{TeV}\, \mathrm{m}\, \mathrm{pm}\, \mathrm{nm}\, \mathrm{\mu m}\, \mathrm{mm}\, \mathrm{cm}\, \mathrm{dm}\, \mathrm{km}"#),
            (#"\unit{\K\dB\F\fF\pF\nF\uF\mF\H\fH\pH\nH\uH\mH\C\nC\uC\mC\T\uT\mT\N\mN\kN\MN}"#,
             #"\mathrm{K}\, \mathrm{dB}\, \mathrm{F}\, \mathrm{fF}\, \mathrm{pF}\, \mathrm{nF}\, \mathrm{\mu F}\, \mathrm{mF}\, \mathrm{H}\, \mathrm{fH}\, \mathrm{pH}\, \mathrm{nH}\, \mathrm{\mu H}\, \mathrm{mH}\, \mathrm{C}\, \mathrm{nC}\, \mathrm{\mu C}\, \mathrm{mC}\, \mathrm{T}\, \mathrm{\mu T}\, \mathrm{mT}\, \mathrm{N}\, \mathrm{mN}\, \mathrm{kN}\, \mathrm{MN}"#),
            (#"\unit{\Pa\kPa\MPa\GPa\mohm\kohm\Mohm\s\as\fs\ps\ns\us\ms}"#,
             #"\mathrm{Pa}\, \mathrm{kPa}\, \mathrm{MPa}\, \mathrm{GPa}\, \mathrm{m\Omega }\, \mathrm{k\Omega }\, \mathrm{M\Omega }\, \mathrm{s}\, \mathrm{as}\, \mathrm{fs}\, \mathrm{ps}\, \mathrm{ns}\, \mathrm{\mu s}\, \mathrm{ms}"#),
        ])
    }

    func testPerModes() {
        check([
            (#"\unit[per-mode=fraction]{\joule\per\mole\per\kelvin}"#, #"\frac{\mathrm{J}}{\mathrm{mol}\, \mathrm{K}}"#),
            (#"\unit[per-mode=fraction]{\per\second}"#, #"\frac{1}{\mathrm{s}}"#),
            (#"\unit[per-mode=fraction]{\metre\squared}"#, #"\mathrm{m}^{2}"#),
            (#"\unit[per-mode=power-positive-first]{\ampere\per\mole\second}"#, #"\mathrm{A}\, \mathrm{s}\, \mathrm{mol}^{-1}"#),
            (#"\unit[per-mode=power-positive-first]{\per\mole}"#, #"\mathrm{mol}^{-1}"#),
            (#"\unit[per-mode=symbol]{\joule\per\mole\per\kelvin}"#, #"\mathrm{J}/(\mathrm{mol}\, \mathrm{K})"#),
            (#"\unit[per-mode=symbol]{\joule\per\mole}"#, #"\mathrm{J}/\mathrm{mol}"#),
            (#"\unit[per-mode=symbol]{\metre\squared\per\second}"#, #"\mathrm{m}^{2}\! /\mathrm{s}"#),
            (#"\unit[per-mode=symbol]{\metre\per\second\squared}"#, #"\mathrm{m}/\mathrm{s}^{2}"#),
            (#"\unit[per-mode=symbol]{\per\second}"#, #"1/\mathrm{s}"#),
            (#"\unit[per-mode=symbol,bracket-unit-denominator=false]{\joule\per\mole\per\kelvin}"#,
             #"\mathrm{J}/\mathrm{mol}\, \mathrm{K}"#),
            (#"\unit[per-mode=symbol,per-symbol=\ \text{per}\ ]{\joule\per\mole}"#, #"\mathrm{J}\  \mathrm{per}\  \mathrm{mol}"#),
            (#"\unit[per-mode=symbol,per-symbol-script-correction=]{\metre\squared\per\second}"#, #"\mathrm{m}^{2}/\mathrm{s}"#),
            (#"\unit[per-mode=repeated-symbol]{\joule\per\mole\per\kelvin}"#, #"\mathrm{J}/\mathrm{mol}/\mathrm{K}"#),
            (#"\unit[per-mode=repeated-symbol]{\per\mole\per\kelvin}"#, #"1/\mathrm{mol}/\mathrm{K}"#),
            (#"\unit[per-mode=repeated-symbol]{\per\mole\kelvin}"#, #"1/\mathrm{mol}\, \mathrm{K}"#),
            (#"\unit[per-mode=single-symbol]{\per\metre}"#, #"\mathrm{m}^{-1}"#),
            (#"\unit[per-mode=single-symbol]{\metre\per\second}"#, #"\mathrm{m}/\mathrm{s}"#),
            (#"\unit[per-mode=single-symbol]{\joule\per\mole\per\kelvin}"#, #"\mathrm{J}\, \mathrm{mol}^{-1}\, \mathrm{K}^{-1}"#),
            (#"\unit[per-mode=single-symbol]{\joule\per\mole\per\kelvin\per\second}"#,
             #"\mathrm{J}/(\mathrm{mol}\, \mathrm{K}\, \mathrm{s})"#),
            (#"\unit[per-mode=reciprocal]{\metre\per\second}"#, #"\mathrm{m}\, \mathrm{s}^{-1}"#),
            (#"\unit[per-mode=symbol]{\metre\tothe{-2}}"#, #"1/\mathrm{m}^{2}"#),
            (#"\unit[sticky-per]{\pascal\per\gray\henry}"#, #"\mathrm{Pa}\, \mathrm{Gy}^{-1}\, \mathrm{H}^{-1}"#),
            (#"\unit[sticky-per=false]{\pascal\per\gray\henry}"#, #"\mathrm{Pa}\, \mathrm{Gy}^{-1}\, \mathrm{H}"#),
            (#"\unit[inter-unit-product=\ensuremath{{}\cdot{}}]{\farad\squared\lumen\candela}"#,
             #"\mathrm{F}^{2}{}\cdot {}\mathrm{lm}{}\cdot {}\mathrm{cd}"#),
            (#"\unit[inter-unit-product=\cdot]{\kg\metre\per\second}"#, #"\mathrm{kg}\cdot \mathrm{m}\cdot \mathrm{s}^{-1}"#),
            (#"\unit[power-half-as-sqrt]{\volt\tothe{0.5}}"#, #"\sqrt{\mathrm{V}}"#),
            (#"\unit[power-half-as-sqrt]{\nano\volt\per\hertz\tothe{0.5}}"#, #"\mathrm{nV}\, \mathrm{Hz}^{-0.5}"#),
            (#"\unit[power-half-as-sqrt,per-mode=symbol]{\nano\volt\per\hertz\tothe{0.5}}"#, #"\mathrm{nV}/\sqrt{\mathrm{Hz}}"#),
            (#"\unit[output-decimal-marker={,}]{\metre\tothe{1.5}}"#, #"\mathrm{m}^{1{,}5}"#),
        ])
    }

    /// The brackets in the mode `phrase` follow the manual of version 3.6. Version 3.4 leaves them out.
    func testQualifiers() {
        check([
            (#"\unit{\kilogram\of{pol}\squared\per\mole\of{cat}\per\hour}"#,
             #"\mathrm{kg}^{2}_{\mathrm{pol}}\, \mathrm{mol}^{-1}_{\mathrm{cat}}\, \mathrm{h}^{-1}"#),
            (#"\unit[qualifier-mode=bracket]{\kilogram\of{pol}\squared\per\mole\of{cat}\per\hour}"#,
             #"\mathrm{kg}(\mathrm{pol})^{2}\, \mathrm{mol}(\mathrm{cat})^{-1}\, \mathrm{h}^{-1}"#),
            (#"\unit[qualifier-mode=combine]{\deci\bel\of{i}}"#, #"\mathrm{dBi}"#),
            (#"\unit[qualifier-mode=phrase,qualifier-phrase=\ \text{of}\ ]{\kilogram\of{pol}\squared\per\mole\of{cat}\per\hour}"#,
             #"(\mathrm{kg}\  \mathrm{of}\  \mathrm{pol})^{2}\, (\mathrm{mol}\  \mathrm{of}\  \mathrm{cat})^{-1}\, \mathrm{h}^{-1}"#),
            (#"\unit[qualifier-mode=phrase,qualifier-phrase=\ ]{\kilogram\of{pol}}"#, #"\mathrm{kg}\  \mathrm{pol}"#),
            (#"\unit[per-mode=symbol]{\metre\of{x}\per\second}"#, #"\mathrm{m}_{\mathrm{x}}/\mathrm{s}"#),
            (#"\unit[per-mode=symbol]{\metre\of{x}\squared\per\second}"#, #"\mathrm{m}^{2}_{\mathrm{x}}\! /\mathrm{s}"#),
        ])
    }

    /// Units can also be written with characters, alone or together with commands.
    func testLiteralUnits() {
        check([
            (#"\unit{kg.m.s^{-2}}"#, #"\mathrm{kg}\, \mathrm{m}\, \mathrm{s}^{-2}"#),
            (#"\unit{g_{polymer}~mol_{cat}.s^{-1}}"#,
             #"\mathrm{g}_{\mathrm{polymer}}\, \mathrm{mol}_{\mathrm{cat}}\, \mathrm{s}^{-1}"#),
            (#"\unit{m/s}"#, #"\mathrm{m}/\mathrm{s}"#),
            (#"\unit{m/s/K}"#, #"\mathrm{m}/\mathrm{s}/\mathrm{K}"#),
            (#"\unit{a.b/c.d}"#, #"\mathrm{a}\, \mathrm{b}/\mathrm{c}\, \mathrm{d}"#),
            (#"\unit{\text{m}/s}"#, #"\mathrm{m}/\mathrm{s}"#),
            (#"\unit{m^2}"#, #"\mathrm{m}^{2}"#),
            (#"\unit{m.s^-1}"#, #"\mathrm{m}\, \mathrm{s}^{-}\mathrm{1}"#),
            (#"\unit{m^2/s}"#, #"\mathrm{m}^{2}/\mathrm{s}"#),
            (#"\unit{\metre x}"#, #"\mathrm{mx}"#),
            (#"\unit{\metre^2}"#, #"\mathrm{m}^{2}"#),
            (#"\unit{\kilo g}"#, #"\mathrm{kg}"#),
            (#"\unit{k\metre/\second}"#, #"\mathrm{km}/\mathrm{s}"#),
            (#"\unit{\metre\squared x}"#, #"\mathrm{m}^{2}\mathrm{x}"#),
            (#"\unit{\square\metre x}"#, #"\mathrm{m}^{2}\mathrm{x}"#),
            (#"\unit{x\per\second}"#, #"\mathrm{x}/\mathrm{s}"#),
            (#"\unit{\per\metre x}"#, #"\mathrm{mx}"#),
            (#"\unit{\metre\of{y}x}"#, #"\mathrm{m\  (y)x}"#),
            (#"\unit{\raiseto{4}\metre x}"#, #"\mathrm{m}^{4}\mathrm{x}"#),
            (#"\unit{\metre\tothe{3}x}"#, #"\mathrm{m}^{3}\mathrm{x}"#),
            (#"\unit{\metre\pm}"#, #"\mathrm{m}\, \mathrm{pm}"#),
            (#"\unit{\kWh/\hour}"#, #"\mathrm{kWh}/\mathrm{h}"#),
            (#"\unit{\degree F}"#, #"\mathrm{\degree F}"#),
            (#"\unit{\pm x}"#, #"\mathrm{pmx}"#),
            (#"\unit{{\metre}}"#, #"\mathrm{m}"#),
            (#"\unit{\mathrm{m}}"#, #"\mathrm{m}"#),
            (#"\unit{m_a^2}"#, #"\mathrm{m}^{2}_{\mathrm{a}}"#),
            (#"\unit{kg m}"#, #"\mathrm{kgm}"#),
            (#"\unit{1/s}"#, #"\mathrm{1}/\mathrm{s}"#),
            (#"\unit[inter-unit-product=\cdot]{kg.m}"#, #"\mathrm{kg}\cdot \mathrm{m}"#),
            (#"\unit[parse-units=false]{\metre\per\second}"#, #"\mathrm{m}/\mathrm{s}"#),
            (#"\unit{a_b/c}"#, #"\mathrm{a}_{\mathrm{b}}/\mathrm{c}"#),
            (#"\unit{\square{x}}"#, #"\mathrm{x}^{2}"#),
            (#"\unit{m..s}"#, #"\mathrm{m}\, \, \mathrm{s}"#),
            (#"\unit{^2}"#, "{}^{2}"),
            (#"\unit{µm}"#, #"\mathrm{\mu m}"#),
            (#"\unit{\text{a b}}"#, #"\mathrm{a\  b}"#),
            (#"\unit{\text{°C}}"#, #"\mathrm{\degree C}"#),
            (#"\unit{\text{Å}}"#, #"\mathrm{\angstrom }"#),
            (#"\unit{\text{\degree}}"#, #"\mathrm{\degree }"#),
            (#"\unit{\ensuremath{\mu}m}"#, #"\mathrm{\mu m}"#),
            (#"\unit{kg/m³}"#, #"\mathrm{kg}/\mathrm{m}^{3}"#),
            (#"\unit{Å}"#, #"\mathrm{\angstrom }"#),
            (#"\unit{Ω·m}"#, #"\mathrm{\Omega \cdot m}"#),
            (#"\unit{\mu m}"#, #"\mathrm{\mu m}"#),
            (#"\unit{\$/\kWh}"#, #"\mathrm{\$ }/\mathrm{kWh}"#),
            (#"\unit{e^{-}}"#, #"\mathrm{e}^{-}"#),
            (#"\unit{m^{\kilo}}"#, #"\mathrm{m}^{k}"#),
            (#"\unit{\sqrt{\hertz}}"#, #"\mathrm{\sqrt{\mathrm{Hz}}}"#),
            (#"\unit{\frac{\metre}{\second}}"#, #"\mathrm{\frac{\mathrm{m}}{\mathrm{s}}}"#),
            (#"\unit{\micro m}"#, #"\mathrm{\mu m}"#),
            (#"\unit{m²}"#, #"\mathrm{m}^{2}"#),
            (#"\unit{s⁻¹}"#, #"\mathrm{s}^{-1}"#),
            (#"\unit{\metre²}"#, #"\mathrm{m}^{2}"#),
            (#"\unit{a~b}"#, #"\mathrm{a}\, \mathrm{b}"#),
            (#"\unit{\text{m²}}"#, #"\mathrm{m}^{\mathrm{2}}"#),
            (#"\unit{\mbox{m}}"#, #"\mathrm{m}"#),
        ])
    }

    /// The package leaves out a slash without anything in front. It needs another package for `\cancel`.
    func testUnusualUnits() {
        check([
            (#"\unit{/s}"#, #"\mathrm{s}"#),
            (#"\unit{s/}"#, #"\mathrm{s}/"#),
            (#"\unit{.s}"#, #"\mathrm{s}"#),
            (#"\unit{s.}"#, #"\mathrm{s}\, "#),
            (#"\unit{\cancel\metre\second}"#, #"\cancel{\mathrm{m}}\, \mathrm{s}"#),
            (#"\unit{\cancel\metre\squared\per\metre}"#, #"\cancel{\mathrm{m}^{2}}\, \mathrm{m}^{-1}"#),
            (#"\unit{\highlight{red}\metre\second}"#, #"\mathrm{m}\, \mathrm{s}"#),
        ])
    }

    /// The same unit gives the same result in every style, so only the mode of the formula decides between the two options.
    func testPerModeOfTheFormula() {
        let unit = #"\unit[display-per-mode=fraction,inline-per-mode=symbol]{\metre\per\second}"#
        check([
            ("$$\(unit)$$", #"\frac{\mathrm{m}}{\mathrm{s}}"#),
            ("$\(unit)$", #"\textstyle \mathrm{m}/\mathrm{s}"#),
            (#"\unit[per-mode=symbol-or-fraction]{\metre\per\second}"#, #"\frac{\mathrm{m}}{\mathrm{s}}"#),
        ])
    }

    /// Options of a unit apply if it is the only one. They are stronger than those of the command.
    func testOptionsOfUnits() {
        check([
            (#"\unit[inter-unit-product=\cdot]{\kWh}"#, #"\mathrm{kWh}"#),
            (#"\unit[per-mode=symbol]{\kWh}\unit{\metre\per\second}"#, #"\mathrm{kWhm}\, \mathrm{s}^{-1}"#),
        ])
    }

    func testInvalidUnits() {
        let errors = [
            (#"\unit{\foo}"#, #"Invalid command \foo"#),
            (#"\unit{\metre\per\foo}"#, #"Invalid command \foo"#),
            (#"\unit{\per}"#, #"There is no unit after \per"#),
            (#"\unit{\metre\per}"#, #"There is no unit after \per"#),
            (#"\unit{\squared}"#, #"There is no unit in front of \squared"#),
            (#"\unit{\tothe{2}\metre}"#, #"There is no unit in front of \tothe"#),
            (#"\unit{\of{x}\metre}"#, #"There is no unit in front of \of"#),
            (#"\unit{\metre\square}"#, "There is no unit after a power"),
            (#"\unit{\kilo}"#, "There is no unit after the prefix k"),
            (#"\unit{\per\per\metre}"#, #"A unit cannot have two parts like \per"#),
            (#"\unit[sticky-per]{\metre\per\second\per\kelvin}"#, #"A unit cannot have two parts like \per"#),
            (#"\unit{\square\metre\squared}"#, #"A unit cannot have two parts like \squared"#),
            (#"\unit{\kilo\kilogram}"#, #"A unit cannot have two parts like \kilo"#),
            (#"\unit{\metre\of{x}\of{y}}"#, #"A unit cannot have two parts like \of"#),
            (#"\unit{\per\metre\tothe{n}}"#, "The power 'n' of a unit of siunitx is not a number"),
            (#"\unit[forbid-literal-units]{m}"#, "The unit 'm' of siunitx is not made of commands"),
            (#"\unit{m^}"#, "The unit 'm^' of siunitx ends with ^"),
            (#"\unit{日}"#, #"The character '日' has to be inside \text"#),
            (#"\unit{\tothe}"#, #"Missing { after \tothe"#),
            (#"\unit{\metre x\raiseto}"#, #"Missing { after \raiseto"#),
            (#"\unit{\unit{\metre}}"#, #"\unit cannot be part of an option or a unit of siunitx"#),
            (#"\unit"#, #"Missing { after \unit"#),
        ]
        for (formula, message) in errors { XCTAssertEqual(self.error(formula), message, formula) }
    }

    // MARK: - Quantities and angles

    func testQuantities() {
        check([
            (#"\qty{1.23}{\metre}"#, #"1.23\, \mathrm{m}"#),
            (#"\qty{1.23(4)e5}{\metre\per\second}"#, #"1.23(4)\times 10^{5}\, \mathrm{m}\, \mathrm{s}^{-1}"#),
            (#"\qty{<1}{\kg}"#, #"{<}1\, \mathrm{kg}"#),
            (#"\qty{-5}{\degreeCelsius}"#, #"-5\, \mathrm{\degree C}"#),
            (#"\qty{5}{}"#, "5"),
            (#"\qty{}{\metre}"#, #"\mathrm{m}"#),
            (#"\qty{}{}"#, ""),
            (#"\qty{12345}{\metre\squared}^2"#, #"12\, 345\, \mathrm{m}^{2}{}^{2}"#),
            (#"2\qty{1}{\metre}"#, #"21\, \mathrm{m}"#),
            (#"\qty{1e3}{m/s}"#, #"1\times 10^{3}\, \mathrm{m}/\mathrm{s}"#),
            (#"\qty[per-mode=symbol]{5}{\per\second}"#, #"5/\mathrm{s}"#),
            (#"\qty[per-mode=fraction]{5}{\per\second}"#, #"5\, \frac{1}{\mathrm{s}}"#),
            (#"\qty[per-mode=repeated-symbol]{5}{\per\second\per\metre}"#, #"5/\mathrm{s}/\mathrm{m}"#),
            (#"\qty{5}{1/s}"#, #"5\, \mathrm{1}/\mathrm{s}"#),
            (#"\qty[quantity-product={}]{5}{\metre}"#, #"5\mathrm{m}"#),
            (#"\qty[quantity-product=\ ]{5}{\metre}"#, #"5\  \mathrm{m}"#),
            (#"\qty[number-unit-product=~]{5}{\metre}"#, #"5\  \mathrm{m}"#),
            (#"\qty[quantity-product=\cdot]{5}{\metre}"#, #"5\cdot \mathrm{m}"#),
            (#"\qty[mode=text,round-mode=places]{2.67234}{\milli\volt}"#, #"2.67\, \mathrm{mV}"#),
            (#"\qty[parse-numbers=false]{\sqrt{2}}{\metre}"#, #"\sqrt{2}\, \mathrm{m}"#),
            (#"\qty[parse-numbers=false]{}{\metre}"#, #"\mathrm{m}"#),
            (#"\qty{1}{'}"#, #"1\, {}^{\mathrm{\prime }}"#),
            (#"\unit{''}"#, #"{}^{\mathrm{\prime \prime }}"#),
            (#"\unit{m'}"#, #"\mathrm{m}^{\mathrm{\prime }}"#),
            (#"\qty[sticky-per,per-mode=symbol]{1}{\per\second\metre}"#, #"1/(\mathrm{s}\, \mathrm{m})"#),
        ])
    }

    func testUnitsOfAngles() {
        check([
            (#"\qty{5}{\degree}"#, #"5\mathrm{\degree }"#),
            (#"\qty{5}{\arcminute}"#, #"5{}^{\mathrm{\prime }}"#),
            (#"\qty{5}{\arcsecond}"#, #"5{}^{\mathrm{\prime \prime }}"#),
            (#"\qty{5}{\percent}"#, #"5\, \mathrm{\% }"#),
            (#"\qty{5}{\kWh}"#, #"5\, \mathrm{kWh}"#),
            (#"\qty{5}{\degree\per\second}"#, #"5\, \mathrm{\degree }\, \mathrm{s}^{-1}"#),
        ])
    }

    /// The space in front of a degree and the missing one inside `\kWh` are options of these units. The
    /// manual says that the options of a command can change them, but the package does not do it.
    func testOptionsOfTheOnlyUnit() {
        check([
            (#"\unit[inter-unit-product=\cdot]{\kilo\watt\hour}"#, #"\mathrm{kW}\cdot \mathrm{h}"#),
            (#"\unit[inter-unit-product=\cdot]{\kWh\second}"#, #"\mathrm{kW}\cdot \mathrm{h}\cdot \mathrm{s}"#),
            (#"\qty[inter-unit-product=\cdot]{5}{\kWh}"#, #"5\, \mathrm{kWh}"#),
            (#"\qty[quantity-product=\quad]{1}{\degree}"#, #"1\mathrm{\degree }"#),
            (#"\qty[quantity-product=\quad]{1}{\metre}"#, #"1\quad \mathrm{m}"#),
            (#"\qty[quantity-product=\quad]{1}{\arcminute}"#, #"1{}^{\mathrm{\prime }}"#),
            (#"\qty[quantity-product=\quad]{1}{\arcsecond}"#, #"1{}^{\mathrm{\prime \prime }}"#),
            (#"\qty[quantity-product=\quad]{1}{\percent}"#, #"1\quad \mathrm{\% }"#),
            (#"\qty[quantity-product=\quad]{1}{\degree\per\second}"#, #"1\quad \mathrm{\degree }\, \mathrm{s}^{-1}"#),
            (#"\qty[prefix-mode=combine-exponent]{5e3}{\degree}"#, #"5\times 10^{3}\mathrm{\degree }"#),
            (#"\qty[prefix-mode=combine-exponent]{5e3}{\percent}"#, #"5\times 10^{3}\, \mathrm{\% }"#),
            (#"\qty[prefix-mode=combine-exponent]{5e3}{\degree\per\second}"#, #"5\, \mathrm{k\degree }\, \mathrm{s}^{-1}"#),
        ])
    }

    func testUncertainQuantities() {
        check([
            (#"\qty{12.3(4)}{\kilo\gram}"#, #"12.3(4)\, \mathrm{kg}"#),
            (#"\qty[separate-uncertainty]{12.3(4)}{\kilo\gram}"#, #"(12.3\pm 0.4)\, \mathrm{kg}"#),
            (#"\qty[separate-uncertainty]{12.3(4)e6}{\kilo\gram}"#, #"(12.3\pm 0.4)\times 10^{6}\, \mathrm{kg}"#),
            (#"\qty[separate-uncertainty,separate-uncertainty-units=repeat]{12.3(4)}{\kilo\gram}"#,
             #"12.3\, \mathrm{kg}\pm 0.4\, \mathrm{kg}"#),
            (#"\qty[separate-uncertainty,separate-uncertainty-units=repeat]{12.3(4)e6}{\kilo\gram}"#,
             #"12.3\times 10^{6}\, \mathrm{kg}\pm 0.4\times 10^{6}\, \mathrm{kg}"#),
            (#"\qty[separate-uncertainty,separate-uncertainty-units=single]{12.3(4)}{\kilo\gram}"#, #"12.3\pm 0.4\, \mathrm{kg}"#),
            (#"\qty[separate-uncertainty,separate-uncertainty-units=single]{12.3(4)e6}{\kilo\gram}"#,
             #"12.3\pm 0.4\times 10^{6}\, \mathrm{kg}"#),
            (#"\qty[separate-uncertainty]{<12.3(4)}{\kilo\gram}"#, #"{<}(12.3\pm 0.4)\, \mathrm{kg}"#),
            (#"\qty[separate-uncertainty]{12.3(4)}{}"#, #"(12.3\pm 0.4)"#),
            (#"\qty[separate-uncertainty]{12.3(4)e5}{}"#, #"(12.3\pm 0.4)\times 10^{5}"#),
            (#"\qty{12.3(4:5)}{\kilo\gram}"#, #"12.3{}^{+0.4}_{-0.5}\, \mathrm{kg}"#),
            (#"\qty{12.3(4)(5)}{\kilo\gram}"#, #"(12.3\pm 0.4\pm 0.5)\, \mathrm{kg}"#),
            (#"\qty{12.3(4:5)(6)}{\kilo\gram}"#, #"(12.3{}^{+0.4}_{-0.5}\pm 0.6)\, \mathrm{kg}"#),
            (#"\qty[separate-uncertainty,bracket-negative-numbers]{-12.3(4)}{\kilo\gram}"#, #"((12.3\pm 0.4))\, \mathrm{kg}"#),
            (#"\qty[bracket-negative-numbers]{-12.3}{\kilo\gram}"#, #"(12.3)\, \mathrm{kg}"#),
            (#"\qty[separate-uncertainty]{12.3(4)}{\degree}"#, #"(12.3\pm 0.4)\mathrm{\degree }"#),
        ])
    }

    /// The power of ten becomes the prefix of the first unit.
    func testCombiningExponents() {
        check([
            (#"\qty[prefix-mode=combine-exponent]{1.7e3}{\kilo\gram}"#, #"1.7\, \mathrm{Mg}"#),
            (#"\qty[prefix-mode=combine-exponent]{1e4}{\milli\metre\squared\second}"#, #"1\, \mathrm{dm}^{2}\, \mathrm{s}"#),
            (#"\qty[prefix-mode=combine-exponent]{4e3}{\per\milli\metre}"#, #"4\, \mathrm{\mu m}^{-1}"#),
            (#"\qty[prefix-mode=combine-exponent]{1.7e3}{\gram}"#, #"1.7\, \mathrm{kg}"#),
            (#"\qty[prefix-mode=combine-exponent]{1.7}{\kilo\gram}"#, #"1.7\, \mathrm{kg}"#),
            (#"\qty[prefix-mode=combine-exponent]{1e-3}{\kilo\gram}"#, #"1\, \mathrm{g}"#),
            (#"\qty[prefix-mode=combine-exponent,exponent-mode=engineering]{12345}{\metre}"#, #"12.345\, \mathrm{km}"#),
            (#"\qty[prefix-mode=combine-exponent,exponent-mode=fixed,fixed-exponent=3]{1700}{\gram}"#, #"1.700\, \mathrm{kg}"#),
            (#"\qty[prefix-mode=combine-exponent]{1e6}{\metre\squared}"#, #"1\, \mathrm{km}^{2}"#),
            (#"\qty[prefix-mode=combine-exponent]{1.2(3)e3}{\metre}"#, #"1.2(3)\, \mathrm{km}"#),
            (#"\qty[prefix-mode=combine-exponent]{1e1}{\metre}"#, #"1\, \mathrm{dam}"#),
            (#"\qty[exponent-to-prefix]{1700e3}{\g}"#, #"1700\, \mathrm{kg}"#),
            (#"\qty[prefix-mode=combine-exponent]{17e30}{\metre}"#, #"17\, \mathrm{Qm}"#),
            (#"\qty[prefix-mode=combine-exponent]{}{\metre}"#, #"\mathrm{m}"#),
        ])
    }

    /// The prefixes become a power of ten.
    func testExtractingPrefixes() {
        check([
            (#"\qty[prefix-mode=extract-exponent]{1.7}{\mega\gram}"#, #"1.7\times 10^{3}\, \mathrm{kg}"#),
            (#"\qty[prefix-mode=extract-exponent,extract-mass-in-kilograms=false]{1.7}{\mega\gram}"#,
             #"1.7\times 10^{6}\, \mathrm{g}"#),
            (#"\qty[prefix-mode=extract-exponent]{1.7}{\kilo\gram}"#, #"1.7\, \mathrm{kg}"#),
            (#"\qty[prefix-mode=extract-exponent]{1.7}{\gram}"#, #"1.7\times 10^{-3}\, \mathrm{kg}"#),
            (#"\qty[prefix-mode=extract-exponent]{1.7}{\metre\per\milli\second}"#,
             #"1.7\times 10^{3}\, \mathrm{m}\, \mathrm{s}^{-1}"#),
            (#"\qty[prefix-mode=extract-exponent]{1.7e2}{\kilo\metre\squared}"#, #"1.7\times 10^{8}\, \mathrm{m}^{2}"#),
            (#"\qty[prefix-mode=extract-exponent]{1.7e-3}{\kilo\metre}"#, #"1.7\, \mathrm{m}"#),
            (#"\qty[prefix-mode=extract-exponent,exponent-mode=fixed]{1.7}{\kilo\metre}"#, #"1700\, \mathrm{m}"#),
            (#"\qty[prefix-mode=extract-exponent]{17}{\milli\volt\per\micro\second}"#,
             #"17\times 10^{3}\, \mathrm{V}\, \mathrm{s}^{-1}"#),
            (#"\qty[prefix-mode=extract-exponent]{0}{\kilo\metre}"#, #"0\times 10^{3}\, \mathrm{m}"#),
            (#"\qty[prefix-mode=extract-exponent]{1}{\milli\gram\per\kilo\gram}"#,
             #"1\times 10^{-6}\, \mathrm{kg}\, \mathrm{kg}^{-1}"#),
            (#"\qty[prefix-mode=extract-exponent]{1.2(3)}{\kilo\metre}"#, #"1.2(3)\times 10^{3}\, \mathrm{m}"#),
            (#"\qty[prefix-mode=extract-exponent]{5}{km}"#, #"5\, \mathrm{km}"#),
            (#"\qty[prefix-mode=extract-exponent]{5}{\cm\cubed}"#, #"5\times 10^{-6}\, \mathrm{m}^{3}"#),
            (#"\qty[prefix-mode=extract-exponent]{1e2}{\kibi\byte}"#, #"1\times 10^{2}\, \mathrm{KiB}"#),
        ])
    }

    func testAngles() {
        check([
            (#"\ang{10}"#, #"10\mathrm{\degree }"#),
            (#"\ang{12.3}"#, #"12.3\mathrm{\degree }"#),
            (#"\ang{4,5}"#, #"4.5\mathrm{\degree }"#),
            (#"\ang{1;2;3}"#, #"1\mathrm{\degree }2{}^{\mathrm{\prime }}3{}^{\mathrm{\prime \prime }}"#),
            (#"\ang{;;1}"#, #"1{}^{\mathrm{\prime \prime }}"#),
            (#"\ang{+10;;}"#, #"10\mathrm{\degree }"#),
            (#"\ang{-0;1;}"#, #"-1{}^{\mathrm{\prime }}"#),
            (#"\ang{-1;2;3}"#, #"-1\mathrm{\degree }2{}^{\mathrm{\prime }}3{}^{\mathrm{\prime \prime }}"#),
            (#"\ang{0;1;}"#, #"0\mathrm{\degree }1{}^{\mathrm{\prime }}"#),
            (#"\ang{1;}"#, #"1\mathrm{\degree }"#),
            (#"\ang{1;2.5}"#, #"1\mathrm{\degree }2.5{}^{\mathrm{\prime }}"#),
            (#"\ang{;-1;}"#, #"-1{}^{\mathrm{\prime }}"#),
            (#"\ang{}"#, ""),
            (#"\ang{;;}"#, ""),
            (#"\ang{<1;2;}"#, #"{<}1\mathrm{\degree }2{}^{\mathrm{\prime }}"#),
            (#"\ang{1;2;3.45(6)}"#, #"1\mathrm{\degree }2{}^{\mathrm{\prime }}3.45(6){}^{\mathrm{\prime \prime }}"#),
            (#"\ang{12.3(4)}"#, #"12.3(4)\mathrm{\degree }"#),
            (#"\ang{1e2}"#, #"1\times 10^{2}\mathrm{\degree }"#),
            (#"\ang{1.5}+1"#, #"1.5\mathrm{\degree }+1"#),
            (#"\ang{-10}"#, #"-10\mathrm{\degree }"#),
            (#"\ang{1;2;3e4}"#, #"1\mathrm{\degree }2{}^{\mathrm{\prime }}3\times 10^{4}{}^{\mathrm{\prime \prime }}"#),
            (#"\ang{-0;;}"#, ""),
            (#"\ang{\pm 1;2;}"#, #"\pm 1\mathrm{\degree }2{}^{\mathrm{\prime }}"#),
            (#"\ang{-0.5;1;}"#, #"-0.5\mathrm{\degree }1{}^{\mathrm{\prime }}"#),
            (#"\ang{1.5;2.5;3.5}"#, #"1.5\mathrm{\degree }2.5{}^{\mathrm{\prime }}3.5{}^{\mathrm{\prime \prime }}"#),
        ])
    }

    func testAngleOptions() {
        check([
            (#"\ang[angle-separator=\,]{1;2;3}"#, #"1\mathrm{\degree }\, 2{}^{\mathrm{\prime }}\, 3{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-separator=\ ]{;2;3}"#, #"2{}^{\mathrm{\prime }}\  3{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[fill-angle-degrees]{;1;}"#, #"0\mathrm{\degree }1{}^{\mathrm{\prime }}"#),
            (#"\ang[fill-angle-degrees]{;-1;}"#, #"-0\mathrm{\degree }1{}^{\mathrm{\prime }}"#),
            (#"\ang[fill-angle-minutes]{1;;}"#, #"1\mathrm{\degree }0{}^{\mathrm{\prime }}"#),
            (#"\ang[fill-angle-minutes]{1;;3}"#, #"1\mathrm{\degree }0{}^{\mathrm{\prime }}3{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[fill-angle-seconds]{1;2;}"#, #"1\mathrm{\degree }2{}^{\mathrm{\prime }}0{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[fill-angle-seconds]{1;}"#, #"1\mathrm{\degree }0{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[fill-angle-minutes,fill-angle-seconds]{1}"#, #"1\mathrm{\degree }"#),
            (#"\ang[add-arc-degree-zero]{;;1}"#, #"0\mathrm{\degree }1{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc]{3.4}"#, #"3\mathrm{\degree }24{}^{\mathrm{\prime }}0{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc]{-0.5}"#, #"-30{}^{\mathrm{\prime }}0{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc]{7.5}"#, #"7\mathrm{\degree }30{}^{\mathrm{\prime }}0{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc]{12}"#, #"12\mathrm{\degree }"#),
            (#"\ang[angle-mode=arc,fill-angle-minutes,fill-angle-seconds]{12}"#,
             #"12\mathrm{\degree }0{}^{\mathrm{\prime }}0{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc]{1.234567}"#, #"1\mathrm{\degree }14{}^{\mathrm{\prime }}4.4412{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc,round-mode=places]{1.234567}"#,
             #"1\mathrm{\degree }14{}^{\mathrm{\prime }}4.44{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc]{1;2;3}"#, #"1\mathrm{\degree }2{}^{\mathrm{\prime }}3{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc,round-mode=places]{1.5;2;3}"#,
             #"1.5\mathrm{\degree }2{}^{\mathrm{\prime }}3.00{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=decimal]{1;30;}"#, #"1.5\mathrm{\degree }"#),
            (#"\ang[angle-mode=decimal]{;30;}"#, #"0.5\mathrm{\degree }"#),
            (#"\ang[angle-mode=decimal]{1.5}"#, #"1.5\mathrm{\degree }"#),
            (#"\ang[angle-mode=decimal,round-mode=places]{1;2;3}"#, #"1.03\mathrm{\degree }"#),
            (#"\ang[angle-symbol-degree=d,angle-symbol-minute=\text{m}]{1;2;3}"#,
             #"1\, \mathrm{d}2\, \mathrm{m}3{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-symbol-degree=\radian]{1}"#, #"1\, \mathrm{rad}"#),
            (#"\ang[round-mode=places]{1;2;3.456}"#,
             #"1.00\mathrm{\degree }2.00{}^{\mathrm{\prime }}3.46{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[parse-numbers=false]{x}"#, #"x\mathrm{\degree }"#),
            (#"\ang[parse-numbers=false]{x;y;}"#, #"x\mathrm{\degree }y{}^{\mathrm{\prime }}"#),
            (#"\ang[angle-mode=arc]{0}"#, #"0\mathrm{\degree }"#),
            (#"\ang[angle-mode=arc]{0.0001}"#, #"0\mathrm{\degree }0{}^{\mathrm{\prime }}0.36{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[fill-angle-degrees]{-0;1;}"#, #"-0\mathrm{\degree }1{}^{\mathrm{\prime }}"#),
            (#"\ang[fill-angle-degrees]{;-1;2}"#, #"-0\mathrm{\degree }1{}^{\mathrm{\prime }}2{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc,fill-angle-degrees]{-0.5}"#,
             #"-0\mathrm{\degree }30{}^{\mathrm{\prime }}0{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[retain-explicit-plus]{+1;2;}"#, #"+1\mathrm{\degree }2{}^{\mathrm{\prime }}"#),
            (#"\ang[retain-explicit-plus]{;+1;2}"#, #"+1{}^{\mathrm{\prime }}2{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[drop-uncertainty]{1;2;3(4)}"#, #"1\mathrm{\degree }2{}^{\mathrm{\prime }}3{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc]{-1;2;3}"#, #"-1\mathrm{\degree }2{}^{\mathrm{\prime }}3{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc]{-3}"#, #"-3\mathrm{\degree }"#),
            (#"\ang[angle-mode=arc]{1e2}"#, #"100\mathrm{\degree }"#),
            (#"\ang[angle-mode=arc]{;;}"#, ""),
            (#"\ang[angle-separator={: }]{1;2;}"#, #"1\mathrm{\degree }:\  2{}^{\mathrm{\prime }}"#),
            (#"\ang[angle-separator={ text  }]{1;2;}"#, #"1\mathrm{\degree }\  \mathrm{text}\  2{}^{\mathrm{\prime }}"#),
            (#"\ang[angle-separator= \cdot ]{1;2;}"#, #"1\mathrm{\degree }\cdot 2{}^{\mathrm{\prime }}"#),
            (#"\ang[fill-angle-minutes]{;}"#, #"0{}^{\mathrm{\prime }}"#),
            (#"\ang[fill-angle-seconds,fill-angle-degrees]{;;}"#, #"0\mathrm{\degree }0{}^{\mathrm{\prime \prime }}"#),
        ])
    }

    /// The package loses the exponent or the uncertainty, or gives a wrong angle here, so the results are ours.
    func testQuantitiesThatThePackageGetsWrong() {
        check([
            (#"\qty[prefix-mode=combine-exponent]{e3}{\gram}"#, #"1\, \mathrm{kg}"#),
            (#"\ang[separate-uncertainty]{12.3(4)}"#, #"12.3\pm 0.4\mathrm{\degree }"#),
            (#"\ang[angle-mode=decimal]{1;2;3}"#, #"1.034\, 166\, 666\, 666\, 667\mathrm{\degree }"#),
            (#"\ang[angle-mode=decimal]{-1;30;}"#, #"-1.5\mathrm{\degree }"#),
            (#"\ang[angle-mode=decimal]{-0;30;}"#, #"-0.5\mathrm{\degree }"#),
            (#"\qty[prefix-mode=combine-exponent]{1e3}{m}"#, #"1\times 10^{3}\, \mathrm{m}"#),
            (#"\qty[prefix-mode=combine-exponent]{1e3}{}"#, #"1\times 10^{3}"#),
            (#"\ang[angle-mode=arc]{1,5}"#, #"1\mathrm{\degree }30{}^{\mathrm{\prime }}0{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc]{}"#, ""),
        ])
    }

    /// The examples of the manual of version 3.6. Version 3.4 does not know the command.
    func testDurations() {
        check([
            (#"\duration{10}"#, #"10\, \mathrm{h}"#),
            (#"\duration{12.3}"#, #"12.3\, \mathrm{h}"#),
            (#"\duration{4,5}"#, #"4.5\, \mathrm{h}"#),
            (#"\duration{1;2;3}"#, #"1\, \mathrm{h}\  2\, \mathrm{min}\  3\, \mathrm{s}"#),
            (#"\duration{;;1}"#, #"1\, \mathrm{s}"#),
            (#"\duration{+10;;}"#, #"10\, \mathrm{h}"#),
            (#"\duration{-0;1;}"#, #"-1\, \mathrm{min}"#),
            (#"\duration{6;7;6.5}"#, #"6\, \mathrm{h}\  7\, \mathrm{min}\  6.5\, \mathrm{s}"#),
            (#"\duration[duration-separator={, }]{6;7;6.5}"#, #"6\, \mathrm{h},\  7\, \mathrm{min},\  6.5\, \mathrm{s}"#),
            (#"\duration[duration-separator=]{6;7;6.5}"#, #"6\, \mathrm{h}7\, \mathrm{min}6.5\, \mathrm{s}"#),
            (#"\duration{8.56}"#, #"8.56\, \mathrm{h}"#),
            (#"\duration{8;33;36}"#, #"8\, \mathrm{h}\  33\, \mathrm{min}\  36\, \mathrm{s}"#),
            (#"\duration[duration-mode=component]{8.56}"#, #"8\, \mathrm{h}\  33\, \mathrm{min}\  36\, \mathrm{s}"#),
            (#"\duration[duration-mode=component]{8;33;36}"#, #"8\, \mathrm{h}\  33\, \mathrm{min}\  36\, \mathrm{s}"#),
            (#"\duration[duration-mode=decimal]{8.56}"#, #"8.56\, \mathrm{h}"#),
            (#"\duration[duration-mode=decimal]{8;33;36}"#, #"8.56\, \mathrm{h}"#),
            (#"\duration[fill-duration-hours]{;2;}"#, #"0\, \mathrm{h}\  2\, \mathrm{min}"#),
            (#"\duration[fill-duration-minutes]{1;;}"#, #"1\, \mathrm{h}\  0\, \mathrm{min}"#),
            (#"\duration[fill-duration-minutes]{1;;3}"#, #"1\, \mathrm{h}\  0\, \mathrm{min}\  3\, \mathrm{s}"#),
            (#"\duration[fill-duration-seconds]{1;;}"#, #"1\, \mathrm{h}\  0\, \mathrm{s}"#),
            (#"\duration[duration-unit-hour=d,duration-unit-minute=m,duration-unit-second=s]{1;3;4.5}"#,
             #"1\, \mathrm{d}\  3\, \mathrm{m}\  4.5\, \mathrm{s}"#),
            (#"\duration{}"#, ""),
            (#"\duration[duration-separator=--]{1;2;}"#, #"1\, \mathrm{h}\textendash 2\, \mathrm{min}"#),
            (#"\duration[duration-separator={ and }]{1;2;}"#, #"1\, \mathrm{h}\  \mathrm{and}\  2\, \mathrm{min}"#),
            (#"\duration[duration-separator={~\cdot~}]{1;2;}"#, #"1\, \mathrm{h}\  \cdot \  2\, \mathrm{min}"#),
        ])
    }

    func testInvalidQuantities() {
        let errors = [
            (#"\qty{abc}{\metre}"#, "Invalid number 'abc'"),
            (#"\qty{1}{\foo}"#, #"Invalid command \foo"#),
            (#"\qty{1}"#, #"Missing { after \qty"#),
            (#"\qty"#, #"Missing { after \qty"#),
            (#"\qty{1}{\metre"#, "Missing closing brace"),
            (#"\qty{1}{\per}"#, #"There is no unit after \per"#),
            (#"\qty[foo]{1}{\metre}"#, "Unknown option foo of siunitx"),
            (#"\qty[quantity-product=\qty{1}{\metre}]{1}{\metre}"#, #"\qty cannot be part of an option or a unit of siunitx"#),
            (#"\qty[prefix-mode=combine-exponent]{1e5}{\metre}"#, "There is no prefix of siunitx for the power of ten 5"),
            (#"\qty[prefix-mode=combine-exponent]{1e2}{\kibi\byte}"#,
             "The prefix Ki of siunitx cannot be combined with a power of ten"),
            (#"\qty[prefix-mode=extract-exponent]{1}{\kilo\metre\tothe{0.5}}"#,
             "The exponent 1.5 of siunitx is not an integer"),
            (#"\qty[prefix-mode=extract-exponent]{1}{\kilo\metre\tothe{n}}"#,
             "The power 'n' of a unit of siunitx is not a number"),
        ]
        for (formula, message) in errors { XCTAssertEqual(self.error(formula), message, formula) }
    }

    /// Only the first part can have a sign, and only the last one an exponent or an uncertainty.
    func testInvalidAngles() {
        let errors = [
            (#"\ang{abc}"#, "Invalid number 'abc'"),
            (#"\ang{1;a;}"#, "Invalid number 'a'"),
            (#"\ang{1;2;3;4}"#, "'1;2;3;4' has more than three parts"),
            (#"\ang{0;0;-1}"#, "Invalid number '-1'"),
            (#"\ang{1;<2;}"#, "Invalid number '<2'"),
            (#"\ang{1e3;2;}"#, "Invalid number '1e3'"),
            (#"\ang{1(2);2;}"#, "Invalid number '1(2)'"),
            (#"\ang[angle-mode=arc]{1(2)}"#, "Invalid number '1(2)'"),
            (#"\ang[angle-mode=arc]{1e99}"#, "Invalid number '1e99'"),
            (#"\ang[angle-symbol-degree=\foo]{1}"#, #"Invalid command \foo"#),
            (#"\ang[angle-symbol-degree=\ang{1}]{1}"#, #"\ang cannot be part of an option or a unit of siunitx"#),
            (#"\ang"#, #"Missing { after \ang"#),
            (#"\duration{1;2;3;4}"#, "'1;2;3;4' has more than three parts"),
            (#"\duration{1h}"#, "Invalid number '1h'"),
        ]
        for (formula, message) in errors { XCTAssertEqual(self.error(formula), message, formula) }
    }

    /// The arguments are parsed on another stack if there is not enough space left.
    func testDeepNesting() {
        for (start, open, close, end) in [("", #"\num[parse-numbers=false]{"#, "}", ""), ("", #"\qty[parse-numbers=false]{"#, #"}{\metre}"#, ""),
                                          (#"\unit{"#, #"\text{\ensuremath{"#, "}}", "}"), (#"\unit{"#, "{", "}", "}"),
                                          (#"\unit{"#, #"m^{"#, "}", "}"), (#"\num[exponent-product="#, "{", "}", "]{1e2}")] {
            let depth = 300
            let formula = start + String(repeating: open, count: depth) + "2" + String(repeating: close, count: depth) + end
            XCTAssertNil(self.error(formula), open)
        }
    }

    // MARK: - Lists, products, ranges and complex numbers

    func testLists() {
        check([
            (#"\numlist{1;2;3}"#, #"1,\  2\  \mathrm{and}\  3"#),
            (#"\numlist{1;2}"#, #"1\  \mathrm{and}\  2"#),
            (#"\numlist{1}"#, "1"),
            (#"\numlist{}"#, ""),
            (#"\numlist{1;;2; ;3}"#, #"1,\  2\  \mathrm{and}\  3"#),
            (#"\numlist{10;30;50;70}"#, #"10,\  30,\  50\  \mathrm{and}\  70"#),
            (#"\numlist[list-separator=\,]{10;30;50}"#, #"10\, 30\  \mathrm{and}\  50"#),
            (#"\numlist[list-exponents=combine]{5e3;7e3;9e3;1e4}"#, #"5,\  7,\  9\  \mathrm{and}\  10\times 10^{3}"#),
            (#"\numlist[list-exponents=combine-bracket]{5e3;7e3;9e3;1e4}"#, #"(5,\  7,\  9\  \mathrm{and}\  10)\times 10^{3}"#),
            (#"\numlist[list-exponents=combine-bracket]{5;7}"#, #"5\  \mathrm{and}\  7"#),
            (#"\numlist[list-exponents=combine-bracket]{5e3}"#, #"5\times 10^{3}"#),
            (#"\numlist[list-exponents=combine]{0;1e3}"#, #"0\  \mathrm{and}\  1000"#),
            (#"\numlist[parse-numbers=false]{x;y;z}"#, #"x,\  y\  \mathrm{and}\  z"#),
            (#"\numlist[exponent-mode=scientific,list-exponents=combine]{100;2000;30}"#,
             #"1.00,\  20.00\  \mathrm{and}\  0.30\times 10^{2}"#),
            (#"\numlist[round-mode=places]{1.234;2.345}"#, #"1.23\  \mathrm{and}\  2.35"#),
            (#"\numlist{-1;2}^2"#, #"-1\  \mathrm{and}\  2^{2}"#),
            (#"\numlist{<1e3;>2e3}"#, #"{<}1\times 10^{3}\  \mathrm{and}\  {>}2\times 10^{3}"#),
            (#"\numlist[list-exponents=combine]{1e3;0}"#, #"1\  \mathrm{and}\  0\times 10^{3}"#),
            (#"\numlist[list-exponents=combine]{1.2;3.4e2}"#, #"1.2\  \mathrm{and}\  340"#),
            (#"\numlist[print-zero-exponent]{1;2}"#, #"1\times 10^{0}\  \mathrm{and}\  2\times 10^{0}"#),
            (#"\numlist[list-exponents=combine,tight-spacing]{1e3;2e3}"#, #"1\  \mathrm{and}\  2{\times }10^{3}"#),
            (#"\numlist[drop-exponent]{1e3;2e3}"#, #"1\  \mathrm{and}\  2"#),
            (#"\numlist[list-exponents=combine,exponent-mode=fixed,fixed-exponent=1]{1e3;2e3}"#,
             #"100\  \mathrm{and}\  200\times 10^{1}"#),
            (#"\numlist[list-exponents=combine-bracket,list-open-bracket=\lbrace,list-close-bracket=\rbrace]{5e3;7e3}"#,
             #"\{ 5\  \mathrm{and}\  7\} \times 10^{3}"#),
        ])
    }

    func testListsOfQuantities() {
        check([
            (#"\qtylist{1;2;3}{\metre}"#, #"1\, \mathrm{m},\  2\, \mathrm{m}\  \mathrm{and}\  3\, \mathrm{m}"#),
            (#"\qtylist{1}{\metre}"#, #"1\, \mathrm{m}"#),
            (#"\qtylist{}{\metre}"#, ""),
            (#"\qtylist[list-units=single]{}{\metre}"#, ""),
            (#"\qtylist{1;2}{}"#, #"1\  \mathrm{and}\  2"#),
            (#"\qtylist[list-units=single]{1;2}{}"#, #"1\  \mathrm{and}\  2"#),
            (#"\qtylist[list-units=bracket]{2;4;6}{\tesla}"#, #"(2,\  4\  \mathrm{and}\  6)\, \mathrm{T}"#),
            (#"\qtylist[list-units=bracket]{2}{\tesla}"#, #"(2)\, \mathrm{T}"#),
            (#"\qtylist[list-units=single]{2;4;6}{\tesla}"#, #"2,\  4\  \mathrm{and}\  6\, \mathrm{T}"#),
            (#"\qtylist[list-units=repeat]{2;4;6}{\tesla}"#, #"2\, \mathrm{T},\  4\, \mathrm{T}\  \mathrm{and}\  6\, \mathrm{T}"#),
            (#"\qtylist[list-units=bracket,list-exponents=combine]{2e3;4e3}{\tesla}"#,
             #"(2\  \mathrm{and}\  4)\times 10^{3}\, \mathrm{T}"#),
            (#"\qtylist[list-units=bracket,list-exponents=combine-bracket]{2e3;4e3}{\tesla}"#,
             #"(2\  \mathrm{and}\  4)\times 10^{3}\, \mathrm{T}"#),
            (#"\qtylist[list-units=single,list-exponents=combine]{2e3;4e3}{\tesla}"#,
             #"2\  \mathrm{and}\  4\times 10^{3}\, \mathrm{T}"#),
            (#"\qtylist[list-units=single,list-exponents=combine-bracket]{2e3;4e3}{\tesla}"#,
             #"(2\  \mathrm{and}\  4)\times 10^{3}\, \mathrm{T}"#),
            (#"\qtylist[list-units=repeat,list-exponents=combine]{2e3;4e3}{\tesla}"#,
             #"2\times 10^{3}\, \mathrm{T}\  \mathrm{and}\  4\times 10^{3}\, \mathrm{T}"#),
            (#"\qtylist[list-units=bracket]{2e3;4e3}{\tesla}"#, #"(2\times 10^{3}\  \mathrm{and}\  4\times 10^{3})\, \mathrm{T}"#),
            (#"\qtylist[separate-uncertainty]{1.2(1);3.4(5)}{\metre}"#,
             #"(1.2\pm 0.1)\, \mathrm{m}\  \mathrm{and}\  (3.4\pm 0.5)\, \mathrm{m}"#),
            (#"\qtylist[separate-uncertainty,separate-uncertainty-units=repeat]{1.2(1);3.4(5)}{\metre}"#,
             #"(1.2\pm 0.1)\, \mathrm{m}\  \mathrm{and}\  (3.4\pm 0.5)\, \mathrm{m}"#),
            (#"\qtylist[separate-uncertainty,list-units=single]{1.2(1);3.4(5)}{\metre}"#,
             #"1.2\pm 0.1\  \mathrm{and}\  3.4\pm 0.5\, \mathrm{m}"#),
            (#"\qtylist[separate-uncertainty]{1.2(1)e3;3.4(5)}{\metre}"#,
             #"(1.2\pm 0.1)\times 10^{3}\, \mathrm{m}\  \mathrm{and}\  (3.4\pm 0.5)\, \mathrm{m}"#),
            (#"\qtylist{1;2}{\degree}"#, #"1\mathrm{\degree }\  \mathrm{and}\  2\mathrm{\degree }"#),
            (#"\qtylist[list-units=single,per-mode=symbol]{1;2}{\per\second}"#, #"1\  \mathrm{and}\  2/\mathrm{s}"#),
            (#"\qtylist[parse-numbers=false]{x;y}{\metre}"#, #"x\, \mathrm{m}\  \mathrm{and}\  y\, \mathrm{m}"#),
            (#"\qtylist[parse-numbers=false,list-units=single]{x;y}{\metre}"#, #"x\  \mathrm{and}\  y\, \mathrm{m}"#),
            (#"\qtylist[parse-numbers=false,list-units=bracket]{x;y}{\metre}"#, #"(x\  \mathrm{and}\  y)\, \mathrm{m}"#),
            (#"\qtylist[list-units=single,quantity-product=\cdot]{1;2}{\metre}"#, #"1\  \mathrm{and}\  2\cdot \mathrm{m}"#),
        ])
    }

    /// A common prefix comes from the first number, and the others change to the same power of ten.
    func testListsWithPrefixes() {
        check([
            (#"\qtylist[prefix-mode=combine-exponent]{1e3;2e3;3e3}{\metre}"#,
             #"1\, \mathrm{km},\  2\, \mathrm{km}\  \mathrm{and}\  3\, \mathrm{km}"#),
            (#"\qtylist[prefix-mode=combine-exponent]{1e3;2e4}{\metre}"#, #"1\, \mathrm{km}\  \mathrm{and}\  20\, \mathrm{km}"#),
            (#"\qtylist[prefix-mode=combine-exponent,list-units=single]{1e3;2e4}{\metre}"#,
             #"1\  \mathrm{and}\  20\, \mathrm{km}"#),
            (#"\qtylist[prefix-mode=combine-exponent,list-units=bracket]{1e3;2e4}{\metre}"#,
             #"(1\  \mathrm{and}\  20)\, \mathrm{km}"#),
            (#"\qtylist[prefix-mode=combine-exponent,list-independent-prefix]{1e3;2e-3}{\metre}"#,
             #"1\, \mathrm{km}\  \mathrm{and}\  2\, \mathrm{mm}"#),
            (#"\qtylist[prefix-mode=combine-exponent,list-independent-prefix,list-units=single]{1e3;2e-3;3}{\metre}"#,
             #"1\, \mathrm{km},\  2\, \mathrm{mm}\  \mathrm{and}\  3\, \mathrm{m}"#),
            (#"\qtylist[prefix-mode=extract-exponent,list-units=single]{1}{\kilo\metre}"#, #"1\times 10^{3}\, \mathrm{m}"#),
            (#"\qtylist[prefix-mode=extract-exponent,list-units=single]{1;2}{\metre}"#, #"1\  \mathrm{and}\  2\, \mathrm{m}"#),
        ])
    }

    func testProducts() {
        check([
            (#"\numproduct{1 x 2}"#, #"1{}\times {}2"#),
            (#"\numproduct{1x2x3}"#, #"1{}\times {}2{}\times {}3"#),
            (#"\numproduct{4}"#, "4"),
            (#"\numproduct{-1 x -2}"#, #"-1{}\times {}-2"#),
            (#"\numproduct[product-mode=phrase]{1 x 2 x 3}"#, #"1\  \mathrm{by}\  2\  \mathrm{by}\  3"#),
            (#"\numproduct[product-symbol=\cdot]{1 x 2}"#, #"1{}\cdot {}2"#),
            (#"\numproduct[product-symbol=*]{1 x 2}"#, "1{}*{}2"),
            (#"\numproduct[product-phrase=\text{ BY },product-mode=phrase]{5 x 100 x 2}"#,
             #"5\mathrm{\  BY\  }100\mathrm{\  BY\  }2"#),
            (#"\numproduct[product-exponents=combine]{5e3 x 7e3}"#, #"5{}\times {}7\times 10^{3}"#),
            (#"\numproduct[product-exponents=combine-bracket]{5e3 x 7e3}"#, #"(5{}\times {}7)\times 10^{3}"#),
            (#"\numproduct{1.2(3) x 4}"#, #"1.2(3){}\times {}4"#),
            (#"\qtyproduct{2 x 3 x 4}{\metre}"#, #"2\, \mathrm{m}{}\times {}3\, \mathrm{m}{}\times {}4\, \mathrm{m}"#),
            (#"\qtyproduct[product-units=single]{2 x 3 x 4}{\metre}"#, #"2{}\times {}3{}\times {}4\, \mathrm{m}"#),
            (#"\qtyproduct[product-units=power]{2 x 3 x 4}{\metre}"#, #"2{}\times {}3{}\times {}4\, \mathrm{m}^{3}"#),
            (#"\qtyproduct[product-units=bracket]{2 x 3 x 4}{\metre}"#, #"(2{}\times {}3{}\times {}4)\, \mathrm{m}"#),
            (#"\qtyproduct[product-units=brackets]{2 x 3 x 4}{\metre}"#, #"(2{}\times {}3{}\times {}4)\, \mathrm{m}"#),
            (#"\qtyproduct[product-units=bracket-power]{2 x 3 x 4}{\metre}"#, #"(2{}\times {}3{}\times {}4)\, \mathrm{m}^{3}"#),
            (#"\qtyproduct[product-units=power]{2 x 3}{\metre\per\second\squared}"#,
             #"2{}\times {}3\, \mathrm{m}^{2}\, \mathrm{s}^{-4}"#),
            (#"\qtyproduct[product-units=power]{2}{\metre}"#, #"2\, \mathrm{m}"#),
            (#"\qtyproduct[product-units=power,prefix-mode=combine-exponent]{2e3 x 3e3}{\metre}"#,
             #"2{}\times {}3\, \mathrm{km}^{2}"#),
            (#"\qtyproduct[product-units=power,product-exponents=combine]{2e3 x 3e3}{\metre}"#,
             #"2{}\times {}3\times 10^{3}\, \mathrm{m}^{2}"#),
            (#"\qtyproduct[product-units=power]{2 x 3}{m}"#, #"2{}\times {}3\, \mathrm{m}"#),
            (#"\qtyproduct[product-units=bracket-power,parse-numbers=false]{x x y}{\metre}"#, #"(y)\, \mathrm{m}"#),
            (#"\qtyproduct[product-mode=phrase]{2 x 3}{\metre}"#, #"2\, \mathrm{m}\  \mathrm{by}\  3\, \mathrm{m}"#),
            (#"\qtyproduct[product-units=bracket-power,product-exponents=combine]{2e3 x 3e3}{\metre}"#,
             #"(2{}\times {}3)\times 10^{3}\, \mathrm{m}^{2}"#),
            (#"\qtyproduct[product-units=power,prefix-mode=extract-exponent]{2 x 3}{\kilo\gram}"#,
             #"2{}\times {}3\, \mathrm{kg}^{2}"#),
            (#"\numproduct[parse-numbers=false]{a x b}"#, #"a{}\times {}b"#),
            (#"\qtyproduct{2 x 3}{\degree}"#, #"2\mathrm{\degree }{}\times {}3\mathrm{\degree }"#),
        ])
    }

    func testRanges() {
        check([
            (#"\numrange{5}{100}"#, #"5\  \mathrm{to}\  100"#),
            (#"\numrange{5}{}"#, "5"),
            (#"\numrange{}{}"#, ""),
            (#"\numrange[range-exponents=combine]{5e3}{7e3}"#, #"5\  \mathrm{to}\  7\times 10^{3}"#),
            (#"\numrange[range-exponents=combine-bracket]{5e3}{7e3}"#, #"(5\  \mathrm{to}\  7)\times 10^{3}"#),
            (#"\qtyrange{10}{12}{\hertz}"#, #"10\, \mathrm{Hz}\  \mathrm{to}\  12\, \mathrm{Hz}"#),
            (#"\qtyrange[range-units=single]{2}{4}{\degreeCelsius}"#, #"2\  \mathrm{to}\  4\, \mathrm{\degree C}"#),
            (#"\qtyrange[range-units=bracket]{2}{4}{\degreeCelsius}"#, #"(2\  \mathrm{to}\  4)\, \mathrm{\degree C}"#),
            (#"\qtyrange[range-units=repeat]{2}{4}{\degreeCelsius}"#,
             #"2\, \mathrm{\degree C}\  \mathrm{to}\  4\, \mathrm{\degree C}"#),
            (#"\qtyrange[prefix-mode=combine-exponent]{1e3}{2e3}{\metre}"#, #"1\, \mathrm{km}\  \mathrm{to}\  2\, \mathrm{km}"#),
            (#"\qtyrange[prefix-mode=combine-exponent,range-independent-prefix]{1}{2e3}{\metre}"#,
             #"1\, \mathrm{m}\  \mathrm{to}\  2\, \mathrm{km}"#),
        ])
    }

    /// The options of a command are stronger than those of the unit here, other than for one quantity.
    func testOptionsOfTheUnitOfSeveralNumbers() {
        check([
            (#"\qtylist[quantity-product=\quad]{1;2}{\degree}"#,
             #"1\quad \mathrm{\degree }\  \mathrm{and}\  2\quad \mathrm{\degree }"#),
            (#"\qtylist[quantity-product=\quad,list-units=single]{1;2}{\degree}"#, #"1\  \mathrm{and}\  2\quad \mathrm{\degree }"#),
            (#"\qtylist[inter-unit-product=\cdot]{1;2}{\kWh}"#, #"1\, \mathrm{kWh}\  \mathrm{and}\  2\, \mathrm{kWh}"#),
            (#"\qtyrange[prefix-mode=combine-exponent]{65e-0}{+152e-8}{\degree}"#,
             #"65\mathrm{\degree }\  \mathrm{to}\  0.000\, 001\, 52\mathrm{\degree }"#),
            (#"\qtyrange[prefix-mode=combine-exponent,range-independent-prefix]{65e3}{+152e3}{\degree}"#,
             #"65\times 10^{3}\mathrm{\degree }\  \mathrm{to}\  152\times 10^{3}\mathrm{\degree }"#),
            (#"\complexqty[quantity-product=\quad]{1+i}{\degree}"#, #"(1+\mathrm{i})\quad \mathrm{\degree }"#),
            (#"\complexqty[prefix-mode=combine-exponent]{1+ie3}{\degree}"#, #"(1+\mathrm{i})\mathrm{k\degree }"#),
            (#"\complexqty[quantity-product=\quad]{1:30}{\degree}"#, #"1\angle 30\mathrm{\degree }\quad \mathrm{\degree }"#),
        ])
    }

    /// Without commands the words are text, as in a paragraph. In a formula the package takes them as variables and leaves
    /// out the spaces.
    func testWordsBetweenNumbers() {
        check([
            (#"\numlist[list-final-separator={, }]{10;30;50}"#, #"10,\  30,\  50"#),
            (#"\numrange[range-phrase=--]{5}{100}"#, #"5\textendash 100"#),
            (#"\numrange[range-phrase=\text{--}]{5}{100}"#, #"5\mathrm{\textendash }100"#),
            (#"\numrange[range-open-phrase={from }]{5}{100}"#, #"\mathrm{from}\  5\  \mathrm{to}\  100"#),
            (#"\numrange[range-open-phrase={from }]{5}{}"#, "5"),
            (#"\numrange[range-exponents=combine-bracket,range-open-phrase={from }]{5e3}{7e3}"#,
             #"\mathrm{from}\  (5\  \mathrm{to}\  7)\times 10^{3}"#),
            (#"\qtyrange[range-units=bracket,range-open-phrase={from }]{2}{4}{\degreeCelsius}"#,
             #"(\mathrm{from}\  2\  \mathrm{to}\  4)\, \mathrm{\degree C}"#),
            (#"\qtyrange[range-units=bracket,range-exponents=combine,range-open-phrase={from }]{2e3}{4e3}{\degreeCelsius}"#,
             #"\mathrm{from}\  (2\  \mathrm{to}\  4)\times 10^{3}\, \mathrm{\degree C}"#),
            (#"\numrange[range-phrase=\text{ -- }]{5}{100}"#, #"5\mathrm{\  \textendash \  }100"#),
            (#"\numrange[range-phrase={\text{a--b-c}}]{5}{100}"#, #"5\mathrm{a\textendash b\text{-}c}100"#),
            (#"\qtyrange[range-phrase=\text{ und },range-open-phrase=\text{zwischen }]{2}{4}{\metre}"#,
             #"\mathrm{zwischen\  }2\, \mathrm{m\  und\  }4\, \mathrm{m}"#),
            (#"\numlist[list-pair-separator=\text{ or }]{10;30}"#, #"10\mathrm{\  or\  }30"#),
        ])
    }

    /// The package loses the exponent of a single number, changes the values of the others, or adds brackets only to the
    /// first one, so the results are ours.
    func testListsThatThePackageGetsWrong() {
        check([
            (#"\numlist[list-exponents=combine,print-unity-mantissa=false]{1e3;2e3}"#, #"1\  \mathrm{and}\  2\times 10^{3}"#),
            (#"\numlist[list-exponents=combine,separate-uncertainty]{1.2(1)e3;2.3(4)e3}"#,
             #"(1.2\pm 0.1)\  \mathrm{and}\  (2.3\pm 0.4)\times 10^{3}"#),
            (#"\qtylist[prefix-mode=combine-exponent]{1e3}{\metre}"#, #"1\, \mathrm{km}"#),
            (#"\qtylist[prefix-mode=extract-exponent]{1;2}{\kilo\metre}"#,
             #"1\times 10^{3}\, \mathrm{m}\  \mathrm{and}\  2\times 10^{3}\, \mathrm{m}"#),
            (#"\qtylist[prefix-mode=extract-exponent,list-units=single]{1;2}{\kilo\metre}"#,
             #"1\  \mathrm{and}\  2\times 10^{3}\, \mathrm{m}"#),
            (#"\qtylist[prefix-mode=extract-exponent,list-units=bracket]{1;2}{\kilo\metre}"#,
             #"(1\  \mathrm{and}\  2)\times 10^{3}\, \mathrm{m}"#),
            (#"\qtyproduct[product-units=power,prefix-mode=extract-exponent]{2 x 3}{\kilo\metre}"#,
             #"2{}\times {}3\times 10^{6}\, \mathrm{m}^{2}"#),
            (#"\qtyproduct[product-units=power,prefix-mode=extract-exponent]{2e3 x 3e2}{\kilo\metre}"#,
             #"2{}\times {}0.3\times 10^{12}\, \mathrm{m}^{2}"#),
            (#"\qtyproduct[product-units=power,prefix-mode=extract-exponent,exponent-mode=scientific]{20 x 30}{\kilo\metre}"#,
             #"2.0{}\times {}3.0\times 10^{8}\, \mathrm{m}^{2}"#),
            (#"\numlist[list-exponents=combine]{e3;e4}"#, #"1\  \mathrm{and}\  10\times 10^{3}"#),
            (#"\numlist[list-exponents=combine,print-zero-exponent]{1;2}"#, #"1\  \mathrm{and}\  2\times 10^{0}"#),
            (#"\qtylist[prefix-mode=combine-exponent]{1e3;2e4}{m}"#,
             #"1\times 10^{3}\, \mathrm{m}\  \mathrm{and}\  20\times 10^{3}\, \mathrm{m}"#),
            (#"\complexqty[inter-unit-product=\cdot]{1}{\kWh}"#, #"1\, \mathrm{kWh}"#),
        ])
    }

    func testComplexNumbers() {
        check([
            (#"\complexnum{1+2i}"#, #"1+2\mathrm{i}"#),
            (#"\complexnum{1+i2}"#, #"1+2\mathrm{i}"#),
            (#"\complexnum{1 - 2 j}"#, #"1-2\mathrm{i}"#),
            (#"\complexnum{i}"#, #"\mathrm{i}"#),
            (#"\complexnum{-i}"#, #"-\mathrm{i}"#),
            (#"\complexnum{+i}"#, #"\mathrm{i}"#),
            (#"\complexnum{2i}"#, #"2\mathrm{i}"#),
            (#"\complexnum{1}"#, "1"),
            (#"\complexnum{}"#, ""),
            (#"\complexnum{1+i}"#, #"1+\mathrm{i}"#),
            (#"\complexnum{1-i}"#, #"1-\mathrm{i}"#),
            (#"\complexnum{-1.5-2.5i}"#, #"-1.5-2.5\mathrm{i}"#),
            (#"\complexnum{1+2ie3}"#, #"(1+2\mathrm{i})\times 10^{3}"#),
            (#"\complexnum{2ie3}"#, #"(2\mathrm{i})\times 10^{3}"#),
            (#"\complexnum{ie3}"#, #"(\mathrm{i})\times 10^{3}"#),
            (#"\complexnum{1e3}"#, #"1\times 10^{3}"#),
            (#"\complexnum{<1+2i}"#, #"{<}1+2\mathrm{i}"#),
            (#"\complexnum{\pm1\pm2i}"#, #"\pm 1\pm 2\mathrm{i}"#),
            (#"\complexnum{1\pm i}"#, #"1\pm \mathrm{i}"#),
            (#"\complexnum{12345.6789+98765i}"#, #"12\, 345.6789+98\, 765\mathrm{i}"#),
            (#"\complexnum{1.2(3)+4.5(6)i}"#, #"1.2(3)+4.5(6)\mathrm{i}"#),
            (#"\complexnum{1.2(3)+4.5(6)ie2}"#, #"(1.2(3)+4.5(6)\mathrm{i})\times 10^{2}"#),
            (#"\complexnum{0+0i}"#, #"0+0\mathrm{i}"#),
            (#"\complexnum{1-0i}"#, #"1+0\mathrm{i}"#),
            (#"2\complexnum{1+2i}^2"#, #"21+2\mathrm{i}^{2}"#),
        ])
    }

    func testComplexOptions() {
        check([
            (#"\complexnum[complex-root-position=before-number]{1+2i}"#, #"1+\mathrm{i}2"#),
            (#"\complexnum[complex-root-position=before-number]{67-0.9i}"#, #"67-\mathrm{i}0.9"#),
            (#"\complexnum[complex-root-position=before-number]{i}"#, #"\mathrm{i}"#),
            (#"\complexnum[complex-root-position=before-number]{2ie2}"#, #"(\mathrm{i}2)\times 10^{2}"#),
            (#"\complexnum[output-complex-root=\text{j}]{1+2i}"#, #"1+2\mathrm{j}"#),
            (#"\complexnum[output-complex-root=j]{1+2i}"#, "1+2j"),
            (#"\complexnum[print-complex-unity]{1+i}"#, #"1+1\mathrm{i}"#),
            (#"\complexnum[print-complex-unity]{-i}"#, #"-1\mathrm{i}"#),
            (#"\complexnum[separate-uncertainty]{1.2(3)+4.5(6)i}"#, #"1.2\pm 0.3+(4.5\pm 0.6)\mathrm{i}"#),
            (#"\complexnum[bracket-ambiguous-numbers=false]{1+2ie3}"#, #"1+2\mathrm{i}\times 10^{3}"#),
            (#"\complexnum[exponent-mode=scientific]{100+2000i}"#, #"(0.100+2.000\mathrm{i})\times 10^{3}"#),
            (#"\complexnum[exponent-mode=scientific]{2000+100i}"#, #"(2.000+0.100\mathrm{i})\times 10^{3}"#),
            (#"\complexnum[exponent-mode=scientific]{2000i}"#, #"(2.000\mathrm{i})\times 10^{3}"#),
            (#"\complexnum[exponent-mode=engineering,round-mode=places]{12345+1.23456i}"#, #"(12.35+0.00\mathrm{i})\times 10^{3}"#),
            (#"\complexnum[exponent-mode=fixed,fixed-exponent=2]{123+456i}"#, #"(1.23+4.56\mathrm{i})\times 10^{2}"#),
            (#"\complexnum[print-implicit-plus]{1+2i}"#, #"+1+2\mathrm{i}"#),
            (#"\complexnum[retain-explicit-plus]{+1+2i}"#, #"+1+2\mathrm{i}"#),
            (#"\complexnum[parse-numbers=false]{x+yi}"#, "x+yi"),
            (#"\complexnum[drop-exponent]{1+2ie3}"#, #"1+2\mathrm{i}"#),
            (#"\complexnum[retain-negative-zero]{1-0i}"#, #"1-0\mathrm{i}"#),
        ])
    }

    func testComplexQuantities() {
        check([
            (#"\complexqty{1+2i}{\ohm}"#, #"(1+2\mathrm{i})\, \mathrm{\Omega }"#),
            (#"\complexqty{2i}{\ohm}"#, #"2\mathrm{i}\, \mathrm{\Omega }"#),
            (#"\complexqty{}{\ohm}"#, ""),
            (#"\complexqty{1+2i}{}"#, #"1+2\mathrm{i}"#),
            (#"\complexqty{1+2ie3}{\ohm}"#, #"(1+2\mathrm{i})\times 10^{3}\, \mathrm{\Omega }"#),
            (#"\complexqty[prefix-mode=combine-exponent]{1+2ie3}{\ohm}"#, #"(1+2\mathrm{i})\, \mathrm{k\Omega }"#),
            (#"\complexqty[prefix-mode=combine-exponent]{2ie3}{\ohm}"#, #"2\mathrm{i}\, \mathrm{k\Omega }"#),
            (#"\complexqty[prefix-mode=combine-exponent,exponent-mode=engineering]{1234+2i}{\ohm}"#,
             #"(1.234+0.002\mathrm{i})\, \mathrm{k\Omega }"#),
            (#"\complexqty[prefix-mode=extract-exponent]{1+2i}{\kilo\ohm}"#, #"(1+2\mathrm{i})\times 10^{3}\, \mathrm{\Omega }"#),
            (#"\complexqty[prefix-mode=extract-exponent]{2i}{\kilo\ohm}"#, #"(2\mathrm{i})\times 10^{3}\, \mathrm{\Omega }"#),
            (#"\complexqty[bracket-ambiguous-numbers=false]{1+2i}{\ohm}"#, #"(1+2\mathrm{i})\, \mathrm{\Omega }"#),
            (#"\complexqty{1+2i}{\degree}"#, #"(1+2\mathrm{i})\mathrm{\degree }"#),
            (#"\complexqty[parse-numbers=false]{x+yi}{\ohm}"#, #"x+yi\, \mathrm{\Omega }"#),
            (#"\complexqty{10+3i}{\per\second}"#, #"(10+3\mathrm{i})\, \mathrm{s}^{-1}"#),
            (#"\complexqty[per-mode=symbol]{10+3i}{\per\second}"#, #"(10+3\mathrm{i})/\mathrm{s}"#),
            (#"\complexqty[separate-uncertainty]{1.2(3)+4.5(6)i}{\ohm}"#, #"(1.2\pm 0.3+(4.5\pm 0.6)\mathrm{i})\, \mathrm{\Omega }"#),
        ])
    }

    /// A magnitude and a phase, which is in degrees if the options do not say something else.
    func testPolarNumbers() {
        check([
            (#"\complexnum{1:30}"#, #"1\angle 30\mathrm{\degree }"#),
            (#"\complexnum{1.5:-30.25}"#, #"1.5\angle {-}30.25\mathrm{\degree }"#),
            (#"\complexnum{1e3:30}"#, #"1\times 10^{3}\angle 30\mathrm{\degree }"#),
            (#"\complexnum{1.2(3):30}"#, #"1.2(3)\angle 30\mathrm{\degree }"#),
            (#"\complexnum[separate-uncertainty]{1.2(3)e2:30}"#, #"(1.2\pm 0.3)\times 10^{2}\angle 30\mathrm{\degree }"#),
            (#"\complexnum{-1:30}"#, #"-1\angle 30\mathrm{\degree }"#),
            (#"\complexnum{<1:30}"#, #"{<}1\angle 30\mathrm{\degree }"#),
            (#"\complexnum[complex-angle-unit=radians]{1:0.5}"#, #"1\angle 0.5"#),
            (#"\complexnum[complex-symbol-degree=\text{d}]{1:30}"#, #"1\angle 30\, \mathrm{d}"#),
            (#"\complexnum[parse-numbers=false]{r:x}"#, #"r\angle x\mathrm{\degree }"#),
            (#"\complexnum[round-mode=places]{1.234:5.678}"#, #"1.23\angle 5.68\mathrm{\degree }"#),
            (#"\complexnum[exponent-mode=scientific]{123:456}"#, #"1.23\times 10^{2}\angle 4.56\times 10^{2}\mathrm{\degree }"#),
            (#"\complexnum[print-implicit-plus]{1:30}"#, #"+1\angle {+}30\mathrm{\degree }"#),
            (#"\complexqty{1:30}{\ohm}"#, #"1\angle 30\mathrm{\degree }\, \mathrm{\Omega }"#),
            (#"\complexqty[complex-angle-unit=radians]{1:0.5}{\ohm}"#, #"1\angle 0.5\, \mathrm{\Omega }"#),
            (#"\complexqty[prefix-mode=combine-exponent]{1e3:30}{\ohm}"#, #"1\angle 30\mathrm{\degree }\, \mathrm{k\Omega }"#),
            (#"\complexqty[prefix-mode=extract-exponent]{1:30}{\kilo\ohm}"#,
             #"1\times 10^{3}\angle 30\mathrm{\degree }\, \mathrm{\Omega }"#),
            (#"\complexqty[parse-numbers=false]{r:x}{\ohm}"#, #"r\angle x\mathrm{\degree }\, \mathrm{\Omega }"#),
            (#"\complexqty{1:30}{}"#, #"1\angle 30\mathrm{\degree }"#),
            (#"\complexqty{1:30}{\degree}"#, #"1\angle 30\mathrm{\degree \degree }"#),
        ])
    }

    /// The sign belongs to the phase, so it has no space around it. The widths of these results in lualatex are the same as
    /// those of the package, except for the `<`, which has space only on one side there.
    func testSignOfThePhase() {
        check([
            (#"\complexqty{1.5:-30.25}{\ohm}"#, #"1.5\angle {-}30.25\mathrm{\degree }\, \mathrm{\Omega }"#),
            (#"\complexqty[complex-angle-unit=radians]{1.5:-0.5}{\ohm}"#, #"1.5\angle {-}0.5\, \mathrm{\Omega }"#),
            (#"\complexnum[complex-angle-unit=radians]{1.5:-0.5}"#, #"1.5\angle {-}0.5"#),
            (#"\complexnum{1:\pm30}"#, #"1\angle {\pm }30\mathrm{\degree }"#),
            (#"\complexnum[parse-numbers=false]{1:-30}"#, #"1\angle {-}30\mathrm{\degree }"#),
            (#"\complexnum[parse-numbers=false]{1:<30}"#, #"1\angle <30\mathrm{\degree }"#),
            (#"\complexnum[parse-numbers=false]{1:-x+y}"#, #"1\angle {-}x+y\mathrm{\degree }"#),
            // The brackets are not supported in complex numbers. The package prints them without the sign
            (#"\complexnum[bracket-negative-numbers]{1:-30}"#, #"1\angle {-}30\mathrm{\degree }"#),
            // Elsewhere a sign after something else is a subtraction
            (#"\complexnum{-1.5:-30}"#, #"-1.5\angle {-}30\mathrm{\degree }"#),
            (#"x\num{-1}"#, "x-1"),
            (#"x\complexnum{-1:30}"#, #"x-1\angle 30\mathrm{\degree }"#),
        ])
        let atoms = MTMathListBuilder.build(fromString: #"x\num{-1}\complexnum{1:-1}"#)?.finalized.atoms
        XCTAssertEqual(atoms?.filter { $0.nucleus == "\u{2212}" }.map { $0.type }, [.binaryOperator, .ordinary])
    }

    /// The package loses the comparator, the unit, or the product sign, or adds brackets in wrong places, so the results
    /// are ours.
    func testComplexNumbersThatThePackageGetsWrong() {
        check([
            (#"\complexnum[separate-uncertainty]{1.2(3)+4.5(6)ie2}"#, #"(1.2\pm 0.3+(4.5\pm 0.6)\mathrm{i})\times 10^{2}"#),
            (#"\complexnum[separate-uncertainty]{1.2(3)+1(6)i}"#, #"1.2\pm 0.3+(1\pm 6)\mathrm{i}"#),
            (#"\complexnum[bracket-negative-numbers]{-1-2i}"#, #"-1-2\mathrm{i}"#),
            (#"\complexnum[print-zero-exponent]{1+2i}"#, #"(1+2\mathrm{i})\times 10^{0}"#),
            (#"\complexnum[print-unity-mantissa=false]{1+1ie3}"#, #"(1+\mathrm{i})\times 10^{3}"#),
            (#"\complexqty{1}{\ohm}"#, #"1\, \mathrm{\Omega }"#),
            (#"\complexqty[per-mode=symbol]{1:30}{\per\second}"#, #"1\angle 30\mathrm{\degree }/\mathrm{s}"#),
            (#"\complexnum{<2i}"#, #"{<}2\mathrm{i}"#),
        ])
    }

    func testInvalidListsAndComplexNumbers() {
        let errors = [
            (#"\qtylist{1;2}{\foo}"#, #"Invalid command \foo"#),
            (#"\qtylist{1;2}"#, #"Missing { after \qtylist"#),
            (#"\numrange{1}"#, #"Missing { after \numrange"#),
            (#"\numlist{1;x}"#, "Invalid number 'x'"),
            (#"\numproduct{1 * 2}"#, "Invalid number '1 * 2'"),
            (#"\qtylist[list-units=power]{1;2}{\metre}"#, "Invalid value 'power' of the option list-units of siunitx"),
            (#"\qtylist[list-separator=\num{1}]{1;2}{\metre}"#, #"\num cannot be part of an option or a unit of siunitx"#),
            (#"\complexqty[prefix-mode=combine-exponent]{1ie5}{\metre}"#, "There is no prefix of siunitx for the power of ten 5"),
            (#"\numlist[list-exponents=combine]{1e\pm3;1}"#, #"The exponent '\pm3' of siunitx cannot be changed"#),
        ]
        for (formula, message) in errors { XCTAssertEqual(self.error(formula), message, formula) }
        for number in ["abc", "1+2", "1+2i+3", "1i2", "1+2+3i", "1+2+i3", "1+i2i", "1+2e3i", "ii", "+", "1+e3", "1++i", "--i"] {
            XCTAssertEqual(self.error("\\complexnum{\(number)}"), "Invalid number '\(number)'")
        }
        for number in ["1:2:3", "1:", ":1", ":"] {
            XCTAssertEqual(self.error("\\complexnum{\(number)}"), "Invalid polar form '\(number)'")
        }
        // Only the magnitude can have an exponent, an uncertainty or a comparator
        for phase in ["2e3", "2(3)", "<2", "abc"] {
            XCTAssertEqual(self.error("\\complexnum{1:\(phase)}"), "Invalid number '\(phase)'")
        }
    }

    // MARK: - Version 2 and settings

    /// The package still has the commands of version 2. `\SI` can have a unit in front, such as a currency.
    func testVersion2Commands() {
        check([
            (#"\si{\metre\per\second}"#, #"\mathrm{m}\, \mathrm{s}^{-1}"#),
            (#"\si[per-mode=symbol]{\metre\per\second}"#, #"\mathrm{m}/\mathrm{s}"#),
            (#"\si{m/s}"#, #"\mathrm{m}/\mathrm{s}"#),
            (#"\SI{1.5}{\metre}"#, #"1.5\, \mathrm{m}"#),
            (#"\SI[round-mode=places]{1.234}{\metre}"#, #"1.23\, \mathrm{m}"#),
            (#"\SI{1.99}[\$]{\per\kilogram}"#, #"\mathrm{\$ }1.99\, \mathrm{kg}^{-1}"#),
            (#"\SI{1.99}[\$]{}"#, #"\mathrm{\$ }1.99"#),
            (#"\SI{1.99}[]{\metre}"#, #"1.99\, \mathrm{m}"#),
            (#"\SI[per-mode=symbol]{1.99}[\$]{\per\kilogram}"#, #"\mathrm{\$ }1.99/\mathrm{kg}"#),
            (#"\SI{12}{\degree}"#, #"12\mathrm{\degree }"#),
            (#"\SIlist{1;2;3}{\metre}"#, #"1\, \mathrm{m},\  2\, \mathrm{m}\  \mathrm{and}\  3\, \mathrm{m}"#),
            (#"\SIlist[list-units=single]{1;2;3}{\metre}"#, #"1,\  2\  \mathrm{and}\  3\, \mathrm{m}"#),
            (#"\SIrange{1}{2}{\metre}"#, #"1\, \mathrm{m}\  \mathrm{to}\  2\, \mathrm{m}"#),
            (#"\SIrange[range-units=single]{1}{2}{\metre}"#, #"1\  \mathrm{to}\  2\, \mathrm{m}"#),
            (#"\SI{1}{}"#, "1"),
        ])
    }

    /// Settings apply to the rest of the formula, also in its nested parts.
    func testSetup() {
        check([
            (#"\sisetup{output-decimal-marker={,}}\num{1.5}+\num{2.5}"#, "1{,}5+2{,}5"),
            (#"\sisetup{}\num{1.5}"#, "1.5"),
            (#"\num{1.5}\sisetup{output-decimal-marker={,}}\num{1.5}"#, "1.51{,}5"),
            (#"\sisetup{round-mode=places}\sisetup{round-precision=1}\num{1.55}\num[round-precision=3]{1.55}\num{1.55}"#,
             "1.61.5501.6"),
            (#"\sisetup{per-mode=symbol}\qty{1}{\metre\per\second}"#, #"1\, \mathrm{m}/\mathrm{s}"#),
            (#"\sisetup{quantity-product=\cdot}\qty{1}{\degree}\qty{1}{\metre}"#, #"1\mathrm{\degree }1\cdot \mathrm{m}"#),
            (#"\sisetup{group-digits=none}\num[parse-numbers=false]{\num{12345}}"#, "12345"),
            (#"\num[parse-numbers=false]{\num{12345}}"#, "12345"),
            (#"\sisetup{angle-mode=arc,complex-root-position=before-number}\ang{1.5}\complexnum{1+2i}"#,
             #"1\mathrm{\degree }30{}^{\mathrm{\prime }}0{}^{\mathrm{\prime \prime }}1+\mathrm{i}2"#),
            (#"\sisetup{group-digits=none}\text{\num{12345}}"#, "12345"),
            (#"\sisetup{group-digits=none}\sqrt{\num{12345}}"#, #"\sqrt{12345}"#),
        ])
    }

    func testDeclaredUnits() {
        check([
            (#"\DeclareSIUnit\foo{fo}\qty{1}{\kilo\foo}"#, #"1\, \mathrm{kfo}"#),
            (#"\DeclareSIUnit{\foo}{fo}\qty{1}{\foo\squared}"#, #"1\, \mathrm{fo}^{2}"#),
            (#"\DeclareSIUnit\foo{\metre\per\second}\unit{\foo}"#, #"\mathrm{m}\, \mathrm{s}^{-1}"#),
            (#"\DeclareSIUnit\foo{\metre\per\second}\unit{\per\foo}"#, #"\mathrm{m}^{-1}\, \mathrm{s}^{-1}"#),
            (#"\DeclareSIUnit\metre{M}\unit{\metre\cm}"#, #"\mathrm{M}\, \mathrm{cM}"#),
            (#"\DeclareSIUnit[quantity-product={}]\foo{fo}\qty{1}{\foo}\qty{1}{\foo\metre}"#,
             #"1\mathrm{fo}1\, \mathrm{fo}\, \mathrm{m}"#),
            (#"\DeclareSIUnit[per-mode=symbol]\kmph{\km\per\hour}\qty{1}{\kmph}\unit{\km\per\hour}"#,
             #"1\, \mathrm{km}/\mathrm{hkm}\, \mathrm{h}^{-1}"#),
            (#"\DeclareSIUnit\knot{kn}\DeclareSIUnit\nm{NM}\unit{\nm\per\knot}"#, #"\mathrm{NM}\, \mathrm{kn}^{-1}"#),
            (#"\DeclareSIUnit\molar{\mole\per\cubic\deci\metre}\unit{\milli\molar}"#, #"\mathrm{mmol}\, \mathrm{dm}^{-3}"#),
            (#"\DeclareSIUnit\foo{f\text{o}^2}\unit{\foo}"#, #"\mathrm{fo}^{\mathrm{2}}"#),
            (#"\DeclareSIPrefix\mypre{K}{3}\unit{\mypre\metre}"#, #"\mathrm{Km}"#),
            (#"\DeclareSIPrefix\mypre{K}{3}\qty[prefix-mode=combine-exponent]{1e3}{\metre}"#, #"1\, \mathrm{Km}"#),
            (#"\DeclareSIPrefix\mypre{X}{5}\qty[prefix-mode=combine-exponent]{1e5}{\metre}"#, #"1\, \mathrm{Xm}"#),
            (#"\DeclareSIPrefix\mypre{X}{5}\qty[prefix-mode=extract-exponent]{1}{\mypre\metre}"#, #"1\times 10^{5}\, \mathrm{m}"#),
            (#"\DeclareSIPrefix\mypre{X}{-5}\qty[prefix-mode=extract-exponent]{1}{\mypre\metre}"#,
             #"1\times 10^{-5}\, \mathrm{m}"#),
            (#"\DeclareBinaryPrefix{\mybi}{Xi}{100}\unit{\mybi\byte}"#, #"\mathrm{XiB}"#),
            (#"\DeclareSIPower\quartic\tothefourth{4}\unit{\quartic\metre\per\second\tothefourth}"#,
             #"\mathrm{m}^{4}\, \mathrm{s}^{-4}"#),
            (#"\DeclareSIPower{\quartic}{\tothefourth}{4}\unit{\quartic\metre}"#, #"\mathrm{m}^{4}"#),
            (#"\DeclareSIPrePower\quartic{4}\unit{\quartic\metre}"#, #"\mathrm{m}^{4}"#),
            (#"\DeclareSIPostPower\tothefourth{4}\unit{\metre\tothefourth}"#, #"\mathrm{m}^{4}"#),
            (#"\DeclareSIQualifier\polymer{pol}\unit{\gram\polymer\per\mole\polymer}"#,
             #"\mathrm{g}_{\mathrm{pol}}\, \mathrm{mol}^{-1}_{\mathrm{pol}}"#),
            (#"\DeclareSIQualifier\cat{cat}\unit[qualifier-mode=bracket]{\gram\cat}"#, #"\mathrm{g}(\mathrm{cat})"#),
            (#"\DeclareSIUnit\foo{\bar}\unit{\foo}"#, #"\mathrm{bar}"#),
            (#"\DeclareSIPower\a\b{x}\unit{\a\metre}"#, #"\mathrm{m}^{x}"#),
        ])
    }

    /// Settings and other packages do not lose each other in a formula inside a chemical one.
    func testSettingsInsideOtherCommands() {
        check([
            (#"\sisetup{group-digits=none}\ce{A ->[$\num{12345}$] B}\num{12345}"#,
             MTMathListBuilder.mathListToString(MTMathListBuilder.build(fromString: #"\ce{A ->[$12345$] B}12345"#))),
            (#"\ce{A$\sisetup{group-digits=none}\num{12345}$}\num{12345}"#, #"\mathrm{A}1234512\, 345"#),
            (#"\sisetup{group-digits=none}\left(\frac{\num{12345}}{x^{\num{12345}}}\right)"#, #"\left( \frac{12345}{x^{12345}}\right) "#),
            (#"\sisetup{group-digits=none}\begin{matrix}\num{12345}&\num{12345}\end{matrix}"#,
             #"\begin{matrix}12345&12345\end{matrix}"#),
            (#"\ce{A$\unit[per-mode=symbol-or-fraction]{\metre\per\second}$}"#, #"\mathrm{A}\frac{\mathrm{m}}{\mathrm{s}}"#),
            (#"$\ce{A$\unit[per-mode=symbol-or-fraction]{\metre\per\second}$}$"#, #"\textstyle \mathrm{Am}/\mathrm{s}"#),
        ])
    }

    func testInvalidSettings() {
        let errors = [
            (#"\sisetup{foo=1}\num{1}"#, "Unknown option foo of siunitx"),
            (#"\sisetup"#, #"Missing { after \sisetup"#),
            (#"\DeclareSIUnit\foo\unit{\foo}"#, #"Missing { after \DeclareSIUnit"#),
            (#"\DeclareSIUnit{foo}{fo}"#, #"Missing command after \DeclareSIUnit"#),
            (#"\DeclareSIUnit\"#, #"Missing command after \DeclareSIUnit"#),
            (#"\DeclareSIUnit\foo{\foo}\unit{\foo}"#, #"The unit \foo of siunitx has too many parts"#),
            (#"\DeclareSIUnit\foo{\kilo\foo}\unit{\foo}"#, #"A unit cannot have two parts like \kilo"#),
            (#"\DeclareSIUnit\foo{\num{1}}\unit{\foo}"#, #"\num cannot be part of an option or a unit of siunitx"#),
            (#"\DeclareSIUnit[foo=1]\foo{fo}\unit{\foo}"#, "Unknown option foo of siunitx"),
            (#"\DeclareSIPrefix\x{x}{a}"#, #"'a' is not an integer in \DeclareSIPrefix"#),
            // A unit has a meaning only as an argument
            (#"\DeclareSIUnit\foo{fo}\foo"#, #"Invalid command \foo"#),
            (#"\SI{1}[x{\metre}"#, #"Missing ] after \SI"#),
        ]
        for (formula, message) in errors { XCTAssertEqual(self.error(formula), message, formula) }
    }

    /// Each unit consists of the one before it twice.
    func testUnitsThatGrow() {
        let units = "abcdefghijklmnopqrstuvwxyz".map { String($0) }
        let declarations = zip(units.dropFirst(), units).map { "\\DeclareSIUnit\\\($0){\\\($1)\\\($1)}" }.joined()
        XCTAssertEqual(self.error("\\DeclareSIUnit\\a{a}\(declarations)\\unit{\\c}"), nil)
        XCTAssertTrue(self.error("\\DeclareSIUnit\\a{a}\(declarations)\\unit{\\z}")?.hasSuffix("of siunitx has too many parts") ?? false)
    }

    // MARK: - The package

    /// Parses with the given packages only.
    private func build(_ formula: String, with packages: [MTPackage]) -> (latex: String, error: String?) {
        let tables = MTCommandTables(packages: packages, added: MTCommandTables.AddedSymbols())
        var builder = MTMathListBuilder(string: formula, tables: tables)
        let list = builder.build()
        return (MTMathListBuilder.mathListToString(list), builder.error?.localizedDescription)
    }

    func testPreamble() {
        let preamble = #"\sisetup{output-decimal-marker={,}, per-mode=symbol} \DeclareSIUnit\foo{fo}"#
        let package = MTPackage.siunitx(preamble: preamble)
        XCTAssertEqual(package.name, MTPackage.siunitx.name)
        let result = self.build(#"\qty{1.5}{\foo\per\second}\sisetup{output-decimal-marker=.}\num{1.5}"#, with: [package])
        XCTAssertEqual(result.latex, #"1{,}5\, \mathrm{fo}/\mathrm{s}1.5"#)
        XCTAssertNil(result.error)
        // The next formula starts with the preamble again
        XCTAssertEqual(self.build(#"\num{1.5}"#, with: [package]).latex, "1{,}5")
        XCTAssertEqual(self.build(#"\num{1.5}"#, with: [.siunitx(preamble: "")]).latex, "1.5")
    }

    func testInvalidPreamble() {
        for (preamble, message) in [(#"\sisetup{foo=1}"#, "Unknown option foo of siunitx"), (#"\foo"#, #"Invalid command \foo"#),
                                    ("x", #"only \sisetup and commands that declare something can be in it"#),
                                    (#"\num{1}"#, #"only \sisetup and commands that declare something can be in it"#),
                                    (#"\sisetup{}}"#, "Mismatched braces."), (#"\sisetup{"#, "Missing closing brace")] {
            let package = MTPackage.siunitx(preamble: preamble)
            for formula in [#"\num{1}"#, #"\unit{\metre}"#, #"\sisetup{}"#] {
                XCTAssertEqual(self.build(formula, with: [package]).error, "Invalid preamble of siunitx: \(message)", preamble)
            }
        }
    }

    func testEveryCommandWorksWithoutOtherPackages() {
        let formulas = [
            "num": #"\num{1.5}"#, "unit": #"\unit{\metre}"#, "qty": #"\qty{1}{\metre}"#, "ang": #"\ang{1;2;3}"#,
            "duration": #"\duration{1;2;3}"#, "numlist": #"\numlist{1;2;3}"#, "numproduct": #"\numproduct{1x2}"#,
            "numrange": #"\numrange{1}{2}"#, "qtylist": #"\qtylist{1;2;3}{\metre}"#, "qtyproduct": #"\qtyproduct{1x2}{\metre}"#,
            "qtyrange": #"\qtyrange{1}{2}{\metre}"#, "complexnum": #"\complexnum{1:30}"#, "complexqty": #"\complexqty{1+2i}{\ohm}"#,
            "si": #"\si{\angstrom\hbar}"#, "SI": #"\SI{1}[\$]{\degreeCelsius}"#, "SIlist": #"\SIlist{1;2}{\metre}"#,
            "SIrange": #"\SIrange{1}{2}{\metre}"#, "sisetup": #"\sisetup{per-mode=fraction}\unit{\metre\per\second}"#,
            "DeclareSIUnit": #"\DeclareSIUnit\foo{fo}\unit{\foo}"#, "DeclareSIPrefix": #"\DeclareSIPrefix\foo{fo}{5}\unit{\foo\metre}"#,
            "DeclareBinaryPrefix": #"\DeclareBinaryPrefix\foo{fo}{5}\unit{\foo\metre}"#,
            "DeclareSIPower": #"\DeclareSIPower\foo\bar{5}\unit{\foo\metre}"#,
            "DeclareSIPrePower": #"\DeclareSIPrePower\foo{5}\unit{\foo\metre}"#,
            "DeclareSIPostPower": #"\DeclareSIPostPower\foo{5}\unit{\metre\foo}"#,
            "DeclareSIQualifier": #"\DeclareSIQualifier\foo{fo}\unit{\metre\foo}"#,
        ]
        XCTAssertEqual(Set(formulas.keys), Set(MTPackage.siunitx.commands.keys))
        for (name, formula) in formulas {
            let alone = self.build(formula, with: [.siunitx]), all = self.build(formula, with: MTPackageRegistry.defaultPackages)
            XCTAssertNil(alone.error, name)
            XCTAssertFalse(alone.latex.isEmpty, name)
            XCTAssertEqual(alone.latex, all.latex, name)
        }
    }

    /// The names of units keep their meaning in the rest of the formula.
    func testUnitsAreNotSymbols() {
        check([(#"\unit{\pm}\pm\square\unit{\square\metre}"#, #"\mathrm{pm}\pm \square \mathrm{m}^{2}"#)])
        XCTAssertEqual(self.error(#"\metre"#), #"Invalid command \metre"#)
        XCTAssertEqual(self.error(#"\kilo"#), #"Invalid command \kilo"#)
    }

    // MARK: - Any input

    func testAnyCombinationOfTokens() {
        let number = ["1", "0", ".", "-", "+", "e", "(", ")", ":", ";", "x", "i", "<", "{}", #"\pm "#, " "]
        let unit = [#"\metre"#, #"\kilo"#, #"\per"#, #"\squared"#, #"\of{x}"#, #"\tothe{2}"#, "m", "^", "_", "/", ".", "{}", "~", "2", #"\gram"#]
        let options = ["", "[uncertainty-mode=separate,list-units=bracket,product-units=power,range-exponents=combine]",
                       "[prefix-mode=combine-exponent,exponent-mode=engineering,per-mode=fraction]",
                       "[prefix-mode=extract-exponent,round-mode=figures,angle-mode=arc,duration-mode=decimal]"]
        let font = MTFontManager.fontManager.defaultFont
        func check(_ formula: String) {
            var error: NSError?
            guard let list = MTMathListBuilder.build(fromString: formula, error: &error) else {
                XCTAssertNotNil(error, formula)
                return
            }
            XCTAssertNotNil(MTTypesetter.createLineForMathList(list.finalized, font: font, style: .display), formula)
        }
        var index = 0
        for a in number { for b in number { for c in number {
            let text = a + b + c, option = options[index % 4]
            index += 1
            switch index % 5 {
            case 0: check("\\qty\(option){\(text)}{\\kilo\\gram}")
            case 1: check("\\ang\(option){\(text)}")
            case 2: check("\\qtylist\(option){\(text)}{\\metre}")
            case 3: check("\\qtyproduct\(option){\(text)}{\\kilo\\metre}")
            default: check("\\complexqty\(option){\(text)}{\\ohm}")
            }
            check("\\num\(option){1\(text)2}")
        } } }
        for a in unit { for b in unit { for c in unit {
            index += 1
            check("\\qty\(options[index % 4]){2e3}{\(a + b + c)}")
        } } }
    }

    /// Each font can typeset what the commands give.
    func testEveryFont() {
        let list = MTMathListBuilder.build(fromString: #"""
            \num{<-12345.678(9)e-3}\qty[per-mode=fraction]{1.5}{\kilo\metre\per\micro\second\squared}\ang{1;2;3}\unit{\ohm\degreeCelsius}
            \numlist{1;2;3}\numproduct{1x2}\qtyrange[range-phrase=--]{1}{2}{\percent}\complexnum{1:30}\unit{\angstrom\hbar\bohr}
            """#)
        for mathFont in MathFont.allCases {
            let font = MTFontManager.fontManager.font(withName: mathFont.rawValue, size: 20)
            let display = MTTypesetter.createLineForMathList(list, font: font, style: .display)
            XCTAssertGreaterThan(display?.width ?? 0, 500, mathFont.rawValue)
        }
    }

    // MARK: - After the review

    func testTextAndFormulasInsideEachOther() {
        check([
            (#"\unit{a\ensuremath{\mu}m}"#, #"\mathrm{a\mu m}"#),
            (#"\unit{\mu\ensuremath{m}}"#, #"\mathrm{\mu m}"#),
            (#"\unit{\text {a}\mbox{b}}"#, #"\mathrm{ab}"#),
            (#"\num[parse-numbers=false]{x^\ensuremath{2}}"#, "x^{2}"),
            (#"\num[parse-numbers=false]{\{\text{\{}\}}"#, #"\{ \mathrm{\{ }\} "#),
            (#"\num[parse-numbers=false]{\text{a--b\ensuremath{x}}y''}"#, #"\mathrm{a\textendash bx}y^{\prime \prime }"#),
        ])
    }

    /// The parts of a unit can end with a command that has no space behind it.
    func testCommandsInFrontOfLetters() {
        check([
            (#"\DeclareSIPrefix\mymicro{\mu}{-6}\unit{\mymicro\metre}"#, #"\mathrm{\mu m}"#),
            (#"\DeclareSIPrefix\mymicro{\mu}{-6}\unit{\mymicro\metre\squared}"#, #"\mathrm{\mu m}^{2}"#),
            (#"\DeclareSIPrefix\mymicro{\mu}{-6}\qty[prefix-mode=combine-exponent]{1e-6}{\metre}"#, #"1\, \mathrm{\mu m}"#),
            (#"\DeclareSIUnit\foo{\Omega}\unit[qualifier-mode=combine]{\foo\of{a}}"#, #"\mathrm{\Omega a}"#),
            (#"\DeclareSIUnit\foo{\Omega}\unit{\foo m}"#, #"\mathrm{\Omega m}"#),
            (#"\unit[per-mode=symbol,per-symbol-script-correction=\mu,per-symbol=p]{\metre\squared\per\second}"#,
             #"\mathrm{m}^{2}\mu p\mathrm{s}"#),
            (#"\unit[per-mode=repeated-symbol,per-symbol=\mu]{\metre\per\second\per\kelvin}"#, #"\mathrm{m}\mu \mathrm{s}\mu \mathrm{K}"#),
            (#"\unit[qualifier-mode=phrase,qualifier-phrase=\mu]{\metre\of{a}}"#, #"\mathrm{m}\mu \mathrm{a}"#),
            (#"\num[exponent-product=\mu,exponent-base=a]{1e2}"#, #"1\mu a^{2}"#),
        ])
    }

    /// The package calculates with 16 digits, and rounds before it splits a value.
    func testAnglesCloseToTheNextMinute() {
        check([
            (#"\ang[angle-mode=arc]{0.9999999999999999999}"#, #"1\mathrm{\degree }"#),
            (#"\ang[angle-mode=arc]{-0.9999999999999999999}"#, #"-1\mathrm{\degree }"#),
            (#"\ang[angle-mode=arc]{12345.9999999999999999}"#, #"12\, 346\mathrm{\degree }"#),
            (#"\ang[angle-mode=arc]{0.0166666666666666666}"#,
             #"0\mathrm{\degree }1{}^{\mathrm{\prime }}0{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc]{0.3333333333333333333}"#,
             #"0\mathrm{\degree }20{}^{\mathrm{\prime }}0{}^{\mathrm{\prime \prime }}"#),
            (#"\ang[angle-mode=arc]{2.3333333333333333333}"#,
             #"2\mathrm{\degree }19{}^{\mathrm{\prime }}59.999\, 999\, 999\, 998\, 8{}^{\mathrm{\prime \prime }}"#),
        ])
    }

    /// A number inside an option does not end either if an app has given the command another name.
    func testAliasInsideAnOption() {
        let app = MTPackage(name: "app", aliases: ["nn": "num", "uu": "nn"], commands: [
            "one": .list { builder, _ in builder.buildInternal(true) },
        ])
        func error(_ formula: String) -> String? { self.build(formula, with: [.siunitx, .mhchem, app]).error }
        let message = #"\num cannot be part of an option or a unit of siunitx"#
        XCTAssertNil(error(#"\nn{1e1}\uu{2}\one{\nn{3}}"#))
        XCTAssertNil(error(#"\num[parse-numbers=false]{\nn{1e1}}"#))
        XCTAssertEqual(error(#"\sisetup{exponent-base=\nn{1e1}}\num{1e1}"#), message)
        XCTAssertEqual(error(#"\sisetup{exponent-base=\uu{1e1}}\num{1e1}"#), message)
        XCTAssertEqual(error(#"\sisetup{exponent-base=\one{\nn{1e1}}}\num{1e1}"#), message)
        XCTAssertEqual(error(#"\sisetup{exponent-base=\text{\nn{1e1}}}\num{1e1}"#), message)
        XCTAssertEqual(error(#"\sisetup{exponent-base=\ce{A$\nn{1e1}$}}\num{1e1}"#), message)
        XCTAssertEqual(error(#"\unit{x\nn{1}}"#), message)
        XCTAssertEqual(error(#"\DeclareSIUnit\foo{\uu{1}}\unit{\foo}"#), message)
    }

    /// The power of ten cannot be divided by the power 0, and powers with more digits than a `Decimal` has cannot change.
    func testPowersThatCannotBeCombined() {
        let message = "A unit of siunitx with the power 0 cannot be combined with a power of ten"
        XCTAssertEqual(self.error(#"\qty[prefix-mode=combine-exponent]{1e3}{\metre\tothe{0}}"#), message)
        XCTAssertEqual(self.error(#"\qty[prefix-mode=combine-exponent]{1e3}{\metre\tothe{0.0}\second}"#), message)
        check([
            (#"\qty[prefix-mode=combine-exponent]{1e0}{\metre\tothe{0}}"#, #"1\, \mathrm{m}^{0}"#),
            (#"\qty[prefix-mode=combine-exponent]{1e3}{\second\metre\tothe{0}}"#, #"1\, \mathrm{ks}\, \mathrm{m}^{0}"#),
            (#"\qty[prefix-mode=extract-exponent]{1e3}{\kilo\metre\tothe{0}}"#, #"1\times 10^{3}\, \mathrm{m}^{0}"#),
        ])
        for power in [String(repeating: "9", count: 39), "0." + String(repeating: "0", count: 40) + "1"] {
            XCTAssertEqual(self.error("\\unit{\\per\\metre\\tothe{\(power)}}"),
                           "The power '\(power)' of a unit of siunitx has too many digits")
            check([("\\unit{\\metre\\tothe{\(power)}}", "\\mathrm{m}^{\(power)}")])
        }
    }

    /// Brackets show that the imaginary unit belongs to the number and to its uncertainty. The package writes them only
    /// in front of a power of ten.
    func testImaginaryPartsWithAnUncertainty() {
        func check(_ options: String, _ number: String, _ expected: String) {
            self.check([("\\complexnum[separate-uncertainty\(options)]{\(number)}", expected)])
        }
        check("", "4.5(6)i", #"(4.5\pm 0.6)\mathrm{i}"#)
        check("", "-4.5(6)i", #"-(4.5\pm 0.6)\mathrm{i}"#)
        check("", "4.5(6)ie2", #"((4.5\pm 0.6)\mathrm{i})\times 10^{2}"#)
        check("", "1.2(3)-4.5(6)i", #"1.2\pm 0.3-(4.5\pm 0.6)\mathrm{i}"#)
        check(",complex-root-position=before-number", "4.5(6)i", #"\mathrm{i}(4.5\pm 0.6)"#)
        check(",complex-root-position=before-number", "1.2(3)+4.5(6)i", #"1.2\pm 0.3+\mathrm{i}(4.5\pm 0.6)"#)
        check(",bracket-ambiguous-numbers=false", "1.2(3)+4.5(6)i", #"1.2\pm 0.3+4.5\pm 0.6\mathrm{i}"#)
        self.check([
            (#"\complexqty[separate-uncertainty]{4.5(6)i}{\ohm}"#, #"(4.5\pm 0.6)\mathrm{i}\, \mathrm{\Omega }"#),
            (#"\complexnum{1.2(3)+4.5(6)i}"#, #"1.2(3)+4.5(6)\mathrm{i}"#),
            (#"\complexnum{1+4.5(6)(2)i}"#, #"1+(4.5\pm 0.6\pm 0.2)\mathrm{i}"#),
        ])
    }

    /// The styles that TeX uses, checked with `lualatex`. For each `\U`, D stands for the unit in display style, which is
    /// a fraction here, and I for the one in the other styles, which has a slash.
    func testPerModeFollowsTheStyle() {
        let formulas = [
            (#"\U^{x}"#, "D"), (#"x^{\U}"#, "I"), (#"x_{\U}"#, "I"), (#"\frac{\U}{b}"#, "I"), (#"\frac{a}{\U}"#, "I"),
            (#"\dfrac{\U}{b}"#, "I"), (#"\tfrac{\U}{b}"#, "I"), (#"\cfrac{\U}{b}"#, "I"), (#"\binom{\U}{b}"#, "I"),
            (#"\genfrac{}{}{}{0}{\U}{b}"#, "I"), (#"{\U\over b}"#, "I"), (#"{a\over\U}"#, "I"), (#"\frac{\displaystyle\U}{b}"#, "D"),
            (#"\sqrt{\U}"#, "D"), (#"\sqrt[\U]{x}"#, "I"), (#"\left(\U\right)"#, "D"), (#"\left(\frac{\U}{b}\middle|\U\right)"#, "ID"),
            (#"\begin{matrix}\U\end{matrix}"#, "I"), (#"\begin{pmatrix}a&\U\end{pmatrix}"#, "I"),
            (#"\begin{smallmatrix}\U\end{smallmatrix}"#, "I"), (#"\begin{cases}\U&\U\end{cases}"#, "II"),
            (#"\begin{aligned}\U&\U\end{aligned}"#, "DD"), (#"x^{\begin{aligned}\U&\U\end{aligned}}"#, "DD"),
            (#"\begin{matrix}x^{\U}&\displaystyle\U\end{matrix}"#, "ID"), (#"\sum_{\substack{\U\\\U}}"#, "II"),
            (#"\textstyle\U"#, "I"), (#"\scriptstyle\U"#, "I"), (#"\textstyle a\displaystyle\U"#, "D"), (#"{\textstyle\U}\U"#, "ID"),
            (#"{\textstyle a{\displaystyle\U}\U}\U"#, "DID"), (#"\overset{\U}{\U}"#, "ID"), (#"\stackrel{\U}{\U}"#, "ID"),
            (#"\xrightarrow[\U]{\U}"#, "II"), (#"\hat{\U}\overline{\U}\underline{\U}\cancel{\U}"#, "DDDD"),
            (#"\textcolor{red}{\U}\mathrlap{\U}\lefteqn{\U}\mathrm{\U}\pmod{\U}"#, "DDDDD"),
            (#"\abs{\U}\norm{\U}\bra{\U}\Braket{\U|\U}"#, "DDDDD"), (#"\dv[\U]{\U}{x}"#, "III"), (#"\pd{\U}{\U}\br{\U}"#, "IID"),
            (#"\ce{A$\U$}"#, "D"), (#"\ce{A^{$\U$}}"#, "I"), (#"\ce{A ->[$\U$][$\U$] B}"#, "II"), (#"x^{\ce{A$\U$}}"#, "I"),
        ]
        for (formula, expected) in formulas {
            var error: NSError?
            let list = MTMathListBuilder.build(fromString: #"\sisetup{display-per-mode=fraction,inline-per-mode=symbol}"#
                + formula.replacingOccurrences(of: #"\U"#, with: #"\unit{\metre\per\second}"#), error: &error)
            XCTAssertNil(error, formula)
            let latex = MTMathListBuilder.mathListToString(list)
                .replacingOccurrences(of: #"\frac{\mathrm{m}}{\mathrm{s}}"#, with: "D").replacingOccurrences(of: "/", with: "I")
            XCTAssertEqual(latex.filter { "DI".contains($0) }, expected, formula)
        }
    }

    func testPerModeOfQuantitiesFollowsTheStyle() {
        let setup = #"\sisetup{display-per-mode=fraction,inline-per-mode=symbol}"#
        check([
            (#"x^{\qty{5}{\per\second}^a}"#, #"x^{5/\mathrm{s}^{a}}"#),
            (#"\frac{\qtyrange{1}{2}{\metre\per\second}}{b}"#,
             #"\frac{1\, \mathrm{m}/\mathrm{s}\  \mathrm{to}\  2\, \mathrm{m}/\mathrm{s}}{b}"#),
            (#"\qty{5}{\per\second}_a^b"#, #"5\, \frac{1}{\mathrm{s}}^{b}_{a}"#),
            (#"\left(\qty{1}{\metre\per\second}\middle|x\middle|\right)"#,
             #"\left( 1\, \frac{\mathrm{m}}{\mathrm{s}}\middle| x\middle| \right) "#),
            (#"\pd{u}{\unit{\metre\per\second},\unit{\metre\per\kelvin}}"#,
             #"\frac{\partial ^{2}u}{\partial \mathrm{m}/\mathrm{s}\partial \mathrm{m}/\mathrm{K}}"#),
        ].map { (setup + $0, $1) })
        XCTAssertEqual(self.error(setup + #"\operatorname{a\unit{\per\second}}"#),
                       #"The style inside \operatorname is not known, so nothing in it can depend on the style"#)
    }
}
