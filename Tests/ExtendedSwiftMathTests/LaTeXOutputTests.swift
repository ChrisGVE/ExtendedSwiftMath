import XCTest
@testable import ExtendedSwiftMath

/// What `mathListToString` writes is read again as the same formula.
final class LaTeXOutputTests: XCTestCase {

    override func tearDown() {
        MTPackageRegistry.loadedPackages = MTPackageRegistry.defaultPackages
        super.tearDown()
    }

    private func parse(_ latex: String, file: StaticString = #filePath, line: UInt = #line) -> MTMathList {
        var error: NSError?
        let list = MTMathListBuilder.build(fromString: latex, error: &error)
        XCTAssertNil(error, latex, file: file, line: line)
        return list ?? MTMathList()
    }

    /// Type, characters and font style of each atom, with those in the lists inside it.
    private func atoms(_ list: MTMathList?) -> String {
        (list?.atoms ?? []).map { atom in
            var parts = "\(atom.type.rawValue)\(atom.nucleus)\(atom.fontStyle.rawValue)"
            if let inner = atom as? MTInner { parts += "[\(self.atoms(inner.innerList))]" }
            if let style = atom as? MTMathStyle { parts += "s\(style.style.rawValue)" }
            if let table = atom as? MTMathTable {
                parts += table.environment + "\(table.interColumnSpacing)" + table.cells.map { $0.map { self.atoms($0) }.joined(separator: "&") }.joined(separator: "/")
            }
            return parts + "^(\(self.atoms(atom.superScript)))_(\(self.atoms(atom.subScript)))"
        }.joined(separator: " ")
    }

    private func assertSameAfterWriting(_ latex: String, as expected: String, file: StaticString = #filePath, line: UInt = #line) {
        let list = self.parse(latex, file: file, line: line)
        let written = MTMathListBuilder.mathListToString(list)
        XCTAssertEqual(written, expected, file: file, line: line)
        XCTAssertEqual(self.atoms(self.parse(written)), self.atoms(list), latex, file: file, line: line)
    }

    // MARK: Environments

    func testCases() {
        assertSameAfterWriting(#"\begin{cases}a&b\\c\end{cases}^2"#, as: #"\begin{cases}a&b\\ c\end{cases}^{2}"#)
        assertSameAfterWriting(#"\left\{\,x\right."#, as: #"\left\{ \, x\right. "#)
    }

    func testSmallmatrix() {
        assertSameAfterWriting(#"\begin{smallmatrix}a&b\\c&d\end{smallmatrix}"#, as: #"\begin{smallmatrix}a&b\\ c&d\end{smallmatrix}"#)
        assertSameAfterWriting(#"\begin{matrix}\scriptstyle a\end{matrix}"#, as: #"\begin{matrix}\scriptstyle a\end{matrix}"#)
    }

    // MARK: Characters that only \text knows

    func testCharactersOfText() {
        assertSameAfterWriting(#"\text{日}"#, as: #"\text{日}"#)
        assertSameAfterWriting(#"\text{日本}x"#, as: #"\text{日本}x"#)
        assertSameAfterWriting(#"\text{日²}_1\text{~、}"#, as: #"\text{日²}_{1}\text{~、}"#)
        assertSameAfterWriting(#"\text{日}^2\text{本}"#, as: #"\text{日}^{2}\text{本}"#)
        assertSameAfterWriting(#"\text{a日b}"#, as: #"\mathrm{a}\text{日}\mathrm{b}"#)
    }

    /// The minus and the colon have characters of their own in a list, but are not text.
    func testMinusAndColonBesideText() {
        assertSameAfterWriting(#"a-\text{日}"#, as: #"a-\text{日}"#)
        assertSameAfterWriting(#"a:\text{日}"#, as: #"a:\text{日}"#)
        assertSameAfterWriting(#"\text{売上}-\text{費用}"#, as: #"\text{売上}-\text{費用}"#)
        assertSameAfterWriting(#"\text{売上}:\text{費用}"#, as: #"\text{売上}:\text{費用}"#)
    }

    /// A relation that only `\not` gives stays a relation.
    func testNegatedRelations() {
        assertSameAfterWriting(#"a-\not\equiv b"#, as: #"a-\not\equiv b"#)
        assertSameAfterWriting(#"\text{日}\not\equiv b"#, as: #"\text{日}\not\equiv b"#)
        for negated in MTMathListBuilder.notCombinations.keys where negated != "=" { // that is \neq
            let list = self.parse("a\\not\\\(negated) b")
            XCTAssertEqual(self.atoms(self.parse(MTMathListBuilder.mathListToString(list))), self.atoms(list), negated)
        }
    }

    func testMinusAndColonKeepTheFontStyle() {
        assertSameAfterWriting(#"\mathbf{a-b}"#, as: #"\mathbf{a-b}"#)
        assertSameAfterWriting(#"\mathbf{-1}"#, as: #"\mathbf{-1}"#)
        assertSameAfterWriting(#"\mathbf{a:b}"#, as: #"\mathbf{a:b}"#)
    }

    func testAtomWithMinusAndColonAmongItsCharacters() {
        let list = MTMathList(atom: MTMathAtom(type: .ordinary, value: "a\u{2212}日\u{2236}1"))
        XCTAssertEqual(MTMathListBuilder.mathListToString(list), #"a-\text{日}:1"#)
    }

    /// An app can build atoms with several characters.
    func testAtomWithSeveralCharacters() {
        let list = MTMathList(atom: MTMathAtom(type: .ordinary, value: "a日本-1"))
        XCTAssertEqual(MTMathListBuilder.mathListToString(list), #"a\text{日本-}1"#)
    }

    func testSymbolsOfUnloadedPackages() {
        let list = self.parse(#"a\leqslant b"#)
        XCTAssertEqual(MTMathListBuilder.mathListToString(list), #"a\leqslant b"#)
        MTPackageRegistry.unload(.amssymb)
        let written = MTMathListBuilder.mathListToString(list)
        XCTAssertEqual(written, #"a\text{⩽}b"#)
        XCTAssertEqual(self.parse(written).atoms.map { $0.nucleus }, ["a", "⩽", "b"])
    }

    func testLargeOperatorOfAnUnloadedPackage() {
        let package = MTPackage(name: "operators", symbols: ["bigbar": MTLargeOperator(value: "⫾", limits: true)])
        MTPackageRegistry.load(package)
        let list = self.parse(#"\bigbar_i"#)
        MTPackageRegistry.unload(package)
        let written = MTMathListBuilder.mathListToString(list)
        XCTAssertEqual(written, #"\operatorname*{\text{⫾}}_{i}"#)
        XCTAssertEqual(self.atoms(self.parse(written)), self.atoms(list))
    }

    // MARK: Arguments of package commands

    /// The style at the place of the argument is not known while it is parsed.
    func testAppCommandCanWriteAUnitThatDependsOnTheStyle() {
        var written = ""
        let lock = NSLock()
        MTPackageRegistry.load(MTPackage(name: "app", commands: ["show": .list { builder, command in
            guard let argument = builder.requiredArgument(of: command) else { return nil }
            lock.lock(); written = MTMathListBuilder.mathListToString(argument); lock.unlock()
            return argument
        }]))
        let setup = #"\sisetup{display-per-mode=fraction,inline-per-mode=symbol}"#
        let list = self.parse(setup + #"\show{\unit{\metre\per\second}}^2"#)
        XCTAssertEqual(written, #"\frac{\mathrm{m}}{\mathrm{s}}"#)
        XCTAssertEqual(MTMathListBuilder.mathListToString(list), #"\frac{\mathrm{m}}{\mathrm{s}}^{2}"#)
    }
}
