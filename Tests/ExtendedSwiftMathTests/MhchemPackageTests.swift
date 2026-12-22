import XCTest
@testable import ExtendedSwiftMath

/// Tests for `\ce` of the LaTeX `mhchem` package. The formulas are the examples of its manual
/// (https://mhchem.github.io/MathJax-mhchem/), and the expected atoms agree with its reference implementation.
final class MhchemPackageTests: XCTestCase {

    /// Parses the formula and writes it as LaTeX, with `\mathrm` shortened to `\R` and bonds to `<...>`.
    /// Checks that parsing the LaTeX again gives the same.
    private func written(_ formula: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        var error: NSError? = nil
        let list = MTMathListBuilder.build(fromString: "\\ce{\(formula)}", error: &error)
        XCTAssertNil(error, formula, file: file, line: line)
        let latex = MTMathListBuilder.mathListToString(list)
        let again = MTMathListBuilder.build(fromString: latex, error: &error)
        XCTAssertNil(error, latex, file: file, line: line)
        XCTAssertEqual(MTMathListBuilder.mathListToString(again), latex, formula, file: file, line: line)
        return latex
            .replacingOccurrences(of: "\\\\ce\\{\\\\bond\\{(.*?)\\}\\}", with: "<$1>", options: .regularExpression)
            .replacingOccurrences(of: "\\mathrm", with: "\\R")
    }

    private func check(_ examples: [(String, String)], file: StaticString = #filePath, line: UInt = #line) {
        for (formula, expected) in examples {
            XCTAssertEqual(written(formula, file: file, line: line), expected, formula, file: file, line: line)
        }
    }

    func testFormulasAndCharges() throws {
        check([
            ("H2O", "\\R{H}_{2}\\R{O}"),
            ("Sb2O3", "\\R{Sb}_{2}\\R{O}_{3}"),
            ("H+", "\\R{H}^{+}"),
            ("CrO4^2-", "\\R{CrO}_{4}{}^{2-}"),
            ("[AgCl2]-", "[\\R{AgCl}_{2}]^{-}"),
            ("Y^99+", "\\R{Y}^{99+}"),
            ("Y^{99+}", "\\R{Y}^{99+}"),
            ("(NH4)2S", "(\\R{NH}_{4})_{2}\\R{S}"),
            ("[\\{(X2)3\\}2]^3+", "[\\{ (\\R{X}_{2})_{3}\\} _{2}]^{3+}"),
            ("Fe^{II}Fe^{III}2O4", "\\R{Fe}^{\\R{II}}\\R{Fe}^{\\R{III}}{}_{2}\\R{O}_{4}"),
            ("SO4^2-Ba", "\\R{SO}_{4}{}^{2-}\\R{Ba}"),
        ])
    }

    func testAmounts() throws {
        check([
            ("2 H2O", "2\\, \\R{H}_{2}\\R{O}"),
            ("2H2O", "2\\, \\R{H}_{2}\\R{O}"),
            ("0.5 H2O", "0.5\\, \\R{H}_{2}\\R{O}"),
            ("1,5 H2O", "1{,}5\\, \\R{H}_{2}\\R{O}"),
            ("1/2 H2O", "\\genfrac{}{}{}{2}{1}{2}\\, \\R{H}_{2}\\R{O}"),
            ("(1/2) H2O", "(1/2)\\, \\R{H}_{2}\\R{O}"),
            ("$n$ H2O", "n\\, \\R{H}_{2}\\R{O}"),
            ("2n H2O", "2n\\, \\R{H}_{2}\\R{O}"),
            ("x Na", "x\\, \\R{Na}"),
            ("2(NH4)2S", "2\\, (\\R{NH}_{4})_{2}\\R{S}"),
        ])
    }

    func testIsotopes() throws {
        let thorium = "{}^{\\hphantom{227}}_{\\hphantom{90}}{}^{\\mathllap{227}}_{\\mathllap{90}}\\R{Th}^{+}"
        check([
            ("^{227}_{90}Th+", thorium),
            ("^227_90Th+", thorium),
            ("^0_-1n-", "{}^{\\hphantom{0}}_{\\hphantom{-1}}{}^{\\mathllap{0}}_{\\mathllap{-1}}\\R{n}^{-}"),
            ("H{}^3HO", "\\R{H}\\mkern2.0mu{}^{3}\\R{HO}"),
            ("H^3HO", "\\R{H}\\mkern2.0mu{}^{3}\\R{HO}"),
        ])
    }

    func testArrows() throws {
        check([
            ("A -> B", "\\R{A}\\longrightarrow \\R{B}"),
            ("A <- B", "\\R{A}\\longleftarrow \\R{B}"),
            ("A <-> B", "\\R{A}\\longleftrightarrow \\R{B}"),
            ("A <--> B", "\\R{A}\\xrightleftarrows{}\\R{B}"),
            ("A <=> B", "\\R{A}\\xrightleftharpoons{}\\R{B}"),
            ("A <=>> B", "\\R{A}\\xrightequilibrium{}\\R{B}"),
            ("A <<=> B", "\\R{A}\\xleftequilibrium{}\\R{B}"),
            ("A ->[H2O] B", "\\R{A}\\xrightarrow{\\R{H}_{2}\\R{O}}\\R{B}"),
            ("A ->[{text above}][$x_i$] B", "\\R{A}\\xrightarrow[x_{i}]{\\R{text}\\  \\R{above}}\\R{B}"),
            ("A ->[[Cu]] B", "\\R{A}\\xrightarrow{[\\R{Cu}]}\\R{B}"),
        ])
        // a short label does not make the arrow shorter
        let font = MTFontManager.fontManager.defaultFont
        func width(_ latex: String) -> CGFloat {
            MTTypesetter.createLineForMathList(MTMathListBuilder.build(fromString: latex), font: font, style: .display)!.width
        }
        XCTAssertGreaterThanOrEqual(width("\\ce{A ->[a] B}"), width("\\ce{A -> B}") - 1)
    }

    func testStatesOfAggregationAndText() throws {
        check([
            ("H2(aq)", "\\R{H}_{2}\\mkern2.0mu(\\R{aq})"),
            ("CO3^2-_{(aq)}", "\\R{CO}_{3}{}^{2-}{}_{\\mkern1.0mu(\\R{aq})}"),
            ("NaOH(aq,$\\infty$)", "\\R{NaOH}\\mkern2.0mu(\\R{aq},\\infty )"),
            ("ZnS(\\ca$c$)", "\\R{ZnS}\\mkern2.0mu({\\sim }c)"),
            ("{Gluconic Acid} + H2O2", "\\R{Gluconic}\\  \\R{Acid}+\\R{H}_{2}\\R{O}_{2}"),
            ("X_{{red}}", "\\R{X}_{\\R{red}}"),
            ("A, B; C", "\\R{A},\\, \\R{B};\\, \\R{C}"),
            ("\\ca Fe", "{\\sim }\\R{Fe}"),
        ])
    }

    func testVariablesAndGreekLetters() throws {
        check([
            ("NO_x", "\\R{NO}_{x}"),
            ("Fe^n+", "\\R{Fe}^{n+}"),
            ("\\mu-Cl", "\\R{\\mu \\text{-}Cl}"),
            ("[Pt(\\eta^2-C2H4)Cl3]-", "[\\R{Pt}(\\R{\\eta }^{2}\\R{\\text{-}C}_{2}\\R{H}_{4})\\R{Cl}_{3}]^{-}"),
            ("\\beta +", "\\R{\\beta }^{+}"),
            ("\\gamma{} + \\nu_e", "\\R{\\gamma }+\\R{\\nu }_{e}"),
            ("Fe(CN)_{$\\frac{6}{2}$}", "\\R{Fe}(\\R{CN})_{\\frac{6}{2}}"),
            ("n-Pr", "n\\R{\\text{-}Pr}"),
            ("N-2", "\\R{N\\text{-}}2"),
            ("iPr", "\\R{iPr}"),
            ("1s^2-N", "1\\R{s}^{2}\\R{\\text{-}N}"),
            ("$cis${-}[PtCl2]", "cis\\R{\\text{-}}[\\R{PtCl}_{2}]"),
        ])
    }

    func testBonds() throws {
        check([
            ("C6H5-CHO", "\\R{C}_{6}\\R{H}_{5}<->\\R{CHO}"),
            ("A-B=C#D", "\\R{A}<->\\R{B}<=>\\R{C}<#>\\R{D}"),
            ("A\\bond{1}B\\bond{2}C\\bond{3}D", "\\R{A}<->\\R{B}<=>\\R{C}<#>\\R{D}"),
            ("A\\bond{~=}B", "\\R{A}<~-->\\R{B}"),
            ("A...B", "\\R{A}<...>\\R{B}"),
            ("-CH2-CH2-", "<->\\R{CH}_{2}<->\\R{CH}_{2}<->"),
            ("C6H5-O-", "\\R{C}_{6}\\R{H}_{5}<->\\R{O}^{-}"),
        ])
        for type in MTBond.BondType.allCases {
            XCTAssertEqual(written("A\\bond{\(type.rawValue)}B"), "\\R{A}<\(type.rawValue)>\\R{B}")
        }
    }

    func testCompoundsAndOperators() throws {
        let alum = "\\R{KCr}(\\R{SO}_{4})_{2}\\, {\\cdot }\\, 12\\, \\R{H}_{2}\\R{O}"
        check([
            ("KCr(SO4)2*12H2O", alum),
            ("KCr(SO4)2.12H2O", alum),
            ("KCr(SO4)2 * 12 H2O", alum),
            ("A + B - C", "\\R{A}+\\R{B}-\\R{C}"),
            ("A = B \\pm C", "\\R{A}=\\R{B}\\pm \\R{C}"),
            ("SO4^2- + Ba^2+ -> BaSO4 v", "\\R{SO}_{4}{}^{2-}+\\R{Ba}^{2+}\\longrightarrow \\R{BaSO}_{4}\\downarrow {}"),
            ("A v + B (^)", "\\R{A}\\downarrow {}+\\R{B}\\uparrow {}"),
        ])
    }

    func testDefectsAndRadicals() throws {
        check([
            ("OCO^{.-}", "\\R{OCO}^{\\mkern1.0mu{\\bullet }\\mkern1.0mu-}"),
            ("NO^*", "\\R{NO}^{{\\ast }}"),
            ("Li^x_{Li,1-2x}", "\\R{Li}^{{\\times }}_{\\R{Li},\\mkern1.0mu1-2x}"),
            ("O''_{i,x}", "\\R{O}^{\\prime \\prime }_{\\R{i},\\mkern1.0mux}"),
            ("$V$^{4'}_{Ti}", "V^{4\\prime }_{\\R{Ti}}"),
            ("V_{V,1}", "\\R{V}_{\\R{V},\\mkern1.0mu1}"),
        ])
    }

    func testNestedCommands() throws {
        check([
            ("$K = \\frac{[\\ce{Hg^2+}]}{2}$", "K=\\frac{[\\R{Hg}^{2+}]}{2}"),
            ("\\frac{[Hg^2+]}{[Hg]}", "\\frac{[\\R{Hg}^{2+}]}{[\\R{Hg}]}"),
            ("\\underset{red}{HgI2}", "\\underset{\\R{red}}{\\R{HgI}_{2}}"),
            ("\\textcolor{red}{H2O}", "\\textcolor{red}{\\R{H}_{2}\\R{O}}"),
        ])
    }

    func testScriptsAfterCommand() throws {
        let list = MTMathListBuilder.build(fromString: "x\\ce{SO4}^{2-}")
        XCTAssertEqual(MTMathListBuilder.mathListToString(list), "x\\mathrm{SO}^{2-}_{4}")
        XCTAssertEqual(MTMathListBuilder.build(fromString: "\\ce{}")?.atoms.count, 0)
        XCTAssertEqual(MTMathListBuilder.mathListToString(MTMathListBuilder.build(fromString: "\\frac\\ce{H2}2")),
                       "\\frac{\\mathrm{H}_{2}}{2}")
    }

    func testErrors() throws {
        for latex in ["\\ce", "\\ce H", "\\ce{H2O", "\\ce{A\\bond{x}B}", "\\ce{A\\bond B}", "\\ce{$x}", "\\ce{\\unknown}",
                      "\\ce{\\frac{a}}", "\\ce{$\\frac{$}", "\\ce{A \\\\ B}", "\\ce{X_{$\\unknown$}}"] {
            var error: NSError? = nil
            XCTAssertNil(MTMathListBuilder.build(fromString: latex, error: &error), latex)
            XCTAssertNotNil(error, latex)
        }
    }

    /// Whatever the input, the parser has to end.
    func testAnyCombinationOfTokens() throws {
        let tokens = ["A", "2", "^", "_", "+", "-", "=", " ", "(", ")", "'", ".", ",", "v", "{}", "$x$", "\\mu ", "->", "[", "]", "&", "é"]
        let font = MTFontManager.fontManager.defaultFont
        var failed = [String]()
        for a in tokens { for b in tokens { for c in tokens {
            let list = MTMathListBuilder.build(fromString: "\\ce{\(a)\(b)\(c)}")
            if list == nil || MTTypesetter.createLineForMathList(list!.finalized, font: font, style: .display) == nil {
                failed.append(a + b + c)
            }
        } } }
        XCTAssertEqual(failed, [])
    }

    func testDeepNesting() throws {
        for (open, close) in [("\\ce{", "}"), ("\\ce{A^{$\\ce{", "}$}}"), ("\\ce{{", "}}")] {
            let depth = open == "\\ce{" ? 3000 : 300
            let latex = String(repeating: open, count: depth) + "H2" + String(repeating: close, count: depth)
            XCTAssertNotNil(MTMathListBuilder.build(fromString: latex), open)
        }
    }

    func testLongReactionWraps() throws {
        let label = MTMathUILabel()
        label.fontSize = 20
        label.latex = "\\ce{CH4 + 2 O2 -> CO2 + 2 H2O + CH4 + 2 O2 -> CO2 + 2 H2O + CH4 + 2 O2 -> CO2 + 2 H2O}"
        let single = label.intrinsicContentSize
        label.preferredMaxLayoutWidth = single.width / 2
        XCTAssertLessThan(label.intrinsicContentSize.width, single.width)
        XCTAssertGreaterThan(label.intrinsicContentSize.height, 1.5 * single.height)
    }

    func testEveryFont() throws {
        for mathFont in MathFont.allCases {
            let font = MTFontManager.fontManager.font(withName: mathFont.rawValue, size: 20)
            for type in MTBond.BondType.allCases {
                let list = MTMathListBuilder.build(fromString: "\\ce{\\bond{\(type.rawValue)}}")
                let display = MTTypesetter.createLineForMathList(list, font: font, style: .display)!.subDisplays[0]
                XCTAssertGreaterThan(display.width, 10, "\(mathFont) \(type)")
                // the bond is centered on the math axis
                XCTAssertEqual((display.ascent - display.descent) / 2, font!.mathTable!.axisHeight, accuracy: 0.01, "\(mathFont) \(type)")
            }
        }
    }

    /// An explicit style also determines the distance between the parts of a fraction.
    func testFractionWithForcedStyle() throws {
        let font = MTFontManager.fontManager.defaultFont
        func height(_ latex: String) -> CGFloat {
            let display = MTTypesetter.createLineForMathList(MTMathListBuilder.build(fromString: latex), font: font, style: .display)!
            return display.ascent + display.descent
        }
        XCTAssertLessThan(height("\\genfrac{}{}{}{1}{1}{2}"), height("\\genfrac{}{}{}{0}{1}{2}"))
        XCTAssertEqual(height("\\genfrac{}{}{}{0}{1}{2}"), height("\\frac{1}{2}"), accuracy: 0.01)
    }
}
