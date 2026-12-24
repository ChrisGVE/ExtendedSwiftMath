import XCTest
@testable import ExtendedSwiftMath

/// Parts of a formula that a line break cannot split.
final class LineGroupTests: XCTestCase {

    private let font = MTFontManager.fontManager.defaultFont!

    // MARK: Lines

    private struct Line {
        var displays: [MTDisplay]
        var text: String { displays.map(LineGroupTests.text).joined() }
        var width: CGFloat { displays.map { $0.position.x + $0.width }.max() ?? 0 }
        var start: CGFloat { displays.first?.position.x ?? 0 }
    }

    /// The characters in a display and in everything inside it.
    private static func text(_ display: MTDisplay) -> String {
        switch display {
        case let line as MTCTLineDisplay: return line.attributedString?.string ?? ""
        case let list as MTMathListDisplay: return list.subDisplays.map(text).joined()
        case let fraction as MTFractionDisplay: return "[" + text(fraction.numerator!) + "/" + text(fraction.denominator!) + "]"
        case let radical as MTRadicalDisplay: return "√" + text(radical.radicand!)
        case is MTGlyphDisplay: return "∑"
        default: return ""
        }
    }

    private func display(_ list: MTMathList, _ width: CGFloat = 0) -> MTMathListDisplay {
        MTTypesetter.createLineForMathList(list, font: font, style: .display, maxWidth: width)!
    }

    /// The lines of a display. Except for scripts, everything on a line is at the same height.
    private func lines(in display: MTMathListDisplay) -> [Line] {
        var lines = [Line](), height = CGFloat.nan
        for part in display.subDisplays {
            if (part as? MTMathListDisplay).map({ $0.type != .regular }) != true && part.position.y != height {
                height = part.position.y
                lines.append(Line(displays: []))
            }
            lines[lines.count - 1].displays.append(part)
        }
        return lines
    }

    private func parse(_ latex: String, file: StaticString = #filePath, line: UInt = #line) throws -> MTMathList {
        var error: NSError?
        let list = MTMathListBuilder.build(fromString: latex, error: &error)
        XCTAssertNil(error, latex, file: file, line: line)
        return try XCTUnwrap(list, latex, file: file, line: line)
    }

    /// Everything about the displays that can be seen.
    private func layout(_ display: MTDisplay) -> [String] {
        func round(_ value: CGFloat) -> String { String(format: "%.3f", Double(value)) }
        let own = "\(type(of: display)) \(round(display.position.x)) \(round(display.position.y)) \(round(display.width)) \(Self.text(display))"
        return [own] + ((display as? MTMathListDisplay)?.subDisplays.flatMap(layout) ?? [])
    }

    // MARK: Atoms that are marked by hand

    /// A formula with the atoms of the ranges in one group each.
    private func marked(_ latex: String, _ ranges: Range<Int>...) throws -> MTMathList {
        let list = try parse(latex)
        for range in ranges { Array(list.atoms[range]).setLineGroup(MTLineGroup()) }
        return list
    }

    func testGroupIsNotSplitAtAnyWidth() throws {
        // The group is 12+3x^2 with a fraction
        let list = try marked(#"a+b=12+3x^2\frac{4}{5}-c-d"#, 4 ..< 10)
        let alone = display(MTMathList(atoms: Array(list.atoms[4 ..< 10])))
        XCTAssertGreaterThan(lines(in: display(list, 60)).count, 2)
        for width in stride(from: CGFloat(2), to: 300, by: 3) {
            let line = try XCTUnwrap(lines(in: display(list, width)).first { $0.text.contains("12+3𝑥2[4/5]") }, "\(width)")
            XCTAssertTrue(line.width <= max(width, alone.width) * 1.2, "\(width)")
        }
        let natural = display(list).width
        XCTAssertEqual(lines(in: display(list, natural)).count, 1)
    }

    func testBreakInFrontOfGroup() throws {
        let list = try marked("a=12+34", 2 ..< 7)
        let alone = display(MTMathList(atoms: Array(list.atoms[2 ..< 7])))
        let lines = self.lines(in: display(list, alone.width + 1))
        XCTAssertEqual(lines.map(\.text), ["𝑎=", "12+34"])
        // The space around the relation ends with the line
        XCTAssertEqual(lines[1].start, 0)
        XCTAssertEqual(lines[1].width, alone.width, accuracy: 0.01)
    }

    func testGroupsNextToEachOther() throws {
        let list = try marked("123456", 0 ..< 3, 3 ..< 6)
        XCTAssertEqual(list.finalized.atoms.map(\.nucleus), ["123", "456"])
        let natural = display(list).width
        XCTAssertEqual(lines(in: display(list, natural)).map(\.text), ["123456"])
        for width in stride(from: CGFloat(1), to: natural - 1, by: 3) {
            XCTAssertEqual(lines(in: display(list, width)).map(\.text), ["123", "456"], "\(width)")
        }
    }

    func testBreakDirectlyAfterGroup() throws {
        // The first check is in front of a character, and the second one in front of a fraction
        for (latex, text) in [("1234+xyz", "1234"), (#"1234\frac{567}{8}"#, "1234"), (#"1234\quad\frac{567}{8}"#, "1234")] {
            let list = try marked(latex, 0 ..< 4)
            let alone = display(MTMathList(atoms: Array(list.atoms[0 ..< 4])))
            let lines = self.lines(in: display(list, alone.width + 2))
            XCTAssertEqual(lines.first?.text, text, latex)
            XCTAssertGreaterThan(lines.count, 1, latex)
        }
        // What stands before a fraction counts, also if a group has ended the text
        let list = try marked(#"1234+\frac{567}{8}"#, 0 ..< 4)
        let natural = display(list).width
        XCTAssertEqual(lines(in: display(list, natural)).count, 1)
        XCTAssertEqual(lines(in: display(list, natural - 5)).map(\.text), ["1234+", "[567/8]"])
    }

    func testGroupWiderThanLine() throws {
        for (after, text) in [("+x", ["+𝑥"]), (#"\sum"#, ["∑"]), (#"\frac{1}{2}"#, ["[1/2]"]), (#"\quad y"#, ["𝑦"]), (#"\sqrt{2}"#, ["√2"]),
                              ("{}", []), (#"\quad"#, [])] {
            let list = try marked("x=1234567890" + after, 2 ..< 12)
            let alone = display(MTMathList(atoms: Array(list.atoms[2 ..< 12])))
            let result = display(list, alone.width - 5)
            XCTAssertEqual(lines(in: result).map(\.text), ["𝑥=", "1234567890"] + text, after)
            XCTAssertEqual(result.width, alone.width, accuracy: 0.01, after)
            XCTAssertEqual(lines(in: result).last?.start ?? 0, 0, after)
        }
    }

    func testLookAheadIgnoresPlacesInsideGroup() throws {
        // Without the group, the place after the relation would be better than the one in front of the bracket. The script
        // keeps the bracket from being moved to the next line afterwards.
        let words = String(repeating: "w", count: 20), letters = String(repeating: "𝑤", count: 20)
        let latex = words + "(^21=2"
        let width = display(try parse(words)).width + 1
        XCTAssertEqual(lines(in: display(try parse(latex), width)).first?.text, letters + "(")
        XCTAssertEqual(lines(in: display(try marked(latex, 21 ..< 24), width)).map(\.text), [letters, "(21=2"])
    }

    func testGroupInsideOtherAtoms() throws {
        for around in [#"\color{#ff0000}{y+12+34+z}"#, #"\colorbox{#ff0000}{y+12+34+z}"#, #"\left(y+12+34+z\right)"#] {
            let list = try parse(around)
            let inner = try XCTUnwrap((list.atoms[0] as? MTMathColor)?.innerList ?? (list.atoms[0] as? MTMathColorbox)?.innerList
                ?? (list.atoms[0] as? MTInner)?.innerList)
            Array(inner.atoms[2 ..< 7]).setLineGroup(MTLineGroup())
            for width in stride(from: CGFloat(2), to: 160, by: 4) {
                let nested = display(list, width).subDisplays[0]
                let content = try XCTUnwrap(nested as? MTMathListDisplay)
                let parts = content.subDisplays.compactMap { $0 as? MTMathListDisplay }.first ?? content
                XCTAssertTrue(lines(in: parts).contains { $0.text.contains("12+34") }, "\(around) \(width)")
            }
        }
    }

    func testMarkDoesNotChangeFormulaWithoutWidth() throws {
        for latex in ["a+b=12+3x^2-c", #"1234\frac{5}{6}7\text{ab c}"#, "12^23456", #"12\hat{x}3\quad 45"#] {
            let plain = try parse(latex), list = try marked(latex, 1 ..< 3, 3 ..< 5)
            XCTAssertEqual(layout(display(plain)), layout(display(list)), latex)
            XCTAssertEqual(MTMathListBuilder.mathListToString(plain), MTMathListBuilder.mathListToString(list))
        }
    }

    func testCopiesKeepGroup() throws {
        for latex in ["a", "1", #"\frac{1}{2}"#, #"\sqrt{2}"#, #"\quad"#, #"\sum"#, #"\hat{x}"#, #"\left(x\right)"#, #"\displaystyle"#,
                      #"\begin{matrix}a\end{matrix}"#, #"\color{#ff0000}{x}"#, #"\cancel{x}"#, #"\overset{a}{b}"#, #"\phantom{x}"#] {
            let atom = try XCTUnwrap(parse(latex).atoms.first)
            atom.lineGroup = MTLineGroup()
            XCTAssertTrue(atom.copy().lineGroup === atom.lineGroup, latex)
            XCTAssertTrue(atom.finalized.lineGroup === atom.lineGroup, latex)
        }
    }

    func testChoiceKeepsGroupsOfItsAtoms() throws {
        func atoms(_ text: String) -> [MTMathAtom] { text.map { MTMathAtom(type: .number, value: String($0)) } }
        let group = MTLineGroup()
        let choice = MTStyleChoice(display: atoms("12"), inline: atoms("34"))
        choice.lineGroup = group
        choice.superScript = MTMathList(atoms: atoms("5"))
        for isDisplay in [true, false] {
            let list = MTMathList(atoms: [choice.copy()])
            list.resolveChoices(isDisplay: isDisplay)
            XCTAssertEqual(list.atoms.count, 2)
            XCTAssertTrue(list.atoms.allSatisfy { $0.lineGroup === group })
        }
    }
}
