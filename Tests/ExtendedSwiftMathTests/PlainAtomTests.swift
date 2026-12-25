import XCTest
@testable import ExtendedSwiftMath

/// An app can build any atom, also one that is incomplete or whose type belongs to another class. That must not crash.
final class PlainAtomTests: XCTestCase {

    /// All but the boundary, which raises an exception when it is added to a list.
    private let types: [MTMathAtomType] = [
        .ordinary, .number, .variable, .largeOperator, .binaryOperator, .unaryOperator, .relation, .open, .close, .fraction,
        .radical, .punctuation, .placeholder, .inner, .underline, .overline, .accent, .overUnder, .cancel, .overlap,
        .extensibleArrow, .phantom, .bond, .space, .style, .color, .textcolor, .colorBox, .table,
    ]

    /// The atoms without any content.
    private var emptyAtoms: [MTMathAtom] {
        [MTFraction(), MTRadical(), MTLargeOperator(value: "", limits: true), MTInner(), MTOverLine(), MTUnderLine(),
         MTAccent(value: ""), MTAccent(value: "\u{0304}"), MTOverUnder(), MTCancel(), MTOverlap(), MTPhantom(),
         MTBond(.single), MTExtensibleArrow(), MTMathSpace(space: 1), MTMathStyle(style: .text), MTMathColor(),
         MTMathTextColor(), MTMathColorbox(), MTMathTable(), MTMathTable(environment: "matrix")]
    }

    private func use(_ atom: MTMathAtom, _ name: String) {
        let list = MTMathList(atoms: [atom])
        XCTAssertNotNil(MTMathList(list), name)
        _ = MTMathListBuilder.mathListToString(list)
        _ = list.description
        XCTAssertNotNil(MTTypesetter.createLineForMathList(list, font: MTFontManager.fontManager.defaultFont, style: .display), name)
        XCTAssertNotNil(MTTypesetter.createLineForMathList(list, font: MTFontManager.fontManager.defaultFont, style: .text, maxWidth: 100), name)
    }

    func testPlainAtomOfEveryType() {
        for type in types {
            self.use(MTMathAtom(type: type, value: ""), "empty \(type)")
            self.use(MTMathAtom(type: type, value: "x"), "\(type)")
        }
    }

    func testEmptyAtomOfEveryClass() {
        for atom in emptyAtoms { self.use(atom, "\(atom.type)") }
    }
}

/// Neighbouring digits become one number only if they look the same.
final class NumberStyleTests: XCTestCase {
    func testNumbersOfDifferentFontStylesStaySeparate() {
        for (latex, expected) in [(#"\mathbf{1}2"#, ["1", "2"]), (#"1\mathbf{23}4"#, ["1", "23", "4"]), ("12", ["12"])] {
            let list = MTMathListBuilder.build(fromString: latex)!.finalized
            XCTAssertEqual(list.atoms.map { $0.nucleus }, expected, latex)
        }
        let list = MTMathListBuilder.build(fromString: #"\mathbf{1}2"#)!
        let display = MTTypesetter.createLineForMathList(list, font: MTFontManager.fontManager.defaultFont, style: .display)!
        let text = display.subDisplays.compactMap { ($0 as? MTCTLineDisplay)?.attributedString?.string }.joined()
        XCTAssertEqual(text, "𝟏2")
    }
}
