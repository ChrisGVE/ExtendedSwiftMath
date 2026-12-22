import XCTest
@testable import ExtendedSwiftMath

/// Tests for the commands of the LaTeX `bropd` package. Most examples are those of its documentation.
final class BropdPackageTests: XCTestCase {

    /// Parses the LaTeX and writes it again, with `\mathrm` shortened to `\R` and no space around delimiters.
    /// Checks that the result can be parsed and typeset.
    private func written(_ latex: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        var error: NSError? = nil
        let list = MTMathListBuilder.build(fromString: latex, error: &error)
        XCTAssertNil(error, latex, file: file, line: line)
        let written = MTMathListBuilder.mathListToString(list)
        let again = MTMathListBuilder.build(fromString: written, error: &error)
        XCTAssertEqual(MTMathListBuilder.mathListToString(again), written, latex, file: file, line: line)
        let display = MTTypesetter.createLineForMathList(list, font: MTFontManager.fontManager.defaultFont, style: .display)
        XCTAssertGreaterThan(display?.width ?? 0, 0, latex, file: file, line: line)
        return written
            .replacingOccurrences(of: "\\mathrm", with: "\\R")
            .replacingOccurrences(of: "(\\\\(left|right)(\\\\.|.)) ", with: "$1", options: .regularExpression)
    }

    private func check(_ examples: [(String, String)], file: StaticString = #filePath, line: UInt = #line) {
        for (latex, expected) in examples {
            XCTAssertEqual(written(latex, file: file, line: line), expected, latex, file: file, line: line)
        }
    }

    func testBrackets() throws {
        check([
            ("\\br{x}", "\\left(x\\right)"),
            ("\\br{\\br{x-a}^2+\\br{y-b}^2}^{\\frac{1}{2}}",
             "\\left[\\left(x-a\\right)^{2}+\\left(y-b\\right)^{2}\\right]^{\\frac{1}{2}}"),
            // the deepest level inside determines the kind, also through a fraction
            ("\\br{\\br{a}\\frac{\\br{\\br{b}}}{c}}",
             "\\left\\{\\left(a\\right)\\frac{\\left[\\left(b\\right)\\right]}{c}\\right\\}"),
            ("\\br{\\br{\\br{\\br{x}}}}", "\\left(\\left\\{\\left[\\left(x\\right)\\right]\\right\\}\\right)"),
            ("\\br{\\br{a}}\\br{b}", "\\left[\\left(a\\right)\\right]\\left(b\\right)"),
        ])
    }

    func testOrdinaryDerivative() throws {
        check([
            ("\\od{y}{x}", "\\frac{\\R{d}y}{\\R{d}x}"),
            ("\\od st", "\\frac{\\R{d}s}{\\R{d}t}"),
            ("\\od[2]{u}{x}=-\\omega^2u", "\\frac{\\R{d}^{2}u}{\\R{d}x^{2}}=-\\omega ^{2}u"),
            ("\\odd{f}{x}{n}", "\\frac{\\R{d}^{n}f}{\\R{d}x^{n}}"),
        ])
    }

    func testPartialDerivative() throws {
        check([
            ("\\pd{u}{t}", "\\frac{\\partial u}{\\partial t}"),
            ("\\pd Et", "\\frac{\\partial E}{\\partial t}"),
            ("\\pd[3]{u}{x}", "\\frac{\\partial ^{3}u}{\\partial x^{3}}"),
            ("\\pd[n]xy", "\\frac{\\partial ^{n}x}{\\partial y^{n}}"),
            ("\\pd{u}{x,x,t}", "\\frac{\\partial ^{3}u}{\\partial x^{2}\\partial t}"),
            ("\\pd{u}{x_i,x_i,x_j}", "\\frac{\\partial ^{3}u}{\\partial x^{2}_{i}\\partial x_{j}}"),
            ("\\pdd{f}{x}{y}", "\\frac{\\partial ^{2}f}{\\partial x\\partial y}"),
            ("\\pdd{f}{x}{x}", "\\frac{\\partial ^{2}f}{\\partial x^{2}}"),
        ])
    }

    func testPartialDerivativeWithoutFunction() throws {
        check([
            ("\\pd{}{z}{x+y}", "\\frac{\\partial }{\\partial z}\\left(x+y\\right)"),
            ("\\pd{}{x_i}{\\br{E+p}u_i}", "\\frac{\\partial }{\\partial x_{i}}\\left[\\left(E+p\\right)u_{i}\\right]"),
            ("\\pd{}{z}{x}^2", "\\frac{\\partial }{\\partial z}\\left(x\\right)^{2}"),
            ("\\pd{!}{x}{y}", "\\frac{\\partial }{\\partial x}y"),
            ("\\pd{}{x}=0", "\\frac{\\partial }{\\partial x}=0"),
        ])
    }

    func testErrors() throws {
        for latex in ["\\br", "\\od", "\\od{y}", "\\pd{u}", "\\pd[2", "{\\pd{u}}", "\\odd{y}{x}", "\\pdd{u}{x}", "\\br{\\unknown}"] {
            var error: NSError? = nil
            XCTAssertNil(MTMathListBuilder.build(fromString: latex, error: &error), latex)
            XCTAssertNotNil(error, latex)
        }
    }
}
