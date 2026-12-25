import XCTest
@testable import ExtendedSwiftMath

/// Tests loading, unloading and overriding of packages.
final class MTPackageRegistryTests: XCTestCase {

    override func tearDown() {
        MTPackageRegistry.loadedPackages = MTPackageRegistry.defaultPackages
        super.tearDown()
    }

    private func symbol(_ character: String, _ type: MTMathAtomType = .ordinary) -> MTMathAtom {
        MTMathAtom(type: type, value: character)
    }

    /// The nuclei of the parsed formula, or the error.
    private func parse(_ latex: String) -> String {
        var error: NSError?
        let list = MTMathListBuilder.build(fromString: latex, error: &error)
        return error?.localizedDescription ?? list!.atoms.map { $0.nucleus }.joined()
    }

    // MARK: - Built-in packages

    func testAllBuiltInPackagesAreLoaded() {
        XCTAssertEqual(MTPackageRegistry.loadedPackages.map { $0.name }, ["amssymb", "physics", "braket", "bropd", "mhchem", "siunitx"])
        XCTAssertTrue(MTPackageRegistry.isLoaded(.physics))
    }

    /// Otherwise the result would depend on the order, and loading a package would change formulas that do not use it.
    func testBuiltInPackagesDefineNothingTwice() {
        var known = Set(MTMathAtomFactory.baseLatexSymbols.keys).union(MTMathAtomFactory.aliases.keys)
            .union(MTMathAtomFactory.accents.keys).union(MTMathAtomFactory.fontStyles.keys)
        for package in MTPackageRegistry.defaultPackages {
            let names = Array(package.symbols.keys) + package.aliases.keys + package.accents.keys + package.commands.keys
            for name in names {
                XCTAssertTrue(known.insert(name).inserted, "\(name) of \(package.name) is defined twice")
            }
        }
    }

    func testUnloadedPackageHasNoCommands() {
        let examples: [(package: MTPackage, latex: [String])] = [
            (.amssymb, [#"\leqslant"#, #"\leadsto"#]), (.physics, [#"\abs{x}"#, #"\vb{x}"#, #"\bra{x}"#]), (.braket, [#"\Bra{x}"#]),
            (.bropd, [#"\br{x}"#, #"\pd{x}{y}"#]), (.mhchem, [#"\ce{H2O}"#, #"\pu{1 m}"#]),
            (.siunitx, [#"\num{1.5}"#]),
        ]
        for (package, formulas) in examples {
            for latex in formulas {
                XCTAssertFalse(self.parse(latex).hasPrefix("Invalid command"), latex)
            }
            MTPackageRegistry.unload(package)
            XCTAssertFalse(MTPackageRegistry.isLoaded(package))
            for latex in formulas {
                XCTAssertTrue(self.parse(latex).hasPrefix("Invalid command"), latex)
            }
        }
        XCTAssertTrue(MTPackageRegistry.loadedPackages.isEmpty)
        XCTAssertEqual(self.parse(#"\alpha\le\hbar"#), "α≤ℏ")
    }

    /// The code of a package must not use the commands of another one that is not a dependency.
    func testEachPackageWorksAlone() {
        let examples: [(package: MTPackage, latex: String)] = [
            (.physics, #"\braket{a}{b}\abs*{x}\norm{x}\va{a}\vu*{a}\dv[2]{f}{x}\pdv{f}{x}{y}\dv*{f}{x}"#),
            (.braket, #"\Braket{a|b|c}\Ket{a}"#),
            (.bropd, #"\br{\br{\br{x}}}\od[n]{y}{x}\pd{u}{x,x,t}\pd{}{x}{a+b}\odd{y}{x}{n}\pdd{u}{x}{y}"#),
            (.mhchem, #"\ce{Hg^2+ ->[I-] $\underset{\mathrm{red}}{\ce{HgI2}}$ ->[I-] [Hg^{II}I4]^2-}"#
                + #"\ce{A <=> B <--> C <=>> D v E ^ F=G#H-I~J\bond{~--}K\alpha <<>> 1/2X\bullet Y*Z...n'}\pu{1.2e3 kJ//mol*K}"#),
            (.siunitx, #"\num{<-12345.678(9)e-3}\num[uncertainty-mode=separate]{1.2(3)(4:5)e5}"#),
        ]
        for (package, latex) in examples {
            MTPackageRegistry.loadedPackages = [package]
            var error: NSError?
            let list = MTMathListBuilder.build(fromString: latex, error: &error)
            XCTAssertNil(error, package.name)
            XCTAssertNotNil(list, package.name)
        }
    }

    // MARK: - Packages of an app

    func testSymbolsAndAliases() {
        XCTAssertEqual(self.parse(#"\Reals"#), #"Invalid command \Reals"#)
        MTPackageRegistry.load(MTPackage(name: "sets", symbols: ["R": self.symbol("ℝ")], aliases: ["Reals": "R", "half": "frac"]))
        XCTAssertEqual(self.parse(#"\R\Reals"#), "ℝℝ")
        XCTAssertTrue(MTMathListBuilder.build(fromString: #"\half{1}{2}"#)?.atoms.first is MTFraction)
        XCTAssertEqual(MTMathListBuilder.mathListToString(MTMathListBuilder.build(fromString: #"\Reals"#)), #"\R "#)
    }

    func testEachUseGetsItsOwnAtom() throws {
        MTPackageRegistry.load(MTPackage(name: "sets", symbols: ["R": self.symbol("ℝ")]))
        let list = try XCTUnwrap(MTMathListBuilder.build(fromString: #"\R^2\R"#))
        XCTAssertNotNil(list.atoms[0].superScript)
        XCTAssertNil(list.atoms[1].superScript)
    }

    func testCommands() throws {
        MTPackageRegistry.load(MTPackage(name: "test", commands: [
            "twice": .list { builder, command in
                guard let content = builder.requiredArgument(of: command) else { return nil }
                return MTMathList(atoms: content.atoms + (MTMathList(content)?.atoms ?? []))
            },
            "count": .atom { builder, command in
                guard let text = builder.verbatimArgument(of: command) else { return nil }
                return MTMathAtom(type: .number, value: String(text.count))
            },
            "root": .atom { builder, command in
                let radical = MTRadical()
                radical.degree = builder.optionalArgument()
                radical.radicand = builder.requiredArgument(of: command)
                return radical.radicand == nil ? nil : radical
            },
            "silent": .atom { _, _ in nil },
            "wrong*": .list { builder, command in
                builder.setError("\\\(command) is wrong")
                return nil
            },
        ]))
        XCTAssertEqual(self.parse(#"\twice{ab}c"#), "ababc")
        XCTAssertEqual(self.parse(#"\count{\a{\}}}"#), "6")
        let radical = try XCTUnwrap(MTMathListBuilder.build(fromString: #"\root[3]x"#)?.atoms.first as? MTRadical)
        XCTAssertEqual(radical.degree?.atoms.first?.nucleus, "3")
        XCTAssertEqual(self.parse(#"\twice"#), #"Missing argument for \twice"#)
        XCTAssertEqual(self.parse(#"\count x"#), #"Missing { after \count"#)
        XCTAssertEqual(self.parse(#"\silent"#), #"Invalid command \silent"#)
        XCTAssertEqual(self.parse(#"\wrong*"#), #"\wrong* is wrong"#)

        // The atoms can be an argument, and the last one takes the scripts
        let list = try XCTUnwrap(MTMathListBuilder.build(fromString: #"x^\twice{ab}\twice{c}^2"#))
        XCTAssertEqual(list.atoms[0].superScript?.atoms.count, 4)
        XCTAssertNil(list.atoms[1].superScript)
        XCTAssertNotNil(list.atoms[2].superScript)
    }

    /// An atom takes the font style around the command, and a list keeps its own.
    func testFontStyleOfCommands() throws {
        MTPackageRegistry.load(MTPackage(name: "test", commands: [
            "one": .atom { _, _ in MTMathAtom(type: .variable, value: "a") },
            "many": .list { _, _ in MTMathList(atoms: [MTMathAtom(type: .variable, value: "a")]) },
        ]))
        let list = try XCTUnwrap(MTMathListBuilder.build(fromString: #"\mathbf{\one\many}"#))
        XCTAssertEqual(list.atoms.map { $0.fontStyle }, [.bold, .defaultStyle])
    }

    /// An atom that has a font style of its own keeps it.
    func testFontStyleOfAnAtomIsKept() throws {
        let real = MTMathAtom(type: .variable, value: "R")
        real.fontStyle = .blackboard
        MTPackageRegistry.load(MTPackage(name: "test", symbols: ["R": real], commands: ["C": .atom { _, _ in
            let complex = MTMathAtom(type: .variable, value: "C")
            complex.fontStyle = .blackboard
            return complex
        }]))
        let list = try XCTUnwrap(MTMathListBuilder.build(fromString: #"\R\C x\mathbf{\R\C x}"#))
        XCTAssertEqual(list.atoms.map { $0.fontStyle }, [.blackboard, .blackboard, .defaultStyle, .blackboard, .blackboard, .bold])
    }

    /// A command can return the same atoms every time.
    func testStoredAtomsAreCopied() throws {
        let atom = MTMathAtom(type: .ordinary, value: "k")
        let list = MTMathList(atom: MTMathAtom(type: .ordinary, value: "l"))
        let inner = MTInner()
        inner.innerList = MTMathList(atom: MTMathAtom(type: .ordinary, value: "i"))
        MTPackageRegistry.load(MTPackage(name: "test", commands: [
            "konst": .atom { _, _ in atom }, "many": .list { _, _ in list }, "inner": .atom { _, _ in inner },
        ]))
        XCTAssertEqual(MTMathListBuilder.mathListToString(MTMathListBuilder.build(fromString: #"\konst^2\konst\many^2\many"#)), "k^{2}kl^{2}l")
        XCTAssertEqual(MTMathListBuilder.mathListToString(MTMathListBuilder.build(fromString: #"\konst^{\konst}\many_{\many}"#)), "k^{k}l_{l}")
        let inners = try XCTUnwrap(MTMathListBuilder.build(fromString: #"\inner\inner"#)).atoms.compactMap { $0 as? MTInner }
        XCTAssertEqual(inners.count, 2)
        XCTAssertFalse(inners[0].innerList === inners[1].innerList)
    }

    func testPackageState() {
        MTPackageRegistry.load(MTPackage(name: "counter", commands: ["next": .atom { builder, _ in
            let count = (builder.packageState["counter"] as? Int ?? 0) + 1
            builder.packageState["counter"] = count
            return MTMathAtom(type: .number, value: String(count))
        }]))
        XCTAssertEqual(self.parse(#"\next{\next}\next"#), "123")
        XCTAssertEqual(self.parse(#"\next"#), "1", "Each formula starts anew")
    }

    func testAccentsAndDelimiters() throws {
        MTPackageRegistry.load(MTPackage(name: "test", accents: ["ring": "\u{030A}"], delimiters: ["llparen": "\u{2985}"]))
        let latex = #"\ring{x}\left\llparen y\right."#
        let list = try XCTUnwrap(MTMathListBuilder.build(fromString: latex))
        XCTAssertEqual((list.atoms.first as? MTAccent)?.nucleus, "\u{030A}")
        XCTAssertEqual((list.atoms.last as? MTInner)?.leftBoundary?.nucleus, "\u{2985}")
        let written = MTMathListBuilder.mathListToString(list)
        XCTAssertTrue(written.contains(#"\ring{x}"#) && written.contains(#"\left\llparen"#), written)
    }

    // MARK: - Which definition wins

    func testLastPackageWins() {
        let first = MTPackage(name: "first", symbols: ["phi": self.symbol("1"), "abs": self.symbol("1")])
        let second = MTPackage(name: "second", symbols: ["phi": self.symbol("2")])
        MTPackageRegistry.load(first, second)
        XCTAssertEqual(self.parse(#"\phi\abs"#), "21")
        MTPackageRegistry.load(first)
        XCTAssertEqual(self.parse(#"\phi"#), "1", "Loading a package again makes it the last one")
        XCTAssertEqual(MTPackageRegistry.loadedPackages.suffix(2).map { $0.name }, ["second", "first"])
        MTPackageRegistry.unload(first)
        XCTAssertEqual(self.parse(#"\phi"#), "2")
        MTPackageRegistry.unload(second)
        XCTAssertEqual(self.parse(#"\phi"#), "\u{1D719}")
        XCTAssertTrue(MTMathListBuilder.build(fromString: #"\abs{x}"#)?.atoms.first is MTInner)
    }

    /// A definition replaces what the name meant before, of whatever kind that was.
    func testReplacingEveryKind() {
        let names = ["alpha", "le", "hat", "mathbf", "frac", "abs", "ce", "leqslant", "leadsto"]
        MTPackageRegistry.load(MTPackage(name: "symbols", symbols: names.reduce(into: [:]) { $0[$1] = self.symbol("s") }))
        for name in names { XCTAssertEqual(self.parse("\\\(name)"), "s", name) }
        MTPackageRegistry.load(MTPackage(name: "commands", commands: names.reduce(into: [:]) {
            $0[$1] = .atom { _, _ in MTMathAtom(type: .ordinary, value: "c") }
        }))
        for name in names { XCTAssertEqual(self.parse("\\\(name)"), "c", name) }
        MTPackageRegistry.load(MTPackage(name: "aliases", aliases: names.reduce(into: [:]) { $0[$1] = "beta" }))
        for name in names { XCTAssertEqual(self.parse("\\\(name)"), "β", name) }
        MTPackageRegistry.load(MTPackage(name: "accents", accents: names.reduce(into: [:]) { $0[$1] = "\u{030A}" }))
        for name in names { XCTAssertEqual(self.parse("\\\(name) x"), "\u{030A}", name) }
    }

    /// The structure of a formula is not up to a package.
    func testStructureCannotBeReplaced() {
        let names = ["left", "right", "over", "limits"]
        MTPackageRegistry.load(MTPackage(name: "bad", symbols: names.filter { $0 != "left" }.reduce(into: [:]) { $0[$1] = self.symbol("s") }))
        XCTAssertNotNil(MTMathListBuilder.build(fromString: #"\left(a \over b\right)\sum\limits_a"#))
    }

    /// The library itself uses `\partial` and others, which must not fail.
    func testReplacedSymbolIsStillThereForTheLibrary() {
        MTPackageRegistry.load(MTPackage(name: "bad", aliases: ["mod": "nothing"], commands: [
            "partial": .atom { _, _ in nil }, "ldots": .atom { _, _ in nil },
        ]))
        XCTAssertNotNil(MTMathListBuilder.build(fromString: #"\pdv{f}{x}\pmod{n}\ce{A...B}"#))
    }

    /// The library uses accents, letters and delimiters of its own, whatever a package has made of their names.
    func testPackagesDoNotChangeWhatTheLibraryUses() throws {
        let names = ["vec", "hat", "acute", "o", "partial", "mod", ",", " ", "ldots", "times", "prime"]
        let formulas = [#"\va{a}\vu{a}"#, "xéyøz", #"\pdv{f}{x}"#, #"a\pmod{n}"#, #"\begin{cases}a\\b\end{cases}"#, #"\text{a b}"#,
                        #"\ce{A...B + C'}"#, #"\pu{1e3 m}"#, #"\br{x}\abs{x}\bra{x}\norm{x}\Braket{a|b}"#,
                        #"\begin{pmatrix}a\end{pmatrix}\bigl( a"#]
        func descriptions() throws -> [String] {
            try formulas.map { latex in
                let list = try XCTUnwrap(MTMathListBuilder.build(fromString: latex), latex)
                return Self.outline(list)
            }
        }
        let expected = try descriptions()
        let delimiters = ["(", ")", "[", "]", "|", "||", ".", "langle", "rangle", "lbrace", "rbrace", "{"]
            .reduce(into: [:]) { $0[$1] = "\u{2985}" }
        MTPackageRegistry.load(MTPackage(name: "symbols", symbols: names.reduce(into: [:]) { $0[$1] = self.symbol("s") },
                                         delimiters: delimiters))
        // The delimiter after \bigl is written by the user, so it is the one of the package
        XCTAssertEqual(try descriptions().dropLast(), expected.dropLast())
        MTPackageRegistry.load(MTPackage(name: "commands", commands: names.reduce(into: [:]) { $0[$1] = .atom { _, _ in nil } }))
        XCTAssertEqual(try descriptions().dropLast(), expected.dropLast())
        MTPackageRegistry.load(MTPackage(name: "accents", accents: names.reduce(into: [:]) { $0[$1] = "\u{030A}" }))
        XCTAssertEqual(try descriptions().dropLast(), expected.dropLast())
    }

    /// What a list contains, with accents and delimiters, independently of the names of commands.
    private static func outline(_ list: MTMathList?) -> String {
        (list?.atoms ?? []).map { atom in
            var text = "\(atom.type) \(atom.nucleus) \(atom.fontStyle.rawValue)"
            switch atom {
            case let accent as MTAccent: text += outline(accent.innerList)
            case let fraction as MTFraction: text += outline(fraction.numerator) + "/" + outline(fraction.denominator)
            case let table as MTMathTable: text += table.cells.joined().map { outline($0) }.joined(separator: "&")
            case let inner as MTInner:
                let middles = inner.middleDelimiters.map { "\($0.index)\($0.delimiter.nucleus)" }.joined()
                text += "\(inner.leftBoundary?.nucleus ?? "")\(outline(inner.innerList))\(inner.rightBoundary?.nucleus ?? "")\(middles)"
            default: break
            }
            return "(\(text)^\(outline(atom.superScript))_\(outline(atom.subScript)))"
        }.joined()
    }

    /// The names inside `\ce` are written by the user, so a package can change them.
    func testReplacedSymbolInChemicalFormula() throws {
        MTPackageRegistry.load(MTPackage(name: "test", symbols: ["alpha": self.symbol("s")], commands: [
            "beta": .atom { _, _ in MTMathAtom(type: .ordinary, value: "c") },
        ]))
        XCTAssertEqual(self.parse(#"\ce{\alpha}"#), "s")
        XCTAssertEqual(self.parse(#"\ce{\beta}"#), "c")
    }

    /// An alias follows its target when a package turns that into an alias.
    func testAliasOfAnAlias() {
        MTPackageRegistry.load(MTPackage(name: "arrows", aliases: ["rightarrow": "longrightarrow", "sim": "approx"]))
        XCTAssertEqual(self.parse(#"\to\rightarrow\sim\thicksim"#), self.parse(#"\longrightarrow\longrightarrow\approx\approx"#))
        MTPackageRegistry.load(MTPackage(name: "chain", symbols: ["d": self.symbol("d")], aliases: ["a": "b", "b": "c", "c": "d"]))
        XCTAssertEqual(self.parse(#"\a\b\c"#), "ddd")
    }

    /// An alias that leads back to itself has no effect.
    func testAliasesInACircle() {
        MTPackageRegistry.load(MTPackage(name: "circle", aliases: ["leq": "le", "alpha": "alpha"]))
        XCTAssertEqual(self.parse(#"\leq\le\alpha"#), "≤≤α")
        MTPackageRegistry.load(MTPackage(name: "new", aliases: ["x": "y", "y": "x"]))
        XCTAssertTrue(self.parse(#"\x"#).hasPrefix("Invalid command"))
        XCTAssertTrue(self.parse(#"\y"#).hasPrefix("Invalid command"))
    }

    /// What a package replaces does not count for the circles. The library has the alias `le` for `leq`.
    func testAliasOfWhatThePackageReplaces() {
        let new = MTMathAtom(type: .relation, value: "N")
        MTPackageRegistry.load(MTPackage(name: "p", aliases: ["leq": "le"], commands: ["le": .atom { _, _ in new }]))
        XCTAssertEqual(self.parse(#"\leq\le"#), "NN")
        MTPackageRegistry.load(MTPackage(name: "p", aliases: ["leq": "le"], accents: ["le": "\u{030A}"]))
        XCTAssertEqual(self.parse(#"\leq x"#), "\u{030A}")
        MTPackageRegistry.load(MTPackage(name: "p", symbols: ["le": new], aliases: ["leq": "le"]))
        XCTAssertEqual(self.parse(#"\leq\le"#), "NN")
        MTPackageRegistry.load(MTPackage(name: "p", aliases: ["leq": "le", "le": "alpha"]))
        XCTAssertEqual(self.parse(#"\leq\le"#), "αα")
        MTPackageRegistry.load(MTPackage(name: "p", aliases: ["b": "a", "a": "alpha"]), MTPackage(name: "q", aliases: ["a": "b", "b": "beta"]))
        XCTAssertEqual(self.parse(#"\a\b"#), "ββ")
        // Leaving out the alias of x brings back that of p, which closes a circle with z
        MTPackageRegistry.load(MTPackage(name: "p", aliases: ["x": "z", "z": "alpha"]),
                               MTPackage(name: "q", aliases: ["x": "y", "y": "x", "z": "x"]))
        for name in ["x", "y", "z"] { XCTAssertEqual(self.parse("\\\(name)"), "α", name) }
        // A command wins over an alias of the same name in the same package
        MTPackageRegistry.load(MTPackage(name: "p", aliases: ["x": "alpha"], commands: ["x": .atom { _, _ in new }]))
        XCTAssertEqual(self.parse(#"\x"#), "N")
    }

    /// A change while a formula is parsed has no effect on the rest of that formula.
    func testChangeWhileParsing() {
        let package = MTPackage(name: "test", symbols: ["changing": self.symbol("1")], commands: [
            "unloadall": .atom { _, _ in
                MTPackageRegistry.loadedPackages = []
                return MTMathAtom(type: .ordinary, value: "0")
            },
        ])
        MTPackageRegistry.load(package)
        XCTAssertEqual(self.parse(#"\changing\unloadall\changing\ce{A$\changing$}\left(\changing\right)"#), "101A1")
        XCTAssertEqual(self.parse(#"\changing"#), #"Invalid command \changing"#)
    }

    /// What is loaded later can break a circle of an earlier package.
    func testCircleThatALaterDefinitionBreaks() {
        let alias = MTPackage(name: "p", aliases: ["leq": "le"])
        let new = self.symbol("new")
        MTPackageRegistry.load(alias, MTPackage(name: "q", commands: ["le": .atom { _, _ in new }]))
        XCTAssertEqual(self.parse(#"\le\leq"#), "newnew")
        MTPackageRegistry.loadedPackages = [MTPackage(name: "q", symbols: ["le": new]), alias]
        XCTAssertEqual(self.parse(#"\le\leq"#), "newnew")
        MTPackageRegistry.loadedPackages = [alias, MTPackage(name: "q", aliases: ["le": "alpha"])]
        XCTAssertEqual(self.parse(#"\le\leq"#), "αα")
        // A symbol added by the app, without adding it for all tests
        let tables = MTCommandTables(packages: [alias], added: .init(atoms: ["le": new], names: ["new": "le"]))
        XCTAssertEqual(tables.atom(forSymbol: "leq")?.nucleus, "new")
    }

    func testManyAliases() {
        let aliases = (0..<3000).reduce(into: ["leq": "le"]) { $0["alias" + String($1, radix: 2).map { $0 == "0" ? "a" : "b" }.joined()] = "alpha" }
        MTPackageRegistry.load(MTPackage(name: "many", aliases: aliases))
        let start = Date()
        XCTAssertEqual(self.parse(#"\aliasbab\leq"#), "α≤")
        XCTAssertLessThan(Date().timeIntervalSince(start), 2, "The time must not grow with the square of the number")
    }

    // MARK: - Writing LaTeX

    /// Of two accents with the same character, one can be replaced.
    func testWritingAReplacedAccentKeepsItsWidth() {
        for (name, other) in [("hat", "widehat"), ("widehat", "hat"), ("tilde", "widetilde"), ("widetilde", "tilde")] {
            let list = MTMathListBuilder.build(fromString: "\\\(name){e}\\\(other){f}")
            MTPackageRegistry.load(MTPackage(name: "p", commands: [name: .atom { _, _ in nil }]))
            XCTAssertEqual(MTMathListBuilder.mathListToString(list), "\\\(name){e}\\\(other){f}")
            MTPackageRegistry.unload(MTPackage(name: "p"))
        }
    }

    /// Lists outlive the packages that they were parsed with.
    func testWritingAfterAChange() throws {
        let package = MTPackage(name: "test", accents: ["ring": "\u{030A}"], delimiters: ["llparen": "\u{2985}"])
        MTPackageRegistry.load(package)
        let own = try XCTUnwrap(MTMathListBuilder.build(fromString: #"\ring{x}\left\llparen y\middle\llparen z\right\llparen"#))
        let base = try XCTUnwrap(MTMathListBuilder.build(fromString: #"\bar{a}\left\lceil y\right\rceil"#))

        MTPackageRegistry.unload(package)
        MTPackageRegistry.load(MTPackage(name: "other", delimiters: ["lceil": "\u{2985}"], commands: ["bar": .atom { _, _ in nil }]))
        XCTAssertEqual(MTMathListBuilder.mathListToString(base), #"\bar{a}\left\lceil y\right\rceil "#)

        MTPackageRegistry.unload(MTPackage(name: "other"))
        let written = MTMathListBuilder.mathListToString(own)
        XCTAssertEqual(written, #"{x}\left. y\middle. z\right. "#)
        XCTAssertNotNil(MTMathListBuilder.build(fromString: written))
    }

    func testAddedSymbolWinsOverPackages() {
        // Unlike a package, an added symbol cannot be removed, so use names that no other test needs.
        MTMathAtomFactory.add(latexSymbol: "registrytest", value: self.symbol("added"))
        MTPackageRegistry.load(MTPackage(name: "test", symbols: ["registrytest": self.symbol("package")]))
        XCTAssertEqual(self.parse(#"\registrytest"#), "added")
        MTPackageRegistry.load(MTPackage(name: "command", commands: ["registrytest": .atom { _, _ in nil }]))
        XCTAssertEqual(self.parse(#"\registrytest"#), "added")
        MTPackageRegistry.loadedPackages = []
        XCTAssertEqual(self.parse(#"\registrytest"#), "added")
        XCTAssertEqual(MTMathAtomFactory.latexSymbolName(for: self.symbol("added")), "registrytest")
    }

    // MARK: - Dependencies

    func testDependencies() {
        let base = MTPackage(name: "base", symbols: ["x": self.symbol("base")])
        let middle = MTPackage(name: "middle", dependencies: [base])
        let top = MTPackage(name: "top", dependencies: [middle, .physics], symbols: ["x": self.symbol("top")])
        MTPackageRegistry.loadedPackages = [top]
        XCTAssertEqual(MTPackageRegistry.loadedPackages.map { $0.name }, ["base", "middle", "physics", "top"])
        XCTAssertEqual(self.parse(#"\x"#), "top")

        MTPackageRegistry.unload(base)
        XCTAssertEqual(MTPackageRegistry.loadedPackages.map { $0.name }, ["physics"], "Packages that need it go too")
    }

    func testLoadingADependencyAgainKeepsItsPlace() {
        let base = MTPackage(name: "base")
        MTPackageRegistry.loadedPackages = [base, .physics]
        MTPackageRegistry.load(MTPackage(name: "top", dependencies: [base]))
        XCTAssertEqual(MTPackageRegistry.loadedPackages.map { $0.name }, ["base", "physics", "top"])
    }

    // MARK: - Threads

    func testConcurrentChangesAndParsing() {
        let extra = MTPackage(name: "extra", symbols: ["extra": self.symbol("e")])
        DispatchQueue.concurrentPerform(iterations: 200) { i in
            switch i % 4 {
            case 0: MTPackageRegistry.load(extra)
            case 1: MTPackageRegistry.unload(extra)
            default:
                XCTAssertNotNil(MTMathListBuilder.build(fromString: #"\abs{\alpha \leqslant \frac{1}{2}}"#))
                XCTAssertEqual(MTMathAtomFactory.textToLatexSymbolName["α"], "alpha")
            }
        }
    }
}
