import XCTest
@testable import ExtendedSwiftMath

/// The `eqnarray` environment of LaTeX.
final class EqnarrayTests: XCTestCase {

    private func table(_ latex: String) throws -> MTMathTable {
        var error: NSError?
        let list = MTMathListBuilder.build(fromString: latex, error: &error)
        XCTAssertNil(error, latex)
        let atom = try XCTUnwrap(list?.atoms.first, latex)
        return try XCTUnwrap(atom as? MTMathTable ?? (atom as? MTInner)?.innerList?.atoms.last as? MTMathTable, latex)
    }

    func testColumnsAndRoundTrip() throws {
        for name in ["eqnarray", "eqnarray*"] {
            let latex = "\\begin{\(name)}a&=&b+c\\\\ &\\leq &-d\\end{\(name)}"
            let table = try self.table(latex)
            XCTAssertEqual(table.numRows, 2)
            XCTAssertEqual(table.numColumns, 3)
            XCTAssertEqual((0..<3).map { table.get(alignmentForColumn: $0) }, [.right, .center, .left])
            XCTAssertEqual(table.interColumnSpacing, 18)
            XCTAssertEqual(MTMathListBuilder.mathListToString(MTMathList(atoms: [table])), latex)
        }
    }

    /// LaTeX accepts rows with fewer columns, but not with more.
    func testNumberOfColumns() throws {
        XCTAssertEqual(try self.table(#"\begin{eqnarray}a+b\\c\end{eqnarray}"#).numColumns, 1)
        XCTAssertEqual(try self.table(#"\begin{eqnarray}a&=&b\\c\end{eqnarray}"#).numColumns, 3)
        var error: NSError?
        XCTAssertNil(MTMathListBuilder.build(fromString: #"\begin{eqnarray*}a&=&b&c\end{eqnarray*}"#, error: &error))
        XCTAssertEqual(error?.code, MTParseErrors.invalidNumColumns.rawValue)
        XCTAssertEqual(error?.localizedDescription, "eqnarray* environment can have at most 3 columns")
    }

    /// Equations have no numbers here, so there is nothing to suppress.
    func testNonumber() throws {
        let table = try self.table(#"\begin{eqnarray}a&=&b\nonumber\\c&=&d^2\notag\end{eqnarray}"#)
        XCTAssertEqual(table.cells.map { $0[2].atoms.map { $0.nucleus }.joined() }, ["b", "d"])
        XCTAssertEqual(MTMathListBuilder.build(fromString: #"x\nonumber^2"#)?.atoms.first?.superScript?.atoms.count, 1)
    }

    /// `\lefteqn` puts a long left side over the columns after it, in display style.
    func testLefteqn() throws {
        let cell = try self.table(#"\begin{eqnarray*}\lefteqn{a+b+c+d}\\&=&e\end{eqnarray*}"#).cells[0][0]
        let overlap = try XCTUnwrap(cell.atoms.first as? MTOverlap)
        XCTAssertEqual(overlap.overlapType, .right)
        XCTAssertEqual((overlap.innerList?.atoms.first as? MTMathStyle)?.style, .display)
        XCTAssertEqual(overlap.innerList?.atoms.count, 8)
    }

    func testLayout() throws {
        let font = MTFontManager.fontManager.defaultFont
        func columns(_ latex: String) throws -> [[CGFloat]] {
            let line = try XCTUnwrap(MTTypesetter.createLineForMathList(MTMathListBuilder.build(fromString: latex), font: font, style: .display))
            let table = try XCTUnwrap(line.subDisplays.first as? MTMathListDisplay)
            return table.subDisplays.compactMap { ($0 as? MTMathListDisplay)?.subDisplays.map { $0.position.x } }
        }
        let rows = try columns(#"\begin{eqnarray}a&=&b\\&=&c+d\end{eqnarray}"#)
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0][1], rows[1][1], accuracy: 0.01, "The relations are below each other")
        XCTAssertEqual(rows[0][2], rows[1][2], accuracy: 0.01, "The right sides start below each other")
    }
}
