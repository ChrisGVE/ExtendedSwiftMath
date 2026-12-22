//
//  MTMhchemParser+Scripts.swift
//  ExtendedSwiftMath
//
//  The parts of a chemical formula that are not entities: scripts, text and commands.
//

import Foundation

extension MTMhchemParser {

    // MARK: Atoms

    /// The atom of a character in upright type. It has no spacing of its own.
    static func upright(_ character: Character) -> MTMathAtom {
        let atom: MTMathAtom
        if character.isASCIIDigit {
            return MTMathAtom(type: .number, value: String(character))
        } else if character.isASCIILetter {
            atom = MTMathAtom(type: .variable, value: String(character))
        } else {
            atom = MTMathAtom(type: .ordinary, value: String(character))
        }
        atom.fontStyle = .roman
        return atom
    }

    /// The atom of a character that is part of a number. Letters are variables there.
    static func numberCharacter(_ character: Character) -> MTMathAtom {
        switch character {
        case "-": return MTMathAtom(type: .ordinary, value: "\u{2212}")
        case "+", ",", "/": return MTMathAtom(type: .ordinary, value: String(character))
        default: return MTMathAtomFactory.atom(forCharacter: character) ?? emptyAtom()
        }
    }

    // MARK: Recognizing content

    /// Whether the text is a mathematical expression, such as `x` or `2n+1`, and not a word.
    func isFormula(_ text: [Character]) -> Bool {
        var hasLetter = false
        var isAfterLetter = false
        for c in text {
            if c.isASCIILowercase {
                if isAfterLetter { return false }
                hasLetter = true
            } else if !c.isASCIIDigit && !" +-,.()".contains(c) {
                return false
            }
            isAfterLetter = c.isASCIILowercase
        }
        // a letter in brackets is a state of aggregation
        return hasLetter && !(text.count == 3 && text.first == "(" && text.last == ")")
    }

    func isNumber(_ script: Script) -> Bool {
        script.suffix.isEmpty && !script.range.isEmpty && source.text[script.range].allSatisfy { $0.isASCIIDigit }
    }

    func isOxidationNumber(_ script: Script) -> Bool {
        guard script.suffix.isEmpty else { return false }
        var text = source.text[script.range]
        if text.count == 2 && text.first == "\u{00B1}" && text.last == "0" { return true }
        if let sign = text.first, sign == "+" || sign == "-" { text.removeFirst() }
        return !text.isEmpty && text.allSatisfy { "IVX".contains($0) }
    }

    /// The content of the brackets at the index if it is a state of aggregation: up to three lowercase letters,
    /// possibly with more after a comma, or something in math.
    func stateOfAggregation(at index: Int, before end: Int) -> Range<Int>? {
        let text = source.text
        guard index + 1 < end, text[index] == "(" else { return nil }
        var i = index + 1
        while i < end && text[i].isASCIILowercase { i += 1 }
        let letters = i - index - 1
        guard i < end, letters <= 3 else { return nil }
        if letters > 0 {
            guard text[i] == ")" || text[i] == "," else { return nil }
        } else {
            let isApproximate = i + 2 < end && text[i ... i + 2] == ["\\", "c", "a"]
            guard text[i] == "$" || isApproximate else { return nil }
        }
        while i < end && text[i] != ")" {
            if text[i] == "(" { return nil }
            if text[i] == "$" {
                guard let math = source.math(at: i, before: end) else { return nil }
                i = math.upperBound
            }
            i += 1
        }
        return i < end ? index + 1 ..< i : nil
    }

    // MARK: Scripts

    /// The argument of `^` or `_`: a group, something in math, a command, a number or a single character.
    func scriptArgument(at index: Int, before end: Int, isSuper: Bool) -> Script? {
        guard index < end else { return nil }
        let text = source.text
        if let group = source.group(at: index, before: end) {
            return Script(range: group, isBraced: true, end: group.upperBound + 1)
        }
        switch text[index] {
        case " ": return nil
        case "$":
            guard let math = source.math(at: index, before: end) else { return nil }
            return Script(range: index ..< math.upperBound + 1, end: math.upperBound + 1)
        case "\\":
            let commandEnd = self.commandEnd(at: index, before: end).end
            return Script(range: index ..< commandEnd, end: commandEnd)
        default:
            var i = index
            if !isSuper && "+-".contains(text[i]) && i + 1 < end && text[i + 1].isASCIIDigit { i += 1 }
            while i < end && text[i].isASCIIDigit { i += 1 }
            if i == index { i += 1 }
            return Script(range: index ..< i, end: i)
        }
    }

    func script(_ script: Script, isSuper: Bool) -> MTMathList {
        MTStackGuard.run { self.makeScript(script, isSuper: isSuper) }
    }

    private func makeScript(_ script: Script, isSuper: Bool) -> MTMathList {
        let text = source.text
        let end = script.range.upperBound
        let list = MTMathList()
        if isSuper && script.suffix.isEmpty && Array(text[script.range]) == ["x"] {
            list.add(Self.ordinarySymbol("times")) // a neutral charge in the notation for defects
            return list
        }
        if !isSuper && self.stateOfAggregation(at: script.range.lowerBound, before: end) != nil {
            list.add(MTMathSpace(space: 1))
        }
        /// Whether the letters up to the next comma are variables.
        func isItalic(from start: Int) -> Bool {
            let part = Array(text[start ..< end].prefix { $0 != "," })
            if !isSuper && part == ["i"] { return false } // an interstitial site
            return self.isFormula(part)
        }

        var italic = isItalic(from: script.range.lowerBound)
        var i = script.range.lowerBound
        while i < end && source.error == nil {
            let c = text[i]
            var next = i + 1
            switch c {
            case "{":
                if let group = source.group(at: i, before: end) {
                    for atom in self.text(group) { list.add(atom) }
                    next = group.upperBound + 1
                }
            case "$":
                if let math = source.math(at: i, before: end) {
                    for atom in source.tex(math) { list.add(atom) }
                    next = math.upperBound + 1
                }
            case "\\":
                if let letter = Self.letter(source, at: i, before: end) {
                    list.add(letter.atom)
                    next = letter.end
                } else {
                    let command = self.command(at: i, before: end)
                    for atom in command.atoms { list.add(atom) }
                    next = command.end
                }
            case "^", "_":
                if let argument = self.scriptArgument(at: next, before: end, isSuper: c == "^") {
                    var target = list.atoms.last ?? Self.emptyAtom()
                    if list.atoms.isEmpty || !target.isScriptAllowed()
                        || (c == "^" ? target.superScript : target.subScript) != nil {
                        target = Self.emptyAtom()
                        list.add(target)
                    }
                    let nested = self.script(argument, isSuper: c == "^")
                    if c == "^" { target.superScript = nested } else { target.subScript = nested }
                    next = argument.end
                }
            case ",":
                list.add(MTMathAtom(type: .punctuation, value: ","))
                list.add(MTMathSpace(space: 1))
                italic = isItalic(from: next)
            case ".":
                if text[i ..< end].starts(with: "...") {
                    list.add(Self.symbol("ldots"))
                    next = i + 3
                } else if !isSuper || (next < end && text[next].isASCIIDigit) {
                    list.add(Self.numberCharacter(c))
                } else { // a radical
                    list.add(MTMathSpace(space: 1))
                    list.add(Self.ordinarySymbol("bullet"))
                    list.add(MTMathSpace(space: 1))
                }
            case " ":
                if i > script.range.lowerBound && next < end { list.add(Self.symbol(" ")) }
            default:
                list.add(self.scriptCharacter(c, isItalic: italic))
            }
            i = next
        }
        for c in script.suffix { list.add(self.scriptCharacter(c, isItalic: false)) }
        return list
    }

    private func scriptCharacter(_ character: Character, isItalic: Bool) -> MTMathAtom {
        switch character {
        case "'": return Self.symbol("prime")
        case "*": return Self.ordinarySymbol("ast")
        case "-", "+", "=", "<", ">", "(", ")", "[", "]":
            return MTMathAtomFactory.atom(forCharacter: character)!
        default:
            return isItalic ? Self.numberCharacter(character) : Self.upright(character)
        }
    }

    // MARK: Text

    /// The atoms of upright text. It can contain math between dollar signs. In math the comma is followed by a space.
    func text(_ range: Range<Int>, isMath: Bool = false) -> [MTMathAtom] {
        MTStackGuard.run { self.makeText(range, isMath: isMath) }
    }

    private func makeText(_ range: Range<Int>, isMath: Bool) -> [MTMathAtom] {
        let end = range.upperBound
        var atoms = [MTMathAtom]()
        var i = range.lowerBound
        while i < end && source.error == nil {
            let c = source.text[i]
            var next = i + 1
            if let group = source.group(at: i, before: end) {
                atoms += self.text(group, isMath: isMath)
                next = group.upperBound + 1
            } else if c == "$" {
                if let math = source.math(at: i, before: end) {
                    atoms += source.tex(math)
                    next = math.upperBound + 1
                }
            } else if c == "\\" {
                let command = self.command(at: i, before: end)
                atoms += command.atoms
                next = command.end
            } else if c == " " {
                atoms.append(Self.symbol(" "))
            } else if c == "," && isMath {
                atoms.append(MTMathAtom(type: .punctuation, value: ","))
            } else {
                atoms.append(Self.upright(c))
            }
            i = next
        }
        return atoms
    }

    // MARK: Commands

    /// The name of the command at the index, and the index after it and the groups directly behind it.
    func commandEnd(at index: Int, before end: Int) -> (name: String, groups: [Range<Int>], end: Int) {
        var i = index + 1
        while i < end && source.text[i].isASCIILetter { i += 1 }
        if i == index + 1 && i < end { i += 1 } // a command of one other character, such as \,
        let name = String(source.text[index + 1 ..< i])
        var groups = [Range<Int>]()
        guard name.first?.isASCIILetter == true else { return (name, groups, i) }
        // the optional argument of \sqrt or \xrightarrow
        if let option = source.brackets(at: i, before: end), source.group(at: option.upperBound + 1, before: end) != nil {
            i = option.upperBound + 1
        }
        while let group = source.group(at: i, before: end) {
            groups.append(group)
            i = group.upperBound + 1
        }
        return (name, groups, i)
    }

    /// The commands whose arguments are formulas as well, with the number of arguments.
    private static let formulaCommands = ["ce": 1, "frac": 2, "overset": 2, "underset": 2, "color": 2, "textcolor": 2]

    /// Reads the command at the index. Commands that `mhchem` does not define are TeX.
    func command(at index: Int, before end: Int) -> (name: String, atoms: [MTMathAtom], end: Int) {
        var (name, groups, commandEnd) = self.commandEnd(at: index, before: end)
        if groups.isEmpty && name.first?.isASCIILetter == true {
            while commandEnd < end && source.text[commandEnd] == " " { commandEnd += 1 }
        }
        if name == "\\" {
            source.setError(.invalidCommand, "\\\\ is not allowed in \\ce and \\pu")
            return (name, [], commandEnd)
        }
        if name == "ca" {
            return (name, [Self.ordinarySymbol("sim")], commandEnd)
        }
        let count = name == "bond" ? 1 : Self.formulaCommands[name]
        guard let count = count else {
            return (name, source.tex(index ..< commandEnd), commandEnd)
        }
        guard groups.count >= count else {
            source.setError(.invalidCommand, "Missing argument for \\\(name)")
            return (name, [], commandEnd)
        }
        commandEnd = groups[count - 1].upperBound + 1

        func formula(_ i: Int) -> MTMathList { Self.formula(source, groups[i]) }
        func string(_ i: Int) -> String {
            String(source.text[groups[i]]).trimmingCharacters(in: .whitespaces)
        }
        let atom: MTMathAtom
        switch name {
        case "ce":
            return (name, formula(0).atoms, commandEnd)
        case "bond":
            guard let type = MTBond.BondType(notation: string(0)) else {
                source.setError(.invalidCommand, "Unknown bond type: \(string(0))")
                return (name, [], commandEnd)
            }
            atom = MTBond(type)
        case "frac":
            let fraction = MTFraction()
            fraction.numerator = formula(0)
            fraction.denominator = formula(1)
            atom = fraction
        case "color":
            let color = MTMathColor()
            color.colorString = string(0)
            color.innerList = formula(1)
            atom = color
        case "textcolor":
            let color = MTMathTextColor()
            color.colorString = string(0)
            color.innerList = formula(1)
            atom = color
        default:
            let overUnder = MTOverUnder()
            if name == "overset" { overUnder.over = formula(0) } else { overUnder.under = formula(0) }
            overUnder.base = formula(1)
            atom = overUnder
        }
        return (name, [atom], commandEnd)
    }
}
