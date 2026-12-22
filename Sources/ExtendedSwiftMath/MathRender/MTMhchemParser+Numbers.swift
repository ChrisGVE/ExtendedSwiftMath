//
//  MTMhchemParser+Numbers.swift
//  ExtendedSwiftMath
//
//  The numbers of a physical quantity (\pu), and the operators between them.
//

import Foundation

extension MTMhchemUnitParser {

    // MARK: Operators

    /// Operators that cannot be part of a unit, with the names of their symbols.
    private static let operators: [(texts: [String], symbol: String)] = [
        (["\\pm", "$\\pm$", "+/-", "+-", "\u{00B1}"], "pm"),
        (["\\times", "\u{00D7}"], "times"),
        (["\\approx", "\u{2248}"], "approx"),
        (["\\sim", "\\ca"], "sim"),
        (["\\leq", "\\le", "\u{2264}"], "leq"),
        (["\\geq", "\\ge", "\u{2265}"], "geq"),
        (["<"], "<"),
        ([">"], ">"),
        (["="], "="),
    ]

    /// Multiplication signs that are only operators between numbers. Elsewhere they are part of the units.
    private static let numberOperators: [(texts: [String], symbol: String)] = [
        (["x"], "times"),
        (dots, "cdot"),
    ]

    static let dots = ["*", "\\cdot", "\u{00B7}", "\u{22C5}", "\u{2022}"]

    func operatorSymbol(at index: Int) -> (symbol: String, end: Int)? {
        for (texts, symbol) in Self.operators {
            if let end = self.end(ofAny: texts, at: index) { return (symbol, end) }
        }
        return nil
    }

    /// Writes an operator. Without anything to its left it is a sign, which has no space around it.
    private mutating func writeOperator(_ symbol: String) {
        let atom = symbol.count == 1 ? MTMathAtomFactory.atom(forCharacter: symbol.first!)! : MTMhchemParser.symbol(symbol)
        if atom.type == .binaryOperator {
            switch atoms.last?.type {
            case nil, .open, .relation, .binaryOperator: atom.type = .ordinary
            default: break
            }
        }
        atoms.append(atom)
    }

    // MARK: Numbers

    /// Reads the numbers and the operators between them. Returns where the last number starts in `atoms`, if there
    /// is a number before the units.
    mutating func parseNumbers() -> Int? {
        var number: Int?
        var bracketDepth = 0
        while source.error == nil {
            let start = self.spacesEnd(position)
            guard let c = character(start) else { break }
            if let found = self.operatorSymbol(at: start) {
                self.writeOperator(found.symbol)
                position = self.spacesEnd(found.end)
                number = nil
            } else if number == nil {
                if let (digits, end) = self.number(at: start) {
                    number = atoms.count
                    atoms += digits
                    position = end
                } else if c == "(" && (self.isNumber(at: start + 1) || self.isSignedNumber(at: start + 1)) {
                    atoms.append(MTMathAtom(type: .open, value: "("))
                    bracketDepth += 1
                    position = start + 1
                } else if self.isSignedNumber(at: start) {
                    atoms.append(MTMhchemParser.numberCharacter(c))
                    position = start + 1
                } else {
                    break
                }
            } else if c == ")" && bracketDepth > 0 {
                atoms.append(MTMathAtom(type: .close, value: ")"))
                bracketDepth -= 1
                position = start + 1
            } else if let found = self.operatorBetweenNumbers(at: start) {
                self.writeOperator(found.symbol)
                position = found.end
                number = nil
            } else if c == "/" && start == position && self.isDigit(start + 1) {
                atoms.append(MTMhchemParser.numberCharacter(c))
                position = start + 1
                number = nil
            } else {
                break
            }
        }
        return number
    }

    private func isSignedNumber(at index: Int) -> Bool {
        (character(index) == "-" || character(index) == "+") && self.isNumber(at: index + 1)
    }

    /// The operator at the index if another number follows it.
    private func operatorBetweenNumbers(at index: Int) -> (symbol: String, end: Int)? {
        var found: (symbol: String, end: Int)?
        if let c = character(index), c == "-" || c == "+" {
            found = (String(c), index + 1)
        }
        for (texts, symbol) in Self.numberOperators where found == nil {
            if let end = self.end(ofAny: texts, at: index) { found = (symbol, end) }
        }
        guard let (symbol, end) = found else { return nil }
        let next = self.spacesEnd(end)
        return self.isNumber(at: next) || self.isSignedNumber(at: next) ? (symbol, next) : nil
    }

    /// The number at the index, with its uncertainty and its power of ten: `1.234(5)e6`. Math between dollar signs
    /// is a number if a space separates it from the units.
    func number(at index: Int) -> (atoms: [MTMathAtom], end: Int)? {
        if character(index) == "$" {
            guard let math = source.math(at: index, before: end), character(math.upperBound + 1) == " " else { return nil }
            return (source.tex(math), math.upperBound + 1)
        }
        guard self.isNumber(at: index) else {
            return self.powerOfTen(at: index, hasFactor: false)
        }
        var (atoms, i) = self.decimalNumber(at: index)
        if character(i) == "(" && self.isNumber(at: i + 1) {
            let uncertainty = self.decimalNumber(at: i + 1)
            if character(uncertainty.end) == ")" {
                atoms.append(MTMathAtom(type: .open, value: "("))
                atoms += uncertainty.atoms
                atoms.append(MTMathAtom(type: .close, value: ")"))
                i = uncertainty.end + 1
            }
        }
        if let power = self.powerOfTen(at: i, hasFactor: true) {
            atoms += power.atoms
            i = power.end
        } else if self.degreeEnd(at: i) == nil, let exponent = self.exponent(at: i) {
            let base = atoms[atoms.count - 1]
            base.superScript = exponent.list
            i = exponent.end
        }
        return (atoms, i)
    }

    /// The digits at the index, in groups of three if there are more than four on a side of the decimal sign. Groups
    /// that are already separated by spaces are recognized as well.
    private func decimalNumber(at index: Int) -> (atoms: [MTMathAtom], end: Int) {
        var i = self.digitsEnd(index)
        var integer = Array(source.text[index ..< i])
        if 1 ... 3 ~= integer.count {
            while character(i) == " " && self.digitsEnd(i + 1) == i + 4 {
                integer += source.text[i + 1 ..< i + 4]
                i += 4
            }
        }
        var parts = [integer]
        var signs = [Character]()
        while let c = character(i), c == "." || c == ",", self.isDigit(i + 1) {
            let partEnd = self.digitsEnd(i + 1)
            signs.append(c)
            parts.append(Array(source.text[i + 1 ..< partEnd]))
            i = partEnd
        }

        var atoms = [MTMathAtom]()
        for (n, digits) in parts.enumerated() {
            if n > 0 { atoms.append(MTMhchemParser.numberCharacter(signs[n - 1])) }
            // several signs, as in 1,234,567, already separate the groups
            let isGrouped = digits.count > 4 && signs.count <= 1
            for (k, digit) in digits.enumerated() {
                if isGrouped && k > 0 && (n == 0 ? digits.count - k : k) % 3 == 0 {
                    atoms.append(MTMathSpace(space: 2))
                }
                atoms.append(MTMhchemParser.numberCharacter(digit))
            }
        }
        return (atoms, i)
    }

    /// `e3` and `E3`, which are written with a dot and a cross.
    private func powerOfTen(at index: Int, hasFactor: Bool) -> (atoms: [MTMathAtom], end: Int)? {
        guard let c = character(index), c == "e" || c == "E" else { return nil }
        let isSigned = character(index + 1) == "-" || character(index + 1) == "+"
        let exponentEnd = self.digitsEnd(index + (isSigned ? 2 : 1))
        guard self.isDigit(exponentEnd - 1), exponentEnd > index + 1 else { return nil }
        let ten = "10".map { MTMhchemParser.numberCharacter($0) }
        ten[1].superScript = MTMathList(atoms: source.text[index + 1 ..< exponentEnd].map { MTMhchemParser.numberCharacter($0) })
        return ((hasFactor ? [MTMhchemParser.symbol(c == "e" ? "cdot" : "times")] : []) + ten, exponentEnd)
    }

    /// The exponent after the `^` at the index: a group, something in math, a command, a number or a character.
    func exponent(at index: Int) -> (list: MTMathList, end: Int)? {
        guard character(index) == "^", let c = character(index + 1), c != " " else { return nil }
        let start = index + 1
        if let group = source.group(at: start, before: end) {
            return (MTMathList(atoms: source.tex(group)), group.upperBound + 1)
        }
        if c == "$" {
            guard let math = source.math(at: start, before: end) else { return nil }
            return (MTMathList(atoms: source.tex(math)), math.upperBound + 1)
        }
        if c == "\\" {
            let command = formula.command(at: start, before: end)
            return (MTMathList(atoms: command.atoms), command.end)
        }
        let exponentEnd = max(start + 1, self.digitsEnd(c == "-" || c == "+" ? start + 1 : start))
        return (MTMathList(atoms: source.text[start ..< exponentEnd].map { MTMhchemParser.numberCharacter($0) }), exponentEnd)
    }

    /// The index after a degree sign in one of its notations.
    func degreeEnd(at index: Int) -> Int? {
        self.end(ofAny: ["\u{00B0}", "\\degree", "^\u{00B0}", "^{\\circ}", "^{\\degree}", "^{o}", "^o"], at: index)
            ?? (character(index) == "^" ? self.end(ofAny: ["\\circ", "\\degree"], at: index + 1) : nil)
    }
}
