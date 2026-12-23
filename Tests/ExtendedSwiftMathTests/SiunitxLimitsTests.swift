import XCTest
@testable import ExtendedSwiftMath

/// Long input of the `siunitx` package must not take a time that grows much faster than its length.
final class SiunitxLimitsTests: XCTestCase {

    private func build(_ formula: String, with package: MTPackage = .siunitx) -> (list: MTMathList?, error: String?) {
        let tables = MTCommandTables(packages: [package], added: MTCommandTables.AddedSymbols())
        var builder = MTMathListBuilder(string: formula, tables: tables)
        let list = builder.build()
        return (list, builder.error?.localizedDescription)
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
