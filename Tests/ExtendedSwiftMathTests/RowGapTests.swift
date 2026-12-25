import XCTest
@testable import ExtendedSwiftMath

/// `\\[2pt]`, `\\*` and `\label` in environments with several rows.
final class RowGapTests: XCTestCase {

    private func latex(_ string: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        var error: NSError?
        let list = MTMathListBuilder.build(fromString: string, error: &error)
        XCTAssertNil(error, string, file: file, line: line)
        return MTMathListBuilder.mathListToString(list)
    }

    /// The distance between the first two rows.
    private func distance(_ rows: String, in environment: String = "matrix") throws -> CGFloat {
        let list = try XCTUnwrap(MTMathListBuilder.build(fromString: "\\begin{\(environment)}\(rows)\\end{\(environment)}"))
        let font = MTFontManager.fontManager.latinModernFont(withSize: 20)
        let display = try XCTUnwrap(MTTypesetter.createLineForMathList(list, font: font, style: .display))
        let table = try XCTUnwrap(display.subDisplays.first as? MTMathListDisplay)
        XCTAssertGreaterThan(table.subDisplays.count, 1)
        return table.subDisplays[0].position.y - table.subDisplays[1].position.y
    }

    func testDistanceIsAddedBetweenTheRows() throws {
        for environment in ["matrix", "eqnarray", "gather"] {
            let normal = try self.distance(#"a\\b\\c"#, in: environment)
            for (gap, points) in [("2pt", 2), ("-3pt", -3), ("1.5em", 30), ("18mu", 20), ("1in", 72.27), (" 1 cm ", 28.4528)] {
                XCTAssertEqual(try self.distance("a\\\\[\(gap)]b\\\\c", in: environment) - normal, points, accuracy: 0.001, gap)
            }
            XCTAssertEqual(try self.distance(#"a\\b\\[9pt]c"#, in: environment), normal, accuracy: 0.001)
            XCTAssertEqual(try self.distance(#"a\\*[2pt]b"#, in: environment) - normal, 2, accuracy: 0.001)
            XCTAssertEqual(try self.distance(#"a\\*b"#, in: environment), normal, accuracy: 0.001)
        }
    }

    func testRowsKeepTheirDistanceWhenWritten() {
        for string in [#"\begin{matrix}a\\[2pt] b\\ c\\[-0.5em] d\end{matrix}"#, #"a\\[1mm] b"#, #"\begin{cases}a\\[3mu] b\end{cases}"#] {
            XCTAssertEqual(self.latex(string), string)
        }
        XCTAssertEqual(self.latex(#"\begin{matrix}a\\*b\end{matrix}"#), #"\begin{matrix}a\\ b\end{matrix}"#)
    }

    func testOtherBracketsBelongToTheNextRow() {
        for string in [#"a\\ [b]"#, #"a\\ [2pt]"#, #"a\\ *b"#] {
            XCTAssertEqual(self.latex(string), string)
        }
        for bracket in ["[b]", "[2]", "[", "[]", "[pt]", "[2ptx]", "[nanpt]"] {
            XCTAssertEqual(self.latex("a\\\\" + bracket), "a\\\\ " + bracket)
        }
    }

    func testLabelDrawsNothing() {
        XCTAssertEqual(self.latex(#"\begin{eqnarray}a&=&b\label{eq:a_1}\\c\end{eqnarray}"#), #"\begin{eqnarray}a&=&b\\ c\end{eqnarray}"#)
        var error: NSError?
        XCTAssertNil(MTMathListBuilder.build(fromString: #"a\label"#, error: &error))
        XCTAssertEqual(error?.code, MTParseErrors.characterNotFound.rawValue)
    }
}
