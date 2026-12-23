import XCTest
@testable import ExtendedSwiftMath

/// Long and deeply nested input of the `siunitx` package: it must neither use up the stack nor take a time that grows
/// much faster than the input.
final class SiunitxLimitsTests: XCTestCase {

    /// Runs `body` on a thread with the stack of a secondary thread, and waits for it.
    private func onSmallStack(_ body: @escaping () -> Void) {
        let done = DispatchSemaphore(value: 0)
        let thread = Thread {
            autoreleasepool { body() }
            done.signal()
        }
        thread.stackSize = 512 * 1024
        thread.start()
        done.wait()
    }

    private func build(_ formula: String, with package: MTPackage = .siunitx) -> (list: MTMathList?, error: String?) {
        let tables = MTCommandTables(packages: [package], added: MTCommandTables.AddedSymbols())
        var builder = MTMathListBuilder(string: formula, tables: tables)
        let list = builder.build()
        return (list, builder.error?.localizedDescription)
    }

    // MARK: - Nesting

    /// Every place where the package reads LaTeX. The content between the last two parts is nested.
    private static let places: [(start: String, open: String, center: String, close: String, end: String)] = [
        (#"\unit{x"#, "{", #"\metre"#, "}", "}"),
        (#"\unit{"#, #"\text{"#, #"a \metre"#, "}", "}"),
        (#"\unit{"#, #"\text{\ensuremath{"#, #"\metre"#, "}}", "}"),
        (#"\unit{x"#, "{", "m", "}", "}"),
        (#"\unit{m^"#, "{", #"\alpha"#, "}", "}"),
        (#"\unit{\metre\of{"#, #"\text{"#, "a", "}", "}}"),
        (#"\unit{\metre\tothe{"#, "{", #"\alpha"#, "}", "}}"),
        (#"\qty{1}{x"#, "{", #"\metre"#, "}", "}"),
        (#"\num{"#, "{", "1", "}", "}"),
        (#"\num[parse-numbers=false]{"#, #"\text{\ensuremath{"#, "1", "}}", "}"),
        (#"\sisetup{parse-numbers=false}"#, #"\num{"#, "1", "}", ""),
        (#"\sisetup{parse-numbers=false}"#, #"\qty{"#, "1", "}{m}", ""),
        (#"\num[exponent-product="#, #"\text{"#, "x", "}", "]{1e2}"),
        (#"\num[exponent-product="#, "{", "x", "}", "]{1e2}"),
        (#"\numlist[list-separator="#, #"\text{"#, "x", "}", "]{1;2;3}"),
        (#"\qtyrange[range-phrase="#, #"\mathrm{"#, "x", "}", #"]{1}{2}{\metre}"#),
        (#"\ang[angle-symbol-degree="#, "{", #"\metre"#, "}", "]{1}"),
        (#"\sisetup{inter-unit-product="#, "{", #"\cdot"#, "}", #"}\unit{\metre\second}"#),
        (#"\DeclareSIUnit\foo{x"#, "{", #"\metre"#, "}", #"}\unit{x\foo}"#),
        (#"\DeclareSIPrefix\foo{"#, #"\text{"#, "x", "}", #"}{5}\unit{\foo\metre}"#),
        (#"\DeclareSIQualifier\foo{"#, #"\text{"#, "x", "}", #"}\unit{\metre\foo}"#),
        (#"\DeclareSIPower\foo\bar{"#, "{", #"\alpha"#, "}", #"}\unit{\foo\metre}"#),
        (#"\complexnum[output-complex-root="#, #"\text{"#, "x", "}", "]{1+2i}"),
        (#"\complexnum[parse-numbers=false]{1:"#, #"\sqrt{"#, "x", "}", "}"),
        (#"\sisetup{display-per-mode=fraction}"#, #"\sqrt{"#, #"\unit{\metre\per\second}"#, "}", ""),
        (#"\sisetup{display-per-mode=fraction}"#, #"{\textstyle "#, #"\unit{\metre\per\second}"#, "}", ""),
        (#"\sisetup{display-per-mode=fraction}x"#, "^{", #"\unit{\metre\per\second}"#, "}", ""),
    ]

    func testNestingOnASmallStack() {
        for place in Self.places {
            let depth = 1000 / place.open.filter { $0 == "{" }.count
            let formula = place.start + String(repeating: place.open, count: depth) + place.center
                + String(repeating: place.close, count: depth) + place.end
            onSmallStack {
                let result = self.build(formula)
                XCTAssertNil(result.error, place.start + place.open)
                XCTAssertNotNil(result.list, place.start + place.open)
            }
        }
    }

    /// Units that consist of each other use the stack as well.
    func testNestedDeclarationsOnASmallStack() {
        let names = (0 ..< 40).map { "x" + String(repeating: "y", count: $0) }
        for (first, definition) in [("m", { "\\kilo\\\($0)" }), ("m", { "\\\($0)" }), ("m", { "\\text{\\\($0)}" }),
                                    ("m", { "{\\\($0)}" })] as [(String, (String) -> String)] {
            let declarations = zip(names.dropFirst(), names).map { "\\DeclareSIUnit\\\($0){\(definition($1))}" }.joined()
            let settings = "\\DeclareSIUnit\\x{\(first)}\(declarations)"
            onSmallStack {
                // Prefixes cannot follow each other, but that has to be an error
                _ = self.build("\(settings)\\unit{\\\(names.last!)}\\unit{z\\\(names.last!)}")
                let nested = String(repeating: "\\sqrt{", count: 1000) + settings + "\\unit{\\\(names.last!)}" + String(repeating: "}", count: 1000)
                _ = self.build(nested)
            }
        }
    }

    func testNestedPreambleOnASmallStack() {
        let preamble = #"\sisetup{inter-unit-product="# + String(repeating: #"\text{"#, count: 1500) + "x" + String(repeating: "}", count: 1500) + "}"
        onSmallStack {
            let package = MTPackage.siunitx(preamble: String(repeating: "{", count: 1500) + preamble + String(repeating: "}", count: 1500))
            _ = self.build(#"\unit{\metre\second}"#, with: package)
            let error = self.build(#"\unit{\metre\second}"#, with: .siunitx(preamble: preamble)).error
            XCTAssertNil(error)
        }
    }

    // MARK: - Length

    /// The time that the processor needs for a formula on this thread, which does not depend on what else runs.
    private func time(_ formula: String) -> Double {
        (0 ..< 3).map { _ in
            let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            let error = self.build(formula).error
            XCTAssertNil(error, String(formula.prefix(60)))
            return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start)
        }.min()!
    }

    /// A name of letters that is different for each number.
    private static func name(_ number: Int) -> String {
        String(number).map { ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"][$0.wholeNumberValue!] }.joined()
    }

    /// Four times the length needs about four times the time. If the time grows with the square, it is sixteen times.
    func testTimeGrowsWithTheLength() {
        let formulas: [(count: Int, formula: (String) -> String, part: (Int) -> String)] = [
            (500, { "\\unit{\($0)}" }, { _ in "\\text{a}" }),
            (500, { "\\unit{\($0)}" }, { _ in "\\ensuremath{a}" }),
            (200, { "\\unit{\($0)}" }, { _ in "\\text{\\metre}" }),
            (500, { "\\unit{\($0)}" }, { _ in "a^{2}." }),
            (500, { "\\unit{\($0)}" }, { _ in "\\mu a\u{00B2}" }),
            (200, { "\\unit{\($0)}" }, { _ in "\\metre" }),
            (60, { "\\unit{\($0)}" }, { _ in "\\metre\\squared\\per\\second" }),
            (500, { "\\numlist[list-separator={\($0)}]{1;2;3}" }, { _ in "a " }),
            (500, { "\\numlist[list-separator={\($0)}]{1;2;3}" }, { _ in "\\text{a}" }),
            (500, { "\\num[exponent-product={\($0)}]{1e2}" }, { _ in "'a" }),
            (2000, { "\\num{\($0)}" }, { _ in "1" }),
            (2000, { "\\num[exponent-mode=scientific]{1.\($0)}" }, { _ in "1" }),
            (2000, { "\\num[round-mode=places]{0.\($0)}" }, { _ in "9" }),
            (500, { "\\num[parse-numbers=false]{\($0)}" }, { _ in "\\text{a}" }),
            (500, { "\\num{1\($0)}" }, { _ in "(1)" }),
            (300, { "\\numlist{1\($0)}" }, { ";\($0)" }),
            (300, { "\\qtylist{1\($0)}{\\metre}" }, { ";\($0)" }),
            (300, { "\\numproduct{1\($0)}" }, { "x\($0)" }),
            (500, { "\\sisetup{\($0)}" }, { _ in "round-mode=none," }),
            (300, { $0 }, { _ in "\\num{1}" }),
            (300, { $0 }, { _ in "\\qty{1}{\\metre}" }),
            (300, { $0 }, { _ in "\\sisetup{per-mode=symbol}" }),
            (300, { "\\sisetup{display-per-mode=fraction}\($0)" }, { _ in "{\\textstyle\\unit{\\per\\metre}}" }),
            (300, { $0 }, { "\\DeclareSIUnit{\\\(Self.name($0))}{a}" }),
            (300, { "\\DeclareSIUnit\\foo{\($0)}\\unit{\\foo\\foo}" }, { _ in "a" }),
        ]
        for (count, formula, part) in formulas {
            let short = self.time(formula((0 ..< count).map(part).joined()))
            let long = self.time(formula((0 ..< 4 * count).map(part).joined()))
            XCTAssertLessThan(long, 9 * short, formula(part(1)))
        }
    }
}
