import XCTest
@testable import ExtendedSwiftMath

/// Tests for `\phantom`, `\mkern` and the double extensible arrows.
final class PhantomAndArrowTests: XCTestCase {

    private func parse(_ latex: String, file: StaticString = #filePath, line: UInt = #line) -> MTMathList? {
        var error: NSError? = nil
        let list = MTMathListBuilder.build(fromString: latex, error: &error)
        XCTAssertNil(error, latex, file: file, line: line)
        return list
    }

    private func display(_ latex: String, font: MTFont? = MTFontManager.fontManager.defaultFont) -> MTMathListDisplay {
        MTTypesetter.createLineForMathList(parse(latex), font: font, style: .display)!
    }

    private func assertRoundTrip(_ latex: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(MTMathListBuilder.mathListToString(parse(latex)), latex, file: file, line: line)
    }

    // MARK: Phantoms

    func testPhantomDimensions() throws {
        let content = display("\\frac{a}{b}")
        let full = display("\\phantom{\\frac{a}{b}}")
        XCTAssertEqual(full.width, content.width, accuracy: 0.01)
        XCTAssertEqual(full.ascent, content.ascent, accuracy: 0.01)
        XCTAssertEqual(full.descent, content.descent, accuracy: 0.01)

        let horizontal = display("\\hphantom{\\frac{a}{b}}")
        XCTAssertEqual(horizontal.width, content.width, accuracy: 0.01)
        XCTAssertEqual(horizontal.ascent, 0)
        XCTAssertEqual(horizontal.descent, 0)

        let vertical = display("\\vphantom{\\frac{a}{b}}")
        XCTAssertEqual(vertical.width, 0)
        XCTAssertEqual(vertical.ascent, content.ascent, accuracy: 0.01)
        XCTAssertEqual(vertical.descent, content.descent, accuracy: 0.01)
    }

    func testPhantomRoundTrip() throws {
        for command in ["phantom", "hphantom", "vphantom"] {
            assertRoundTrip("\\\(command){xy}^{2}")
        }
    }

    // MARK: Spaces

    func testMathKern() throws {
        for (latex, space) in [("\\mkern3.5mu", 3.5), ("\\mkern -1.5 mu", -1.5), ("\\mskip2mu", 2)] {
            let atom = try XCTUnwrap(parse(latex + "x")?.atoms.first as? MTMathSpace, latex)
            XCTAssertEqual(atom.space, CGFloat(space), latex)
        }
        assertRoundTrip("a\\mkern2.0mub")
        for latex in ["\\mkern", "\\mkern x", "\\mkern3", "\\mkern3pt", "\\mkern1.2.3mu"] {
            var error: NSError? = nil
            XCTAssertNil(MTMathListBuilder.build(fromString: latex, error: &error), latex)
            XCTAssertNotNil(error, latex)
        }
    }

    // MARK: Arrows

    private let doubleArrows = ["xrightleftarrows", "xrightleftharpoons", "xrightequilibrium", "xleftequilibrium"]

    func testDoubleArrowRoundTrip() throws {
        for command in doubleArrows {
            assertRoundTrip("A\\\(command)[b]{a}B")
        }
    }

    func testDoubleArrowsInEveryFont() throws {
        for mathFont in MathFont.allCases {
            let font = MTFontManager.fontManager.font(withName: mathFont.rawValue, size: 20)
            for command in doubleArrows {
                let short = display("\\\(command){}", font: font)
                let long = display("\\\(command){\\text{a long label}}", font: font)
                XCTAssertGreaterThan(short.width, 25, "\(mathFont) \(command)")
                XCTAssertGreaterThan(long.width, short.width, "\(mathFont) \(command)")
                // the arrows lie above and below the math axis
                let axis = font!.mathTable!.axisHeight
                XCTAssertGreaterThan(short.ascent, axis, "\(mathFont) \(command)")
                XCTAssertGreaterThan(short.descent, -axis, "\(mathFont) \(command)")
            }
        }
    }

    func testMinimumArrowLength() throws {
        let font = MTFontManager.fontManager.defaultFont
        let list = parse("\\xrightarrow{a}")
        let arrow = try XCTUnwrap(list?.atoms.first as? MTExtensibleArrow)
        arrow.minimumLength = 36
        let display = MTTypesetter.createLineForMathList(list, font: font, style: .display)!
        XCTAssertEqual(display.width, 2 * font!.fontSize, accuracy: 0.1)
    }
}
