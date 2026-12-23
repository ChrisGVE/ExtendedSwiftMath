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
        XCTAssertEqual(MTPackageRegistry.loadedPackages.map { $0.name }, ["amssymb", "physics", "braket", "bropd", "mhchem"])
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

    func testAddedSymbolWinsOverPackages() {
        // Unlike a package, an added symbol cannot be removed, so use names that no other test needs.
        MTMathAtomFactory.add(latexSymbol: "registrytest", value: self.symbol("added"))
        MTPackageRegistry.load(MTPackage(name: "test", symbols: ["registrytest": self.symbol("package")]))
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
