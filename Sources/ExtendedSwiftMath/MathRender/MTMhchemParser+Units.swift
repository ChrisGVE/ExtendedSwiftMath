//
//  MTMhchemParser+Units.swift
//  ExtendedSwiftMath
//
//  The notation of the LaTeX `mhchem` package: physical units (\pu).
//

import Foundation

/// Turns a physical quantity such as `1.2e3 kJ//mol` into atoms.
///
/// A quantity is a number, which can be a range or have an uncertainty, followed by units. Either part can be
/// missing. An operator such as `=` after the units starts another quantity. A line can only break behind such an
/// operator.
struct MTMhchemUnitParser {

    /// The units between two `//`, divided by single slashes.
    private struct Side {
        var segments: [[MTMathAtom]] = [[]]
        /// Whether a slash needs space around it, because there is a product next to it.
        var hasProduct = false

        var isEmpty: Bool { segments.count == 1 && segments[0].isEmpty }
        var last: MTMathAtom? { segments[segments.count - 1].last }

        mutating func add(_ atoms: [MTMathAtom]) { segments[segments.count - 1] += atoms }

        var atoms: [MTMathAtom] {
            var atoms = segments[0]
            for segment in segments.dropFirst() {
                if hasProduct && !atoms.isEmpty { atoms.append(MTMathSpace(space: 3)) }
                atoms.append(MTMhchemParser.numberCharacter("/"))
                if hasProduct { atoms.append(MTMathSpace(space: 3)) }
                atoms += segment
            }
            return atoms
        }
    }

    let source: MTMhchemSource
    let end: Int
    var position: Int
    /// Reads the parts that are the same as in formulas: text and commands.
    let formula: MTMhchemParser
    var atoms = [MTMathAtom]()

    private init(source: MTMhchemSource, range: Range<Int>) {
        self.source = source
        self.position = range.lowerBound
        self.end = range.upperBound
        self.formula = MTMhchemParser(source: source, range: range)
    }

    /// Parses a quantity.
    static func quantity(_ source: MTMhchemSource, _ range: Range<Int>) -> MTMathList {
        var parser = MTMhchemUnitParser(source: source, range: range)
        var lineGroup = MTLineGroup()
        while parser.position < parser.end && source.error == nil {
            let start = parser.atoms.count
            let number = parser.parseNumbers()
            parser.parseUnits(after: number)
            // The operators between two quantities stay with the first one
            var isBetweenQuantities = start > 0
            for atom in parser.atoms[start...] {
                if isBetweenQuantities && atom.type != .relation && atom.type != .binaryOperator {
                    isBetweenQuantities = false
                    lineGroup = MTLineGroup()
                }
                atom.lineGroup = lineGroup
            }
        }
        if parser.atoms.last?.type == .binaryOperator {
            parser.atoms.append(MTMhchemParser.emptyAtom())
            parser.atoms.last?.lineGroup = lineGroup
        }
        return MTMathList(atoms: parser.atoms)
    }

    // MARK: Characters

    func character(_ index: Int) -> Character? {
        index < end ? source.text[index] : nil
    }

    func has(_ string: String, at index: Int) -> Bool {
        index + string.count <= end && source.text[index...].starts(with: string)
    }

    func isDigit(_ index: Int) -> Bool { character(index)?.isASCIIDigit ?? false }

    func digitsEnd(_ index: Int) -> Int {
        var i = index
        while self.isDigit(i) { i += 1 }
        return i
    }

    func spacesEnd(_ index: Int) -> Int {
        var i = index
        while character(i) == " " || character(i) == "~" { i += 1 }
        return i
    }

    /// Whether a number without a sign starts at the index.
    func isNumber(at index: Int) -> Bool {
        self.isDigit(index) || (character(index) == "." && self.isDigit(index + 1))
    }

    /// The index after the first of the texts that is at the index. The name of a command has to end there.
    func end(ofAny texts: [String], at index: Int) -> Int? {
        for text in texts where self.has(text, at: index) {
            let next = index + text.count
            guard text.hasPrefix("\\") else { return next }
            if character(next)?.isASCIILetter != true { return self.spacesEnd(next) }
        }
        return nil
    }

    // MARK: Units

    /// Reads the units up to the end or an operator.
    private mutating func parseUnits(after number: Int?) {
        let start = position
        position = self.spacesEnd(position)
        guard position < end else { return }
        var numerator: ArraySlice<MTMathAtom> = []
        if let number = number {
            if self.has("//", at: position) { // 1//2
                numerator = atoms[number...]
                atoms.removeSubrange(number...)
            } else if !(position == start && self.isWithoutSpace(at: position)) {
                atoms.append(MTMhchemParser.symbol(" "))
            }
        }

        var sides = [Side()]
        sides[0].add(Array(numerator))
        var isSpacePending = false
        while let c = character(position), source.error == nil, self.operatorSymbol(at: position) == nil {
            if c == " " || c == "~" {
                position += 1
                isSpacePending = true
            } else if c == "/" {
                let isFraction = character(position + 1) == "/"
                position = self.spacesEnd(position + (isFraction ? 2 : 1))
                if isFraction { sides.append(Side()) } else { sides[sides.count - 1].segments.append([]) }
                isSpacePending = false
            } else if let dotEnd = self.end(ofAny: Self.dots + ["."], at: position) {
                position = self.spacesEnd(dotEnd)
                self.addDot(c, to: &sides[sides.count - 1])
                isSpacePending = false
            } else {
                if isSpacePending && c != "'" && sides[sides.count - 1].last != nil {
                    sides[sides.count - 1].add([MTMathSpace(space: 3)])
                    sides[sides.count - 1].hasProduct = true
                }
                isSpacePending = self.parseUnit(c, to: &sides[sides.count - 1])
            }
        }
        atoms += Self.fraction(sides)
    }

    /// Whether what directly follows a number is not separated from it: a slash, and the units of angles.
    private func isWithoutSpace(at index: Int) -> Bool {
        if character(index) == "/" || character(index) == "'" { return true }
        guard let next = self.degreeEnd(at: index) else { return false }
        return character(next)?.isLetter != true
    }

    /// Adds a multiplication dot. A period at the end is only a period.
    private func addDot(_ character: Character, to side: inout Side) {
        if position < end && side.last != nil {
            side.add([MTMathSpace(space: 1), MTMhchemParser.ordinarySymbol("cdot"), MTMathSpace(space: 1)])
            side.hasProduct = true
        } else {
            side.add([character == "." ? MTMhchemParser.upright(".") : MTMhchemParser.ordinarySymbol("cdot")])
        }
    }

    /// Reads a part of a unit. Returns whether a space has to separate it from the next one.
    private mutating func parseUnit(_ c: Character, to side: inout Side) -> Bool {
        if let degreeEnd = self.degreeEnd(at: position) {
            side.add([MTMhchemParser.upright("\u{00B0}")])
            position = degreeEnd
        } else if let exponentEnd = self.plainExponentEnd(at: position, after: side.last) {
            let exponent = source.text[position ..< exponentEnd].map { MTMhchemParser.numberCharacter($0) }
            side.last!.superScript = MTMathList(atoms: exponent)
            position = exponentEnd
        } else if self.isDigit(position), let (digits, end) = self.number(at: position) {
            side.add(digits)
            position = end
            return true
        } else if let letter = MTMhchemParser.letter(source, at: position, before: end) {
            side.add([letter.atom])
            position = letter.end
        } else if let group = source.group(at: position, before: end) {
            side.add(formula.text(group))
            position = group.upperBound + 1
        } else {
            self.parseSymbol(c, to: &side)
        }
        return false
    }

    private mutating func parseSymbol(_ c: Character, to side: inout Side) {
        switch c {
        case "^":
            if let exponent = self.exponent(at: position) {
                self.scriptTarget(in: &side, where: { $0.superScript == nil }).superScript = exponent.list
                position = exponent.end
            } else {
                position += 1
            }
        case "_":
            position += 1
            guard let argument = formula.scriptArgument(at: position, before: end, isSuper: false) else { return }
            let name = formula.text(argument.range)
            self.scriptTarget(in: &side, where: { $0.subScript == nil }).subScript = MTMathList(atoms: name)
            position = argument.end
        case "'":
            var primes = [MTMathAtom]()
            while character(position) == "'" {
                primes.append(MTMhchemParser.symbol("prime"))
                position += 1
            }
            self.scriptTarget(in: &side, where: { $0.superScript == nil }).superScript = MTMathList(atoms: primes)
        case "$":
            guard let math = source.math(at: position, before: end) else { return } // an error
            side.add(source.tex(math))
            position = math.upperBound + 1
        case "\\":
            let command = formula.command(at: position, before: end)
            side.add(command.atoms)
            position = command.end
        case "(", "[", ")", "]":
            side.add([MTMathAtom(type: c == "(" || c == "[" ? .open : .close, value: String(c))])
            position += 1
        default:
            side.add([MTMhchemParser.upright(c)])
            position += 1
        }
    }

    /// The index after an exponent that is written without `^`, as in `mm2` and `mol-1`.
    private func plainExponentEnd(at index: Int, after base: MTMathAtom?) -> Int? {
        guard let base = base, base.isScriptAllowed(), base.superScript == nil,
              base.type == .close || base.nucleus.last?.isLetter == true else { return nil }
        let isSigned = character(index) == "-" || character(index) == "+"
        let digits = isSigned ? index + 1 : index
        return self.isDigit(digits) ? self.digitsEnd(digits) : nil
    }

    /// The last atom if it can take the script, or else a new one.
    private func scriptTarget(in side: inout Side, where isFree: (MTMathAtom) -> Bool) -> MTMathAtom {
        if let last = side.last, last.isScriptAllowed(), isFree(last) { return last }
        let atom = MTMhchemParser.emptyAtom()
        side.add([atom])
        return atom
    }

    /// `a//b//c` is `a` over the fraction of `b` and `c`.
    private static func fraction(_ sides: [Side]) -> [MTMathAtom] {
        var atoms = sides[sides.count - 1].atoms
        for side in sides.dropLast().reversed() {
            let fraction = MTFraction()
            fraction.forcedStyle = .script
            fraction.numerator = MTMathList(atoms: side.atoms)
            fraction.denominator = MTMathList(atoms: atoms)
            atoms = [fraction]
        }
        return atoms
    }
}
