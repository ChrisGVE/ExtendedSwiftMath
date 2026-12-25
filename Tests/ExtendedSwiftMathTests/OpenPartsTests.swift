import XCTest
@testable import ExtendedSwiftMath

/// Braces, brackets, `\left` and environments end in the reverse order in which they began, and rows, scripts and
/// commands without an argument between them never end the program.
final class OpenPartsTests: XCTestCase {

    private func latex(_ string: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        var error: NSError?
        let list = MTMathListBuilder.build(fromString: string, error: &error)
        XCTAssertNil(error, string, file: file, line: line)
        return MTMathListBuilder.mathListToString(list)
    }

    private func assertError(_ code: MTParseErrors, _ strings: String..., file: StaticString = #filePath, line: UInt = #line) {
        for string in strings {
            var error: NSError?
            XCTAssertNil(MTMathListBuilder.build(fromString: string, error: &error), string, file: file, line: line)
            XCTAssertEqual(error?.code, code.rawValue, "\(string): \(String(describing: error))", file: file, line: line)
        }
    }

    // MARK: Missing arguments

    func testRowAfterACommandWithoutArgumentStartsANewRow() {
        XCTAssertEqual(latex(#"\begin{matrix}a^\\b\end{matrix}"#), #"\begin{matrix}a^{}\\ b\end{matrix}"#)
        XCTAssertEqual(latex(#"\begin{matrix}\frac\\b\end{matrix}"#), #"\begin{matrix}\frac{}{}\\ b\end{matrix}"#)
        XCTAssertEqual(latex(#"a_\cr b"#), #"a_{}\\ b"#)
        XCTAssertEqual(latex(#"\\\sqrt[]\\]"#), #"\\ \sqrt[]{}\\ ]"#)
    }

    func testCommandThatEndsAPartIsNotAnArgument() {
        XCTAssertEqual(latex(#"\left(x^\right)+y"#), #"\left( x^{}\right) +y"#)
        XCTAssertEqual(latex(#"\begin{matrix}a^\end{matrix}+b"#), #"\begin{matrix}a^{}\end{matrix}+b"#)
        XCTAssertEqual(latex(#"x^\over b"#), #"\frac{x^{}}{b}"#)
    }

    func testBracketOfCfracAtTheEnd() {
        assertError(.characterNotFound, #"\cfrac["#)
    }

    // MARK: Rows inside other parts

    /// `\substack` has rows of its own, also in a cell.
    func testRowsInBracesInsideAnEnvironment() {
        XCTAssertEqual(latex(#"\begin{matrix}a\\\sum_{\substack{i\\j}}x&1\end{matrix}"#),
                       #"\begin{matrix}a\\ \sum _{i\\ j}x&1\end{matrix}"#)
        XCTAssertEqual(latex(#"\begin{matrix}{a\\b}&c\end{matrix}"#), #"\begin{matrix}a\\ b&c\end{matrix}"#)
    }

    func testRowsInBracesAfterARow() {
        let rows = #"a\\\sqrt[{c\\d}]{x}"#
        XCTAssertEqual(latex(#"\begin{matrix}"# + rows + #"\end{matrix}"#), #"\begin{matrix}a\\ \sqrt[c\\ d]{x}\end{matrix}"#)
        XCTAssertEqual(latex(rows), #"a\\ \sqrt[c\\ d]{x}"#)
    }

    func testRowsEndAtTheRightDelimiter() {
        XCTAssertEqual(latex(#"\left(a\\b\right)c"#), #"\left( a\\ b\right) c"#)
        XCTAssertEqual(latex(#"\left(a\\\left[b\right]\right)c"#), #"\left( a\\ \left[ b\right] \right) c"#)
        XCTAssertEqual(latex(#"a\\\left(b\right)c"#), #"a\\ \left( b\right) c"#)
    }

    /// `\over` divides only the cell that it is in.
    func testFractionInRowsWithoutEnvironment() {
        XCTAssertEqual(latex(#"\sum_{\substack{i\over 2\\j}}x"#), #"\sum _{\frac{i}{2}\\ j}x"#)
        XCTAssertEqual(latex(#"{a\over b&c\over d\\e\over f}g"#), #"\frac{a}{b}&\frac{c}{d}\\ \frac{e}{f}g"#)
        XCTAssertEqual(latex(#"a\over b\\[2pt]c"#), #"\frac{a}{b}\\[2pt] c"#)
        XCTAssertEqual(latex(#"\left(a\over b\cr c\right)d"#), #"\left( \frac{a}{b}\\ c\right) d"#)
        XCTAssertEqual(latex(#"\left(a\over b\right)\\c"#), #"\left( \frac{a}{b}\right) \\ c"#)
        XCTAssertEqual(latex(#"\begin{matrix}{a\over b\\c}&d\over e\\f\end{matrix}"#), #"\begin{matrix}\frac{a}{b}\\ c&\frac{d}{e}\\ f\end{matrix}"#)
        assertError(.mismatchBraces, #"\sqrt[a\over b\\c]{x}"#, #"\sqrt[a\over b&c]{x}"#)
    }

    // MARK: Parts that do not end

    func testOpenBrace() {
        assertError(.mismatchBraces, #"\left({\right)"#, #"\left({a\\b\right)"#, #"\begin{matrix}\left(\sqrt{\right)}\end{matrix}"#,
                    #"\begin{matrix}{a\end{matrix}"#, #"\begin{matrix}{a\\b\end{matrix}"#)
    }

    func testOpenBraceAfterARowOrCell() {
        assertError(.mismatchBraces, #"{a\\b"#, #"\frac{a\\b"#, "x^{a&b", #"\text{a\\b"#, #"\sqrt[{a\\b"#, #"{a\over b\\c"#, "{a&{b&c}")
    }

    func testOpenBracket() {
        assertError(.mismatchBraces, #"\left(\sqrt[3\right)"#, #"\begin{matrix}\sqrt[3\end{matrix}"#)
    }

    func testOpenEnvironment() {
        assertError(.missingEnd, #"\left(\begin{matrix}a\right)"#)
    }

    func testOpenLeft() {
        assertError(.missingRight, #"\begin{matrix}\left(a\end{matrix}"#, #"\begin{matrix}\left(a&b\right)\end{matrix}"#)
        assertError(.mismatchBraces, #"{a\\\left(b}"#)
    }

    func testBraceThatWasNotOpened() {
        assertError(.mismatchBraces, #"a\\b}"#, #"a\\b}c"#, #"\left(a\\b}\right)"#)
    }

    // MARK: Random input

    /// Returns the same numbers in each run.
    private struct Generator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var value = state
            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }
    }

    func testRandomInputGivesAFormulaOrAnError() {
        let parts = [#"\\"#, "&", "^", "_", "{", "}", "[", "]", "a", #"\sqrt"#, #"\frac"#, #"\cfrac["#, #"\over "#,
                     #"\color{red}"#, #"\hat"#, #"\left("#, #"\right)"#, #"\begin{matrix}"#, #"\end{matrix}"#]
        var generator = Generator(state: 28)
        for _ in 0 ..< 6_000 {
            let string = (0 ..< Int.random(in: 1 ... 10, using: &generator))
                .map { _ in parts.randomElement(using: &generator)! }.joined()
            var error: NSError?
            let list = MTMathListBuilder.build(fromString: string, error: &error)
            XCTAssertEqual(list == nil, error != nil, string)
        }
    }
}
