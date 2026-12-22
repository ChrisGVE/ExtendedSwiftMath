import XCTest
@testable import ExtendedSwiftMath

/// Tests for the commands of the LaTeX `physics` package.
final class PhysicsPackageTests: XCTestCase {

    /// Builds the LaTeX, checks that writing it back and parsing it again gives the same
    /// LaTeX, and that it can be typeset. Returns the list.
    @discardableResult
    private func parse(_ latex: String, file: StaticString = #filePath, line: UInt = #line) -> MTMathList? {
        var error: NSError? = nil
        let list = MTMathListBuilder.build(fromString: latex, error: &error)
        XCTAssertNil(error, latex, file: file, line: line)
        XCTAssertNotNil(list, latex, file: file, line: line)

        let written = MTMathListBuilder.mathListToString(list)
        let again = MTMathListBuilder.build(fromString: written, error: &error)
        XCTAssertNil(error, "\(latex) was written as \(written)", file: file, line: line)
        XCTAssertEqual(MTMathListBuilder.mathListToString(again), written, file: file, line: line)

        let font = MTFontManager.fontManager.defaultFont
        let display = MTTypesetter.createLineForMathList(list, font: font, style: .display)
        XCTAssertGreaterThan(display?.width ?? 0, 0, latex, file: file, line: line)
        return list
    }

    private func latex(_ list: MTMathList?) -> String {
        MTMathListBuilder.mathListToString(list)
    }

    // MARK: Delimiters

    func testDiracCapitals() throws {
        XCTAssertEqual(latex(parse("\\Bra{\\frac{a}{b}}")), latex(parse("\\bra{\\frac{a}{b}}")))
        XCTAssertEqual(latex(parse("\\Ket{\\frac{a}{b}}")), latex(parse("\\ket{\\frac{a}{b}}")))
    }

    func testBraketForms() throws {
        let twoArguments = latex(parse("\\braket{a}{b}"))
        XCTAssertEqual(latex(parse("\\braket{a|b}")), twoArguments)
        XCTAssertEqual(latex(parse("\\braket{a}")), latex(parse("\\braket{a}{a}")))
        // what follows a single argument is not part of the command
        XCTAssertEqual(parse("\\braket{a}+b")?.atoms.count, 3)
    }

    func testBraketBarStretches() throws {
        for source in ["\\Braket{x}{\\frac{a}{b}}", "\\Braket{x|\\frac{a}{b}}"] {
            let inner = try XCTUnwrap(parse(source)?.atoms.first as? MTInner)
            XCTAssertEqual(inner.middleDelimiters.map { $0.index }, [1], source)
            XCTAssertEqual(inner.innerList?.atoms.count, 2, source)
        }
        let inner = try XCTUnwrap(parse("\\Braket{a|H|b}")?.atoms.first as? MTInner)
        XCTAssertEqual(inner.middleDelimiters.map { $0.index }, [1, 2])
    }

    func testAbsAndNorm() throws {
        for (command, nucleus) in [("abs", "|"), ("Abs", "|"), ("norm", "\u{2016}"), ("Norm", "\u{2016}")] {
            let inner = try XCTUnwrap(parse("\\\(command){x}")?.atoms.first as? MTInner)
            XCTAssertEqual(inner.leftBoundary?.nucleus, nucleus)
            XCTAssertEqual(inner.rightBoundary?.nucleus, nucleus)
            XCTAssertEqual(latex(inner.innerList), "x")
        }
        // the starred forms keep the delimiters at their normal size
        let font = MTFontManager.fontManager.defaultFont
        for command in ["abs", "norm"] {
            let tall = MTTypesetter.createLineForMathList(parse("\\\(command){\\frac{a}{\\frac{b}{c}}}"), font: font, style: .display)!
            let fixed = MTTypesetter.createLineForMathList(MTMathListBuilder.build(fromString: "\\\(command)*{\\frac{a}{\\frac{b}{c}}}"), font: font, style: .display)!
            let content = MTTypesetter.createLineForMathList(parse("\\frac{a}{\\frac{b}{c}}"), font: font, style: .display)!
            XCTAssertEqual(fixed.descent, content.descent, accuracy: 0.01)
            XCTAssertGreaterThan(tall.ascent, fixed.ascent)
        }
    }

    // MARK: Vectors

    func testVectors() throws {
        XCTAssertEqual(latex(parse("\\vb{x}")), "\\mathbf{x}")
        XCTAssertEqual(latex(parse("\\vb*{x}")), "\\bm{x}")
        XCTAssertEqual(latex(parse("\\va{x}")), "\\vec{\\mathbf{x}}")
        XCTAssertEqual(latex(parse("\\va*{x}")), "\\vec{\\bm{x}}")
        XCTAssertEqual(latex(parse("\\vu{x}")), "\\hat{\\mathbf{x}}")
        // the bold style ends with the argument
        XCTAssertEqual(latex(parse("\\va{x}y")), "\\vec{\\mathbf{x}}y")
    }

    // MARK: Derivatives

    func testOrdinaryDerivative() throws {
        XCTAssertEqual(latex(parse("\\dv{x}")), "\\frac{\\mathrm{d}}{\\mathrm{d}x}")
        XCTAssertEqual(latex(parse("\\dv{f}{x}")), "\\frac{\\mathrm{d}f}{\\mathrm{d}x}")
        XCTAssertEqual(latex(parse("\\dv[2]{f}{x}")), "\\frac{\\mathrm{d}^{2}f}{\\mathrm{d}x^{2}}")
        XCTAssertEqual(latex(parse("\\dv[n]{x}")), "\\frac{\\mathrm{d}^{n}}{\\mathrm{d}x^{n}}")
        // a third group is not an argument
        XCTAssertEqual(parse("\\dv{f}{x}{y}")?.atoms.count, 2)
        parse("\\dv{\\dv{f}{x}}{y}")
    }

    func testPartialDerivative() throws {
        XCTAssertEqual(latex(parse("\\pdv{x}")), "\\frac{\\partial }{\\partial x}")
        XCTAssertEqual(latex(parse("\\pdv{f}{x}")), "\\frac{\\partial f}{\\partial x}")
        XCTAssertEqual(latex(parse("\\pdv[2]{f}{x}")), "\\frac{\\partial ^{2}f}{\\partial x^{2}}")
        XCTAssertEqual(latex(parse("\\pdv{f}{x}{y}")), "\\frac{\\partial ^{2}f}{\\partial x\\partial y}")
    }

    func testDerivativeOrderAfterSuperscript() throws {
        XCTAssertEqual(latex(parse("\\pdv[2]{f}{x^a}")), "\\frac{\\partial ^{2}f}{\\partial x^{a}{}^{2}}")
    }

    func testInlineDerivative() throws {
        let atom = try XCTUnwrap(MTMathListBuilder.build(fromString: "\\dv*{f}{x}")?.atoms.first as? MTInner)
        XCTAssertEqual(latex(atom.innerList), "\\mathrm{d}f/\\mathrm{d}x")
    }

    // MARK: Errors

    func testMissingArguments() throws {
        for source in ["\\abs", "\\norm", "\\va", "\\vu", "\\dv", "\\pdv", "{\\abs}", "\\dv[2]", "\\abs{x", "\\dv[2{x}"] {
            var error: NSError? = nil
            XCTAssertNil(MTMathListBuilder.build(fromString: source, error: &error), source)
            XCTAssertNotNil(error, source)
        }
        var error: NSError? = nil
        _ = MTMathListBuilder.build(fromString: "\\dv", error: &error)
        XCTAssertEqual(error?.localizedDescription, "Missing argument for \\dv")
    }
}
