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

    // MARK: Commands of siunitx and mhchem

    /// The characters in a display and in everything inside it, with `|` for each line break.
    private func textWithBreaks(_ display: MTDisplay) -> String {
        switch display {
        case let list as MTMathListDisplay:
            return lines(in: list).map { $0.displays.map(textWithBreaks).joined() }.joined(separator: "|")
        case let fraction as MTFractionDisplay:
            return "[" + textWithBreaks(fraction.numerator!) + "/" + textWithBreaks(fraction.denominator!) + "]"
        case let radical as MTRadicalDisplay: return "√" + textWithBreaks(radical.radicand!)
        default: return Self.text(display)
        }
    }

    /// Checks that a line can break between the pieces, and nowhere else, whatever the maximum width is. All atoms of
    /// the formula have to be in a group.
    private func assertPieces(_ latex: String, _ pieces: [String], file: StaticString = #filePath, line: UInt = #line) throws {
        let list = try parse(latex, file: file, line: line)
        let natural = display(list)
        XCTAssertEqual(lines(in: display(list, natural.width)).count, 1, "\(latex) at its own width", file: file, line: line)
        for width in stride(from: CGFloat(1), to: natural.width + 4, by: 4) {
            var rest = pieces[...]
            for part in lines(in: display(list, width)) {
                let message = "\(latex) at \(width): \(part.text)"
                XCTAssertLessThanOrEqual(part.start, 0.01, message, file: file, line: line)
                var count = 1
                while count < rest.count && rest.prefix(count).joined() != part.text { count += 1 }
                XCTAssertEqual(part.text, rest.prefix(count).joined(), message, file: file, line: line)
                if width == 1 { XCTAssertEqual(count, 1, message, file: file, line: line) }
                if count > 1 { XCTAssertLessThanOrEqual(part.width, width + 0.01, message, file: file, line: line) }
                rest = rest.dropFirst(count)
            }
            XCTAssertEqual(rest, [], "\(latex) at \(width)", file: file, line: line)
        }
        try self.assertLinesAreGroups(latex, file: file, line: line)
    }

    /// Checks that each line in the smallest width looks like a group that is typeset alone.
    private func assertLinesAreGroups(_ latex: String, file: StaticString, line: UInt) throws {
        let list = try parse(latex, file: file, line: line)
        var groups = [[MTMathAtom]]()
        for atom in list.atoms {
            XCTAssertNotNil(atom.lineGroup, latex, file: file, line: line)
            if let last = groups.last?.last, last.lineGroup === atom.lineGroup { groups[groups.count - 1].append(atom) } else { groups.append([atom]) }
        }
        func shape(_ line: Line) -> [String] {
            line.displays.map {
                String(format: "%.2f %.2f %.2f ", $0.position.x, $0.position.y - line.displays[0].position.y, $0.width) + Self.text($0)
            }
        }
        let parts = lines(in: display(list, 1))
        XCTAssertEqual(parts.map(shape), groups.map { shape(lines(in: display(MTMathList(atoms: $0)))[0]) }, latex, file: file, line: line)
    }

    func testNumbersAndQuantitiesStayTogether() throws {
        let cases = [
            (#"\num{12345.678}"#, "12345.678"),
            (#"\num{1.2e3}"#, "1.2×103"),
            (#"\num{<5}"#, "<5"),
            (#"\num{-5.5(2)}"#, "−5.5(2)"),
            (#"\num[uncertainty-mode=separate]{1.2(3)e4}"#, "(1.2±0.3)×104"),
            (#"\num[parse-numbers=false]{5+6}"#, "5+6"),
            (#"\qty{12}{km}"#, "12km"),
            (#"\qty{12}{\kilo\metre\per\second}"#, "12kms−1"),
            (#"\qty{12345.678}{\kilo\metre\squared}"#, "12345.678km2"),
            (#"\qty[per-mode=symbol]{5}{\metre\per\second}"#, "5m/s"),
            (#"\qty[per-mode=fraction]{5}{\metre\per\second}"#, "5[m/s]"),
            (#"\qty[per-mode=symbol]{5}{\per\second}"#, "5/s"),
            (#"\qty[display-per-mode=fraction]{5}{\metre\per\second}"#, "5[m/s]"),
            (#"\textstyle\qty[display-per-mode=fraction]{5}{\metre\per\second}"#, "5ms−1"),
            (#"\qty[separate-uncertainty-units=repeat,uncertainty-mode=separate]{5(1)}{\metre}"#, "5m±1m"),
            (#"\qty[parse-numbers=false]{5+6}{m}"#, "5+6m"),
            (#"\unit{\metre\second}"#, "ms"),
            (#"\unit[per-mode=symbol]{\metre\per\second}"#, "m/s"),
            (#"\unit{kg.m/s^2}"#, "kgm/s2"),
            (#"\ang{1;2;3}"#, "1°2′3′′"),
            (#"\ang[angle-separator=\ ]{1;2;3}"#, "1° 2′ 3′′"),
            (#"\ang{12.3}"#, "12.3°"),
            (#"\duration{1;2;3}"#, "1h 2min 3s"),
            (#"\complexnum{1+2i}"#, "1+2i"),
            (#"\complexnum{1:30}"#, "1∠30°"),
            (#"\complexqty{1+2i}{m}"#, "(1+2i)m"),
            (#"\SI{5}[\$]{m}"#, "$5m"),
        ]
        for (latex, text) in cases {
            if latex.hasPrefix(#"\textstyle"#) {
                XCTAssertEqual(textWithBreaks(display(try parse(latex), 1)), text, latex)
            } else {
                try assertPieces(latex, [text])
            }
        }
    }

    func testListsBreakAfterSeparators() throws {
        try assertPieces(#"\numlist{1;22;333}"#, ["1, ", "22 and ", "333"])
        try assertPieces(#"\numrange{1}{22}"#, ["1 to ", "22"])
        try assertPieces(#"\numproduct{1x22x333}"#, ["1×", "22×", "333"])
        try assertPieces(#"\numproduct[product-mode=phrase]{1x22}"#, ["1 by ", "22"])
        try assertPieces(#"\qtylist{1;22;333}{m}"#, ["1m, ", "22m and ", "333m"])
        try assertPieces(#"\qtyrange{1}{22}{m}"#, ["1m to ", "22m"])
        try assertPieces(#"\qtyproduct{1x22x333}{m}"#, ["1m×", "22m×", "333m"])
        // What stands before or after all items belongs to the first or the last one
        try assertPieces(#"\qtylist[list-units=single]{1;22;333}{m}"#, ["1, ", "22 and ", "333m"])
        try assertPieces(#"\qtylist[list-units=bracket]{1;22;333}{m}"#, ["(1, ", "22 and ", "333)m"])
        try assertPieces(#"\numlist[list-exponents=combine]{1e3;22e3}"#, ["1 and ", "22×103"])
        try assertPieces(#"\numlist[list-exponents=combine-bracket]{1e3;22e3}"#, ["(1 and ", "22)×103"])
        try assertPieces(#"\qtyproduct[product-units=power]{1x22}{\metre}"#, ["1×", "22m2"])
        try assertPieces(#"\qtyproduct[product-units=bracket-power]{1x22}{\metre}"#, ["(1×", "22)m2"])
        try assertPieces(#"\qtyrange[range-open-phrase={from }]{1}{22}{m}"#, ["from 1m to ", "22m"])
        try assertPieces(#"\qtylist[list-independent-prefix,prefix-mode=combine-exponent]{1e3;22e6}{\metre}"#, ["1km and ", "22Mm"])
        try assertPieces(#"\qtylist[parse-numbers=false]{1;22}{m}"#, ["1m and ", "22m"])
        try assertPieces(#"\numlist{1}"#, ["1"])
    }

    func testAllowQuantityBreaks() throws {
        try assertPieces(#"\qty[allow-quantity-breaks]{12}{km}"#, ["12", "km"])
        try assertPieces(#"\qty[allow-quantity-breaks=true]{1.2e3}{\metre\second}"#, ["1.2×103", "ms"])
        try assertPieces(#"\qty[allow-number-unit-breaks]{12}{km}"#, ["12", "km"])
        try assertPieces(#"\sisetup{allow-quantity-breaks}\qty{12}{km}"#, ["12", "km"])
        try assertPieces(#"\sisetup{allow-quantity-breaks}\qty[allow-quantity-breaks=false]{12}{km}"#, ["12km"])
        try assertPieces(#"\DeclareSIUnit[allow-quantity-breaks]\foo{fo}\qty{12}{\foo}\qty{34}{m}"#, ["12", "fo", "34m"])
        try assertPieces(#"\qty[allow-quantity-breaks,display-per-mode=fraction]{5}{\metre\per\second}"#, ["5", "[m/s]"])
        // The number is a part of the unit, and with several units each number stays behind the unit in front of it
        try assertPieces(#"\qty[allow-quantity-breaks,per-mode=symbol]{5}{\per\second}"#, ["5/s"])
        try assertPieces(#"\ang[allow-quantity-breaks]{1;2;3}"#, ["1", "°2", "′3", "′′"])
        try assertPieces(#"\complexqty[allow-quantity-breaks]{1:30}{m}"#, ["1∠30°", "m"])
        try assertPieces(#"\SI[allow-quantity-breaks]{5}[\$]{m}"#, ["$5", "m"])
        try assertPieces(#"\qtylist[allow-quantity-breaks]{1;2}{m}"#, ["1", "m and ", "2", "m"])
        try assertPieces(#"\qty[allow-quantity-breaks,separate-uncertainty-units=repeat,uncertainty-mode=separate]{5(1)}{\metre}"#, ["5", "m±1", "m"])
        // Numbers have no such places
        try assertPieces(#"\num[allow-quantity-breaks,allow-uncertainty-breaks,uncertainty-mode=separate]{1.2(3)}"#, ["1.2±0.3"])
    }

    /// Checks that a quantity stays on one line inside many formulas, and that nothing is lost.
    private func assertStaysTogetherInFormulas(_ quantity: String, _ text: String) throws {
        let formulas = ["x=%", "%=x", "abc%def", "x^2%y_2", #"a\quad %\quad b"#, #"\text{The value is } % \text{ and more text}"#,
                        "a, %, b", "1%2", "%^2+1", "%_a^b", "%^2^3", "a+(%)^2+b", #"\color{#ff0000}{a+%+b}"#, #"\textcolor{#ff0000}{a+%+b}"#, #"\colorbox{#ff0000}{a+%}"#,
                        #"\left(a+%+b\right)"#, #"\left(a+b\middle|%+c\right)"#, #"\frac{a+%}{%}+b"#, #"\sqrt{%}+c"#, "a^{%}+b", "{%}+{%}",
                        #"\begin{matrix}a & % \\ % & b\end{matrix}+c"#, #"\mathbf{%}+c"#, #"\boldsymbol{%}+c"#]
        for formula in formulas {
            let latex = formula.replacingOccurrences(of: "%", with: quantity)
            let list = try parse(latex)
            let bold = formula.contains(#"\mathbf"#) || formula.contains(#"\boldsymbol"#)
            let whole = textWithBreaks(display(list))
            let expected = bold ? String(whole.prefix(while: { $0 != "+" })) : text
            let count = whole.components(separatedBy: expected).count
            XCTAssertGreaterThan(count, 1, latex)
            for width in stride(from: CGFloat(1), to: display(list).width + 16, by: 16) {
                let result = textWithBreaks(display(list, width))
                XCTAssertEqual(result.components(separatedBy: expected).count, count, "\(latex) at \(width): \(result)")
                // The size of a delimiter, and with it its kind, depends on the number of lines
                let ignored: Set<Character> = ["|", "∑"]
                XCTAssertEqual(result.filter { !ignored.contains($0) }, whole.filter { !ignored.contains($0) }, "\(latex) at \(width)")
            }
        }
    }

    func testQuantityInFormula() throws {
        try assertStaysTogetherInFormulas(#"\qty{12.3}{\kilo\metre\per\second}"#, "12.3kms−1")
        try assertStaysTogetherInFormulas(#"\num{1.2e3}"#, "1.2×103")
        try assertStaysTogetherInFormulas(#"\qty[per-mode=fraction]{5}{\metre\per\second}"#, "5[m/s]")
    }

    func testQuantitiesNextToEachOther() throws {
        try assertPieces(#"\qty{1}{km}\qty{22}{m}\num{3}\num{4}"#, ["1km", "22m", "3", "4"])
    }

    func testPhysicalUnits() throws {
        for (latex, pieces) in [
            (#"\pu{12 km}"#, ["12 km"]),
            (#"\pu{12345.678 kg}"#, ["12345.678 kg"]),
            (#"\pu{1.2e3 kJ//mol}"#, ["1.2⋅103 [kJ/mol]"]),
            (#"\pu{1.2+-0.3 m s-1}"#, ["1.2±0.3 ms−1"]),
            (#"\pu{1//2 m}"#, ["[1/2m]"]),
            (#"\pu{(1.2+-0.3) m}"#, ["(1.2±0.3) m"]),
            (#"\pu{5 J/mol K}"#, ["5 J/molK"]),
            // An operator after the units starts another quantity
            (#"\pu{1 km = 1000 m}"#, ["1 km=", "1000 m"]),
            (#"\pu{1 m = 100 cm = 1000 mm}"#, ["1 m=", "100 cm=", "1000 mm"]),
            (#"\pu{= 5 m}"#, ["=5 m"]),
            (#"\pu{5 m +-}"#, ["5 m±"]),
            (#"\pu{5 m = -3 m}"#, ["5 m=", "−3 m"]),
        ] { try assertPieces(latex, pieces) }
        // Without the second quantity, the sign would not be an operator
        XCTAssertEqual(textWithBreaks(display(try parse(#"\pu{5 m +- 1 m}"#), 1)), "5 m±|1 m")
    }

    func testPhysicalUnitsInFormula() throws {
        try assertStaysTogetherInFormulas(#"\pu{1.2e3 kJ//mol}"#, "1.2⋅103 [kJ/mol]")
        try assertPieces(#"\pu{5 s}\pu{6 s}\num{7}"#, ["5 s", "6 s", "7"])
    }

    func testChemicalFormulasBreakAsBefore() throws {
        let list = try parse(#"\ce{Zn^2+ + 2OH- -> A + B + C}"#)
        XCTAssertTrue(list.atoms.allSatisfy { $0.lineGroup == nil })
        let nested = try parse(#"\ce{A ->[\pu{25 °C}] B + $\num{12}$ C}"#)
        XCTAssertEqual(nested.atoms.filter { $0.lineGroup != nil }.map(\.nucleus), ["1", "2"])
    }

    // MARK: Found by the review

    func testInvisibleAtomsAfterWideGroupDoNotAddLines() throws {
        let expected = lines(in: display(try parse(#"\qty{1234567.8901}{\kilo\metre}+x"#), 100))
        XCTAssertEqual(expected.count, 2)
        for between in ["{}", #"\quad{}"#, "{}{}", #"{}\quad"#, #"\textstyle{}"#] {
            let lines = self.lines(in: display(try parse(#"\qty{1234567.8901}{\kilo\metre}"# + between + "+x"), 100))
            let last = try XCTUnwrap(lines.last, between)
            XCTAssertEqual(last.text, "+𝑥", between)
            XCTAssertEqual(last.displays[0].position.y, expected[1].displays[0].position.y, accuracy: 0.01, between)
        }
    }

    func testSecondScriptStaysWithQuantity() throws {
        try assertPieces(#"\qty{5}{m^2}^3"#, ["5m23"])
        try assertPieces(#"\qty[display-per-mode=power, inline-per-mode=symbol]{5}{\metre\per\second}^2"#, ["5ms−12"])
    }
}
