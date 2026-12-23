//
//  MTMathListBuilder+Physics.swift
//  ExtendedSwiftMath
//
//  The commands of the LaTeX `physics` and `braket` packages.
//

import Foundation

public extension MTPackage {

    /// The LaTeX `physics` package: Dirac notation, absolute values, vectors and derivatives.
    ///
    /// Its `\qty`, for brackets that grow with the content, is not part of this one. `\qty` is the command of `siunitx`.
    static let physics = MTPackage(builtIn: "physics", commands: [
        "bra": bra, "ket": ket, "braket": braketCommand,
        "abs": absolute, "Abs": absolute, "abs*": absolute,
        "norm": norm, "Norm": norm, "norm*": norm,
        "vb": boldVector, "vb*": boldVector,
        "va": arrowVector, "va*": arrowVector,
        "vu": unitVector, "vu*": unitVector,
        "dv": derivative, "dv*": derivative, "pdv": derivative, "pdv*": derivative,
    ])

    /// The commands of the LaTeX `braket` package whose bars grow with the content.
    static let braket = MTPackage(builtIn: "braket", commands: ["Bra": bra, "Ket": ket, "Braket": braketCommand])

    private static let bra = Command.atom { builder, _ in builder.delimited("langle", builder.buildInternal(true), "|") }
    private static let ket = Command.atom { builder, _ in builder.delimited("|", builder.buildInternal(true), "rangle") }
    private static let braketCommand = Command.atom { $0.braket(stretchesBar: $1 == "Braket") }
    private static let absolute = Command.atom { $0.barred("|", command: $1) }
    private static let norm = Command.atom { $0.barred("||", command: $1) }
    private static let boldVector = Command.list { $0.boldArgument(command: $1) }
    private static let arrowVector = Command.atom { $0.boldAccent("vec", command: $1) }
    private static let unitVector = Command.atom { $0.boldAccent("hat", command: $1) }
    private static let derivative = Command.atom { $0.derivative($1) }
}

extension MTMathListBuilder {

    // MARK: - Delimiters

    /// The argument between two bars. The starred commands use bars of a fixed size.
    fileprivate mutating func barred(_ bar: String, command: String) -> MTMathAtom? {
        guard let content = self.requiredArgument(of: command) else { return nil }
        return self.delimited(bar, content, bar, stretches: !command.hasSuffix("*"))
    }

    /// `\braket{a}{b}` is ⟨a|b⟩. With one argument, `\braket{a|b}` is ⟨a|b⟩ too, and
    /// `\braket{a}` is ⟨a|a⟩. The bars of `\Braket` grow with the content.
    fileprivate mutating func braket(stretchesBar: Bool) -> MTMathAtom? {
        let first = self.buildInternal(true)
        let second = self.bracedArgument()
        if self.error != nil { return nil }

        let content = MTMathList()
        if let first = first { content.append(first) }
        if let second = second {
            content.add(MTMathAtom(type: .ordinary, value: "|"))
            content.append(second)
        } else if let first = first, !first.atoms.isEmpty, !first.atoms.contains(where: { Self.isBar($0) }) {
            content.add(MTMathAtom(type: .ordinary, value: "|"))
            content.append(MTMathList(first))
        }

        let inner = self.delimited("langle", content, "rangle")
        if stretchesBar {
            let list = MTMathList()
            for atom in content.atoms {
                if Self.isBar(atom) {
                    let bar = MTCommandTables.base.boundary(forDelimiter: "|")!
                    inner.middleDelimiters.append((index: list.atoms.count, delimiter: bar))
                } else {
                    list.add(atom)
                }
            }
            inner.innerList = list
        }
        return inner
    }

    private static func isBar(_ atom: MTMathAtom) -> Bool {
        atom.nucleus == "|" && atom.superScript == nil && atom.subScript == nil
    }

    // MARK: - Vectors

    /// A bold argument. The starred command uses bold italic.
    fileprivate mutating func boldArgument(command: String) -> MTMathList? {
        let oldFontStyle = self.currentFontStyle
        let oldSpacesAllowed = self.spacesAllowed
        self.currentFontStyle = command.hasSuffix("*") ? .boldItalic : .bold
        self.spacesAllowed = false
        defer {
            self.currentFontStyle = oldFontStyle
            self.spacesAllowed = oldSpacesAllowed
        }
        return self.buildInternal(true)
    }

    /// A bold argument under an accent. The starred commands use bold italic.
    fileprivate mutating func boldAccent(_ name: String, command: String) -> MTMathAtom? {
        let oldFontStyle = self.currentFontStyle
        self.currentFontStyle = command.hasSuffix("*") ? .boldItalic : .bold
        defer { self.currentFontStyle = oldFontStyle }
        guard let content = self.requiredArgument(of: command) else { return nil }
        let accent = MTCommandTables.base.accent(withName: name)
        accent?.innerList = content
        return accent
    }

    // MARK: - Derivatives

    /// `\dv{x}`, `\dv{f}{x}`, `\dv[n]{f}{x}` and the same for `\pdv`, which also takes
    /// `\pdv{f}{x}{y}` for a mixed derivative. The starred commands are written on one line.
    fileprivate mutating func derivative(_ command: String) -> MTMathAtom? {
        let isPartial = command.hasPrefix("p")

        var order = self.optionalArgument()
        guard let first = self.requiredArgument(of: command) else { return nil }
        let variable = self.bracedArgument()
        let secondVariable = isPartial && variable != nil ? self.bracedArgument() : nil
        if self.error != nil { return nil }

        if secondVariable != nil {
            order = MTMathList(atoms: [MTMathAtomFactory.atom(forCharacter: "2")!])
        }

        var variables: [(MTMathList, order: MTMathList?)] = [(variable ?? first, secondVariable == nil ? order : nil)]
        if let secondVariable = secondVariable { variables.append((secondVariable, nil)) }
        let frac = Self.derivative(isPartial: isPartial, order: order, of: variable == nil ? MTMathList() : first, by: variables)
        guard command.hasSuffix("*") else { return frac }

        let inner = MTInner()
        inner.innerList = MTMathList()
        inner.innerList!.append(frac.numerator!)
        inner.innerList!.add(MTMathAtomFactory.atom(forCharacter: "/"))
        inner.innerList!.append(frac.denominator!)
        return inner
    }

    /// The fraction of a derivative. Each variable has its own order.
    static func derivative(isPartial: Bool, order: MTMathList?, of function: MTMathList,
                           by variables: [(MTMathList, order: MTMathList?)]) -> MTFraction {
        let frac = MTFraction()
        frac.numerator = MTMathList(atom: Self.differential(isPartial: isPartial))
        frac.numerator!.atoms[0].superScript = order
        frac.numerator!.append(function)

        let denominator = MTMathList()
        for (variable, order) in variables {
            denominator.add(Self.differential(isPartial: isPartial))
            denominator.append(variable)
            if let order = order { Self.addSuperscript(MTMathList(order), to: denominator) }
        }
        frac.denominator = denominator
        return frac
    }

    /// The upright d of a derivative, or ∂ for a partial one.
    private static func differential(isPartial: Bool) -> MTMathAtom {
        if isPartial { return MTCommandTables.base.atom(forSymbol: "partial")! }
        let atom = MTMathAtomFactory.atom(forCharacter: "d")!
        atom.fontStyle = .roman
        return atom
    }

    /// Adds a superscript to the last atom, or after it if it cannot take one.
    private static func addSuperscript(_ superscript: MTMathList?, to list: MTMathList) {
        if let last = list.atoms.last, last.superScript == nil, last.isScriptAllowed() {
            last.superScript = superscript
        } else {
            let atom = MTMathAtom(type: .ordinary, value: "")
            atom.superScript = superscript
            list.add(atom)
        }
    }
}
