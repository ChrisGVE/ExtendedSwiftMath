//
//  MTMathListBuilder+Physics.swift
//  ExtendedSwiftMath
//
//  Commands of the LaTeX `physics` package (and `\Bra`, `\Ket`, `\Braket` of `braket`).
//

import Foundation

extension MTMathListBuilder {

    /// Builds the atom for a command of the `physics` package.
    /// Returns nil without setting an error when the command is not one of them, and nil
    /// with the error set when its arguments are missing.
    mutating func physicsAtom(forCommand command: String) -> MTMathAtom? {
        switch command {
        case "bra", "Bra":
            return self.delimited("langle", self.buildInternal(true), "|")
        case "ket", "Ket":
            return self.delimited("|", self.buildInternal(true), "rangle")
        case "braket", "Braket":
            return self.braket(stretchesBar: command == "Braket")
        case "abs", "Abs", "abs*":
            guard let content = self.requiredArgument(of: command) else { return nil }
            return self.delimited("|", content, "|", stretches: command != "abs*")
        case "norm", "Norm", "norm*":
            guard let content = self.requiredArgument(of: command) else { return nil }
            return self.delimited("||", content, "||", stretches: command != "norm*")
        case "va", "va*":
            return self.boldAccent("vec", command: command)
        case "vu", "vu*":
            return self.boldAccent("hat", command: command)
        case "dv", "dv*", "pdv", "pdv*":
            return self.derivative(command)
        default:
            return nil
        }
    }

    // MARK: - Arguments

    /// Whether the next character other than a space is `character`. Consumes only the spaces.
    private mutating func nextIs(_ character: Character) -> Bool {
        while self.hasCharacters && self.string[self.currentCharIndex] == " " {
            _ = self.getNextCharacter()
        }
        return self.hasCharacters && self.string[self.currentCharIndex] == character
    }

    /// Reads an argument, and sets an error if there is none.
    private mutating func requiredArgument(of command: String) -> MTMathList? {
        if self.nextIs("}") || !self.hasCharacters {
            self.setError(.invalidCommand, message: "Missing argument for \\\(command)")
            return nil
        }
        return self.buildInternal(true)
    }

    /// Reads an argument only if it is in braces, as `physics` does for its optional ones.
    private mutating func bracedArgument() -> MTMathList? {
        self.nextIs("{") ? self.buildInternal(true) : nil
    }

    // MARK: - Delimiters

    /// Puts the content between two delimiters. They grow with the content if `stretches`.
    private func delimited(_ left: String, _ content: MTMathList?, _ right: String, stretches: Bool = true) -> MTInner {
        let inner = MTInner()
        let leftBoundary = MTMathAtomFactory.boundary(forDelimiter: left)
        let rightBoundary = MTMathAtomFactory.boundary(forDelimiter: right)
        if stretches {
            inner.leftBoundary = leftBoundary
            inner.rightBoundary = rightBoundary
            inner.innerList = content
        } else {
            let list = MTMathList()
            list.add(MTMathAtom(type: .open, value: leftBoundary!.nucleus))
            if let content = content { list.append(content) }
            list.add(MTMathAtom(type: .close, value: rightBoundary!.nucleus))
            inner.innerList = list
        }
        return inner
    }

    /// `\braket{a}{b}` is ⟨a|b⟩. With one argument, `\braket{a|b}` is ⟨a|b⟩ too, and
    /// `\braket{a}` is ⟨a|a⟩. The bars of `\Braket` grow with the content.
    private mutating func braket(stretchesBar: Bool) -> MTMathAtom? {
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
                    let bar = MTMathAtomFactory.boundary(forDelimiter: "|")!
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

    /// A bold argument under an accent. The starred commands use bold italic.
    private mutating func boldAccent(_ name: String, command: String) -> MTMathAtom? {
        let oldFontStyle = self.currentFontStyle
        self.currentFontStyle = command.hasSuffix("*") ? .boldItalic : .bold
        defer { self.currentFontStyle = oldFontStyle }
        guard let content = self.requiredArgument(of: command) else { return nil }
        let accent = MTMathAtomFactory.accent(withName: name)
        accent?.innerList = content
        return accent
    }

    // MARK: - Derivatives

    /// `\dv{x}`, `\dv{f}{x}`, `\dv[n]{f}{x}` and the same for `\pdv`, which also takes
    /// `\pdv{f}{x}{y}` for a mixed derivative. The starred commands are written on one line.
    private mutating func derivative(_ command: String) -> MTMathAtom? {
        let isPartial = command.hasPrefix("p")

        var order: MTMathList? = nil
        if self.nextIs("[") {
            _ = self.getNextCharacter()
            order = self.buildInternal(false, stopChar: "]")
        }
        guard let first = self.requiredArgument(of: command) else { return nil }
        let variable = self.bracedArgument()
        let secondVariable = isPartial && variable != nil ? self.bracedArgument() : nil
        if self.error != nil { return nil }

        if secondVariable != nil {
            order = MTMathList(atoms: [MTMathAtomFactory.atom(forCharacter: "2")!])
        }

        let numerator = MTMathList()
        numerator.add(Self.differential(isPartial: isPartial))
        numerator.atoms[0].superScript = order
        if variable != nil { numerator.append(first) }

        let denominator = MTMathList()
        denominator.add(Self.differential(isPartial: isPartial))
        denominator.append(variable ?? first)
        if let secondVariable = secondVariable {
            denominator.add(Self.differential(isPartial: isPartial))
            denominator.append(secondVariable)
        } else if let order = order {
            Self.addSuperscript(MTMathList(order), to: denominator)
        }

        if command.hasSuffix("*") {
            let inner = MTInner()
            numerator.add(MTMathAtomFactory.atom(forCharacter: "/"))
            numerator.append(denominator)
            inner.innerList = numerator
            return inner
        }
        let frac = MTFraction()
        frac.numerator = numerator
        frac.denominator = denominator
        return frac
    }

    /// The upright d of a derivative, or ∂ for a partial one.
    private static func differential(isPartial: Bool) -> MTMathAtom {
        if isPartial { return MTMathAtomFactory.atom(forLatexSymbol: "partial")! }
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
