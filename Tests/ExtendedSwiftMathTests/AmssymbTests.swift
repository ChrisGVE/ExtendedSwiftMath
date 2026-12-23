import XCTest
@testable import ExtendedSwiftMath

/// Tests that the symbols of the LaTeX `amssymb` package are complete.
final class AmssymbTests: XCTestCase {

    /// The commands of `amssymb` 3.01, by the class that the package gives them. `\square` is missing because it is the
    /// placeholder here, which looks the same.
    private let symbols: [(type: MTMathAtomType, names: String)] = [
        (.relation, """
            Bumpeq Doteq Lleftarrow Lsh Rrightarrow Rsh Subset Supset Vdash Vvdash approxeq backepsilon backsim backsimeq because \
            between blacktriangleleft blacktriangleright bumpeq circeq circlearrowleft circlearrowright curlyeqprec curlyeqsucc \
            curvearrowleft curvearrowright dasharrow dashleftarrow dashrightarrow doteqdot downdownarrows downharpoonleft \
            downharpoonright eqcirc eqsim eqslantgtr eqslantless fallingdotseq geqq geqslant ggg gggtr gnapprox gneq gneqq gnsim \
            gtrapprox gtreqless gtreqqless gtrless gtrsim gvertneqq leadsto leftarrowtail leftleftarrows leftrightarrows \
            leftrightharpoons leftrightsquigarrow leqq leqslant lessapprox lesseqgtr lesseqqgtr lessgtr lesssim lll llless lnapprox \
            lneq lneqq lnsim looparrowleft looparrowright lvertneqq multimap nLeftarrow nLeftrightarrow nRightarrow nVDash nVdash \
            ncong ngeq ngeqq ngeqslant ngtr nleftarrow nleftrightarrow nleq nleqq nleqslant nless nmid nparallel nprec npreceq \
            nrightarrow nshortmid nshortparallel nsim nsubseteq nsubseteqq nsucc nsucceq nsupseteq nsupseteqq ntriangleleft \
            ntrianglelefteq ntriangleright ntrianglerighteq nvDash nvdash pitchfork precapprox preccurlyeq precnapprox precneqq \
            precnsim precsim restriction rightarrowtail rightleftarrows rightleftharpoons rightrightarrows rightsquigarrow \
            risingdotseq shortmid shortparallel smallfrown smallsmile sqsubset sqsupset subseteqq subsetneq subsetneqq succapprox \
            succcurlyeq succnapprox succneqq succnsim succsim supseteqq supsetneq supsetneqq therefore thickapprox thicksim \
            trianglelefteq triangleq trianglerighteq twoheadleftarrow twoheadrightarrow upharpoonleft upharpoonright upuparrows \
            vDash varpropto varsubsetneq varsubsetneqq varsupsetneq varsupsetneqq vartriangle vartriangleleft vartriangleright
            """),
        (.binaryOperator, """
            Cap Cup barwedge boxdot boxminus boxplus boxtimes centerdot circledast circledcirc circleddash curlyvee curlywedge \
            divideontimes dotplus doublebarwedge doublecap doublecup gtrdot intercal leftthreetimes lessdot lhd ltimes rhd \
            rightthreetimes rtimes smallsetminus unlhd unrhd veebar
            """),
        (.ordinary, """
            Bbbk Box Diamond Finv Game angle backprime beth bigstar blacklozenge blacksquare blacktriangle blacktriangledown \
            checkmark circledR circledS complement daleth diagdown diagup digamma eth gimel hbar hslash lozenge maltese measuredangle mho \
            nexists sphericalangle triangledown varkappa varnothing yen
            """),
        (.open, "ulcorner llcorner"),
        (.close, "urcorner lrcorner"),
    ]

    func testEverySymbolIsKnown() throws {
        for (type, names) in symbols {
            for name in names.split(separator: " ") {
                var error: NSError? = nil
                let list = MTMathListBuilder.build(fromString: "\\\(name)", error: &error)
                XCTAssertNil(error, "\(name)")
                XCTAssertEqual(list?.atoms.first?.type, type, "\(name)")
            }
        }
    }

    /// Several commands can share a symbol, so the command can change, but not what it stands for.
    func testSymbolsSurviveWriting() throws {
        for name in symbols.flatMap({ $0.names.split(separator: " ") }) {
            let atom = try XCTUnwrap(MTMathListBuilder.build(fromString: "\\\(name)")?.atoms.first, "\(name)")
            let latex = MTMathListBuilder.mathListToString(MTMathList(atom: atom))
            let again = try XCTUnwrap(MTMathListBuilder.build(fromString: latex)?.atoms.first, latex)
            XCTAssertEqual(again.nucleus, atom.nucleus, "\(name) was written as \(latex)")
            XCTAssertEqual(again.type, atom.type, "\(name) was written as \(latex)")
        }
    }

    func testCodePoints() throws {
        for (name, nucleus) in [("blacktriangle", "\u{25B2}"), ("blacksquare", "\u{25A0}"), ("lozenge", "\u{25CA}"),
                                ("bigstar", "\u{2605}"), ("twoheadrightarrow", "\u{21A0}"), ("rightleftharpoons", "\u{21CC}"),
                                ("lessgtr", "\u{2276}"), ("therefore", "\u{2234}"), ("trianglelefteq", "\u{22B4}"),
                                ("nleqq", "\u{2266}\u{0338}"), ("Cup", "\u{22D3}"), ("hslash", "\u{210F}")] {
            XCTAssertEqual(MTMathListBuilder.build(fromString: "\\\(name)")?.atoms.first?.nucleus, nucleus, name)
        }
    }

    /// Both pairs used to share a code point, so a negated slanted inequality was drawn and written as another relation.
    func testNegatedSlantedInequalitiesAreTheirOwnSymbols() throws {
        for (slanted, other) in [("nleqslant", "lneq"), ("ngeqslant", "gneq")] {
            for name in [slanted, other] {
                let list = MTMathListBuilder.build(fromString: "\\\(name)")
                XCTAssertEqual(MTMathListBuilder.mathListToString(list), "\\\(name) ")
            }
        }
    }

    func testEverySymbolIsDrawn() throws {
        for mathFont in [MathFont.latinModernFont, .firaFont, .xitsFont] {
            let font = MTFontManager.fontManager.font(withName: mathFont.rawValue, size: 20)
            for name in symbols.flatMap({ $0.names.split(separator: " ") }) {
                let display = MTTypesetter.createLineForMathList(MTMathListBuilder.build(fromString: "\\\(name)"), font: font, style: .display)
                XCTAssertGreaterThan(display?.width ?? 0, 1, "\(name) in \(mathFont)")
            }
        }
    }
}
