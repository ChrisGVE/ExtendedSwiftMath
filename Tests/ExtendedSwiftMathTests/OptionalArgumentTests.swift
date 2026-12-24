import XCTest
@testable import ExtendedSwiftMath

/// Arguments in square brackets that do not end where they should.
final class OptionalArgumentTests: XCTestCase {

    /// Each input runs into a brace that closes something else, or nothing, before the bracket is closed.
    func testClosingBraceBeforeTheBracketIsAnError() {
        for latex in ["{\\sqrt[5}", "\\sqrt[5+3}", "\\sqrt[5+3}{x}", "\\frac{\\sqrt[5}{2}", "x^{\\pd[2}", "\\sqrt[}", "\\left(\\sqrt[5}\\right)"] {
            var error: NSError?
            let list = MTMathListBuilder.build(fromString: latex, error: &error)
            XCTAssertNil(list, latex)
            XCTAssertEqual(error?.code, MTParseErrors.mismatchBraces.rawValue, "\(latex): \(String(describing: error))")
        }
    }

    func testBracesInsideTheBracketsStillWork() {
        var error: NSError?
        let list = MTMathListBuilder.build(fromString: "\\sqrt[{5}]{x}", error: &error)
        XCTAssertNil(error)
        XCTAssertEqual(MTMathListBuilder.mathListToString(list), "\\sqrt[5]{x}")
    }
}
