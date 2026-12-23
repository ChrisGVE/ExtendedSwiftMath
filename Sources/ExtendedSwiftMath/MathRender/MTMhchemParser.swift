//
//  MTMhchemParser.swift
//  ExtendedSwiftMath
//
//  The notation of the LaTeX `mhchem` package: chemical formulas (\ce). Units (\pu) are in MTMhchemParser+Units.swift.
//

import Foundation

// MARK: - MTMhchemSource

/// The argument of a `\ce` or `\pu` command, shared by the parsers of its parts.
final class MTMhchemSource {

    let text: [Character]
    /// The first error that occurred.
    private(set) var error: NSError?
    /// For each opening brace the index of its closing one. The argument was read up to the brace
    /// that closes it, so its own braces are balanced.
    private let closingBraces: [Int: Int]
    /// What the commands in the formula mean.
    let tables: MTCommandTables
    /// What packages keep and the style of the formula around this one, for the parts that are written in TeX.
    var packageState = [String: Any]()
    var mathMode = MTMathListBuilder.MathMode.display

    init(_ string: String, tables: MTCommandTables = MTPackageRegistry.tables) {
        self.tables = tables
        var text = [Character]()
        for character in string {
            switch character {
            case "\u{2212}", "\u{2013}", "\u{2014}", "\u{2010}": text.append("-")
            case "\u{2026}": text.append(contentsOf: "...")
            // the micro and ohm signs, which not every font has
            case "\u{00B5}": text.append("\u{03BC}")
            case "\u{2126}": text.append("\u{03A9}")
            case "\n", "\r\n", "\r", "\t": text.append(" ")
            default: text.append(character)
            }
        }
        var closingBraces = [Int: Int]()
        var open = [Int]()
        var i = 0
        while i < text.count {
            switch text[i] {
            case "\\": i += 1 // skips an escaped brace
            case "{": open.append(i)
            case "}": if let start = open.popLast() { closingBraces[start] = i }
            default: break
            }
            i += 1
        }
        self.text = text
        self.closingBraces = closingBraces
    }

    func setError(_ code: MTParseErrors, _ message: String) {
        self.setError(NSError(domain: MTParseError, code: code.rawValue, userInfo: [NSLocalizedDescriptionKey: message]))
    }

    private func setError(_ error: NSError) {
        if self.error == nil { self.error = error }
    }

    /// The content of the group that starts at the index, without its braces.
    func group(at index: Int, before end: Int) -> Range<Int>? {
        guard index < end, text[index] == "{", let close = closingBraces[index], close < end else { return nil }
        return index + 1 ..< close
    }

    /// The content between the dollar sign at the index and the next one, which has to exist.
    func math(at index: Int, before end: Int) -> Range<Int>? {
        var i = index + 1
        while i < end {
            switch text[i] {
            case "$": return index + 1 ..< i
            case "\\": i += 1
            case "{": i = closingBraces[i] ?? i
            default: break
            }
            i += 1
        }
        setError(.characterNotFound, "Expected character not found: $")
        return nil
    }

    /// The content of the square brackets that start at the index.
    func brackets(at index: Int, before end: Int) -> Range<Int>? {
        guard index < end, text[index] == "[" else { return nil }
        var depth = 0
        var i = index
        while i < end {
            switch text[i] {
            case "\\": i += 1
            case "{": i = closingBraces[i] ?? i
            case "[": depth += 1
            case "]":
                depth -= 1
                if depth == 0 { return index + 1 ..< i }
            default: break
            }
            i += 1
        }
        return nil
    }

    /// Parses a part that is written in TeX instead of the chemical notation.
    func tex(_ range: Range<Int>) -> [MTMathAtom] {
        var builder = MTMathListBuilder(string: String(text[range]), tables: tables)
        builder.packageState = packageState
        builder.mathMode = mathMode
        let list = builder.buildInternal(false)
        if builder.hasCharacters {
            builder.setError(.mismatchBraces, message: "Mismatched braces: \(builder.string)")
        }
        if let error = builder.error {
            setError(error)
            return []
        }
        return list?.atoms ?? []
    }
}

// MARK: - MTMhchemParser

/// Turns a chemical formula into atoms.
///
/// The formula is read as a sequence of entities, such as `2 ^{14}_6C2^4-`: an amount, scripts in front, a base
/// and scripts behind it. The tokens fill the current entity, and `flush()` writes it to the list.
struct MTMhchemParser {

    /// What precedes the current entity.
    enum Context {
        /// Nothing, an operator, an arrow or a comma.
        case start
        case space
        /// An opening bracket or a hyphen.
        case inner
        case bond
        /// Another entity.
        case entity
    }

    struct Script {
        /// The content, without the braces around it.
        var range: Range<Int>
        var isBraced = false
        /// Signs and primes that follow the script and belong to it, such as the `+` of `^2+`.
        var suffix: [Character] = []
        /// The index after the script and its suffix.
        var end: Int
    }

    struct Entity {
        var amount = [MTMathAtom]()
        /// Whether a space follows the amount.
        var isAmountSpaced = false
        var superPrescript: Script?
        var subPrescript: Script?
        var base = [MTMathAtom]()
        var isOrbital = false
        var subScript: Script?
        var superScript: Script?
        /// Whether the superscript was written before the subscript.
        var isSuperFirst = false

        var hasPrescript: Bool { superPrescript != nil || subPrescript != nil }
        /// Whether there is anything that a script or a charge can be attached to.
        var hasBase: Bool { !base.isEmpty || subScript != nil || superScript != nil }
        var isAmountAtMost: Bool { !hasBase && !hasPrescript }
        var isEmpty: Bool { isAmountAtMost && amount.isEmpty }
    }

    let source: MTMhchemSource
    let end: Int
    private(set) var position: Int
    private var list = MTMathList()
    private var entity = Entity()
    private var context = Context.start
    /// A space was read that has to be written if another entity follows.
    private var isSpacePending = false
    /// The chain of entities began with a bond, so a `-` at its end is one as well (`-CH2-`).
    private var beganWithBond = false
    private var bracketDepth = 0

    init(source: MTMhchemSource, range: Range<Int>) {
        self.source = source
        self.position = range.lowerBound
        self.end = range.upperBound
    }

    /// Parses a formula.
    static func formula(_ source: MTMhchemSource, _ range: Range<Int>) -> MTMathList {
        MTStackGuard.run {
            var parser = MTMhchemParser(source: source, range: range)
            return parser.parse()
        }
    }

    private mutating func parse() -> MTMathList {
        while position < end && source.error == nil {
            self.parseToken()
        }
        self.flush()
        if list.atoms.last?.type == .binaryOperator {
            list.add(Self.emptyAtom())
        }
        return list
    }

    /// Reads one token. The order matters, because many characters have several meanings.
    private mutating func parseToken() {
        _ = self.parseSpace()
            || self.parseArrow()
            || self.parsePrecipitate()
            || self.parseWord()
            || self.parsePlusMinus()
            || self.parsePlus()
            || self.parseAmount()
            || self.parseOperator()
            || self.parseMinus()
            || self.parseLetters()
            || self.parseDigits()
            || self.parseDots()
            || self.parseStateOfAggregation()
            || self.parseBracket()
            || self.parseComma()
            || self.parseScript()
            || self.parseGroup()
            || self.parseCommand()
            || self.parseBond()
            || self.parseOther()
    }

    // MARK: Characters

    private func character(_ index: Int) -> Character? {
        index < end ? source.text[index] : nil
    }

    private func has(_ string: String, at index: Int) -> Bool {
        var i = index
        for c in string {
            guard character(i) == c else { return false }
            i += 1
        }
        return true
    }

    /// The index after the digits that start at the index.
    private func digitsEnd(_ index: Int) -> Int {
        var i = index
        while let c = character(i), c.isASCIIDigit { i += 1 }
        return i
    }

    private func isDigit(_ index: Int) -> Bool { character(index)?.isASCIIDigit ?? false }

    private func isLetter(_ index: Int) -> Bool { character(index)?.isASCIILetter ?? false }

    /// Whether the formula, a word or a bracket ends at the index.
    private func isDelimiter(_ index: Int) -> Bool {
        guard let c = character(index) else { return true }
        return " ,;)]}".contains(c)
    }

    /// Whether a capital letter follows, possibly after spaces.
    private func isBeforeCapital(_ index: Int) -> Bool {
        var i = index
        while character(i) == " " { i += 1 }
        return character(i)?.isASCIICapital ?? false
    }

    private mutating func skipSpaces() {
        while character(position) == " " { position += 1 }
    }

    // MARK: Writing

    static func emptyAtom() -> MTMathAtom { MTMathAtom(type: .ordinary, value: "") }

    static func symbol(_ name: String) -> MTMathAtom { MTCommandTables.base.atom(forSymbol: name)! }

    static func ordinarySymbol(_ name: String) -> MTMathAtom {
        MTMathAtom(type: .ordinary, value: symbol(name).nucleus)
    }

    private mutating func write(_ atoms: [MTMathAtom]) {
        for atom in atoms { list.add(atom) }
    }

    private mutating func write(_ atom: MTMathAtom) { list.add(atom) }

    private mutating func writePendingSpace() {
        if isSpacePending { self.write(Self.symbol(" ")) }
        isSpacePending = false
    }

    /// Writes the current entity and starts a new one. An amount is separated from what follows it, which is not
    /// necessarily part of the entity (`2(NH4)2S`).
    private mutating func flush(isAmountOfNext: Bool = false) {
        guard !entity.isEmpty else { return }
        self.writePendingSpace()
        var flushed = entity
        entity = Entity()
        context = .entity
        if !flushed.amount.isEmpty && flushed.hasPrescript && !flushed.hasBase {
            // only a number with an exponent
            flushed.base = flushed.amount
            flushed.amount = []
            flushed.superScript = flushed.superPrescript
            flushed.subScript = flushed.subPrescript
            flushed.superPrescript = nil
            flushed.subPrescript = nil
        }
        if !flushed.amount.isEmpty {
            self.write(flushed.amount)
            if flushed.hasBase || isAmountOfNext { self.write(MTMathSpace(space: 3)) }
        }
        self.writePrescripts(flushed)
        self.write(flushed.base)
        self.writeScripts(flushed)
    }

    private mutating func writePrescripts(_ entity: Entity) {
        let superList = entity.superPrescript.map { self.script($0, isSuper: true) }
        let subList = entity.subPrescript.map { self.script($0, isSuper: false) }
        guard superList != nil || subList != nil else { return }
        guard let superList = superList, let subList = subList else {
            let atom = Self.emptyAtom()
            atom.superScript = superList
            atom.subScript = subList
            self.write(atom)
            return
        }
        // The numbers are aligned on the right: the space of the wider one, and both to the left of its end.
        let space = Self.emptyAtom()
        let numbers = Self.emptyAtom()
        func phantom(_ list: MTMathList) -> MTMathList {
            let phantom = MTPhantom()
            phantom.phantomType = .horizontal
            phantom.innerList = MTMathList(list)
            return MTMathList(atom: phantom)
        }
        func overlap(_ list: MTMathList) -> MTMathList {
            let overlap = MTOverlap()
            overlap.overlapType = .left
            overlap.innerList = list
            return MTMathList(atom: overlap)
        }
        space.superScript = phantom(superList)
        space.subScript = phantom(subList)
        numbers.superScript = overlap(superList)
        numbers.subScript = overlap(subList)
        self.write([space, numbers])
    }

    private mutating func writeScripts(_ entity: Entity) {
        let superList = entity.superScript.map { self.script($0, isSuper: true) }
        let subList = entity.subScript.map { self.script($0, isSuper: false) }
        guard superList != nil || subList != nil else { return }

        /// The atom that takes the next script.
        func target(isNew: Bool) -> MTMathAtom {
            if !isNew, !entity.base.isEmpty, let last = list.atoms.last,
               last.isScriptAllowed(), last.superScript == nil, last.subScript == nil {
                return last
            }
            let atom = Self.emptyAtom()
            list.add(atom)
            return atom
        }
        let first = target(isNew: false)
        guard let superScript = entity.superScript, superList != nil && subList != nil else {
            first.superScript = superList
            first.subScript = subList
            return
        }
        // IUPAC recommends that a charge comes after the number of atoms and not above it.
        if !entity.isSuperFirst {
            first.subScript = subList
            target(isNew: true).superScript = superList
        } else if self.isOxidationNumber(superScript) {
            first.superScript = superList
            target(isNew: true).subScript = subList
        } else {
            first.superScript = superList
            first.subScript = subList
        }
    }

    /// Writes an operator or arrow, with an atom to its left if there is none that gives it its spacing.
    private mutating func writeOperator(_ atom: MTMathAtom) {
        self.flush()
        isSpacePending = false
        beganWithBond = false
        switch list.atoms.last(where: { $0.type != .space })?.type {
        case nil, .binaryOperator, .relation, .extensibleArrow, .open, .punctuation, .largeOperator:
            self.write(Self.emptyAtom())
        default: break
        }
        self.write(atom)
        context = .start
        self.skipSpaces()
    }

    private mutating func writeBond(_ type: MTBond.BondType) {
        if entity.isEmpty && context != .bond && context != .entity { beganWithBond = true }
        self.flush(isAmountOfNext: true)
        self.writePendingSpace()
        self.write(MTBond(type))
        context = .bond
    }

    private mutating func writeHyphen() {
        self.flush()
        self.writePendingSpace()
        self.write(Self.upright("-"))
        context = .inner
    }

    // MARK: Spaces, arrows and operators

    private mutating func parseSpace() -> Bool {
        guard character(position) == " " else { return false }
        self.skipSpaces()
        if !entity.hasBase {
            if entity.hasPrescript, let c = character(position), c.isASCIICapital || c == "\\" || c == "$" {
                return true
            }
            if !entity.amount.isEmpty && !entity.hasPrescript {
                entity.isAmountSpaced = true
                return true
            }
        }
        if entity.isEmpty && (context == .start || context == .inner) { return true }
        self.flush()
        isSpacePending = true
        beganWithBond = false
        context = .space
        return true
    }

    /// The arrows, longest first. Those without a symbol are always extensible ones.
    private static let arrows: [(text: String, symbol: String?, direction: MTExtensibleArrow.ArrowDirection)] = [
        ("<-->", nil, .rightLeftArrows),
        ("<=>>", nil, .rightEquilibrium),
        ("<<=>", nil, .leftEquilibrium),
        ("<->", "longleftrightarrow", .leftRight),
        ("<=>", nil, .equilibrium),
        ("->", "longrightarrow", .right),
        ("<-", "longleftarrow", .left),
        ("\u{2192}", "longrightarrow", .right),
        ("\u{27F6}", "longrightarrow", .right),
        ("\u{21CC}", nil, .equilibrium),
    ]

    private mutating func parseArrow() -> Bool {
        guard let c = character(position), "<-\u{2192}\u{27F6}\u{21CC}".contains(c),
              let arrow = Self.arrows.first(where: { self.has($0.text, at: position) }) else { return false }
        position += arrow.text.count
        var labels = [MTMathList]()
        while labels.count < 2, let label = source.brackets(at: position, before: end) {
            labels.append(Self.formula(source, label))
            position = label.upperBound + 1
        }
        if labels.isEmpty, let symbol = arrow.symbol {
            self.writeOperator(Self.symbol(symbol))
        } else {
            let atom = MTExtensibleArrow()
            atom.direction = arrow.direction
            atom.minimumLength = 28 // not shorter than an arrow without labels
            atom.overScript = labels.first
            atom.underScript = labels.count > 1 ? labels[1] : nil
            self.writeOperator(atom)
        }
        return true
    }

    /// `v` for a precipitate and `^` for a gas.
    private mutating func parsePrecipitate() -> Bool {
        guard entity.isEmpty else { return false }
        for (text, symbol) in [("(v)", "downarrow"), ("(^)", "uparrow"), ("v", "downarrow"), ("^", "uparrow")]
        where self.has(text, at: position) && self.isDelimiter(position + text.count) {
            position += text.count
            isSpacePending = false
            self.write([Self.symbol(symbol), Self.emptyAtom()])
            context = .entity
            return true
        }
        return false
    }

    private mutating func parsePlusMinus() -> Bool {
        guard entity.isAmountAtMost else { return false }
        for (text, symbol) in [("\\pm", "pm"), ("$\\pm$", "pm"), ("+-", "pm"), ("+/-", "pm"), ("\\approx", "approx")]
        where self.has(text, at: position) {
            if text.hasPrefix("\\") && self.isLetter(position + text.count) { continue }
            position += text.count
            self.writeOperator(Self.symbol(symbol))
            return true
        }
        return false
    }

    private mutating func parsePlus() -> Bool {
        guard character(position) == "+" else { return false }
        if entity.hasBase {
            self.addSign()
        } else if entity.isEmpty && (context == .start || context == .inner) && self.isDigit(position + 1) {
            return false // the sign of an amount
        } else {
            position += 1
            self.writeOperator(MTMathAtomFactory.atom(forCharacter: "+")!)
        }
        return true
    }

    /// `=`, `<`, `>` and `-` between entities. Within an entity they are bonds.
    private mutating func parseOperator() -> Bool {
        guard entity.isAmountAtMost, !(entity.isEmpty && context == .bond) else { return false }
        for text in ["<<", ">>", "=", "<", ">", "-"] where self.has(text, at: position) {
            let next = position + text.count
            guard next >= end || character(next) == " " || self.isDigit(next)
                    || (character(next) == "-" && self.isDigit(next + 1)) else { continue }
            position = next
            switch text {
            case "<<": self.writeOperator(Self.symbol("ll"))
            case ">>": self.writeOperator(Self.symbol("gg"))
            default:   self.writeOperator(MTMathAtomFactory.atom(forCharacter: text.first!)!)
            }
            return true
        }
        return false
    }

    // MARK: Charges, hyphens and bonds

    /// Adds the `+` or `-` at the current position to the superscript.
    private mutating func addSign() {
        if entity.superScript?.end == position {
            entity.superScript!.suffix.append(source.text[position])
            entity.superScript!.end += 1
        } else {
            self.setSuperScript(Script(range: position ..< position + 1, end: position + 1))
        }
        position += 1
    }

    private mutating func parseMinus() -> Bool {
        guard character(position) == "-" else { return false }
        let next = position + 1
        if !entity.hasBase {
            position = next
            if !entity.amount.isEmpty && !entity.isAmountSpaced && !entity.hasPrescript {
                self.writeHyphen()
            } else {
                self.writeBond(.single)
            }
        } else if self.isChargeEnd(next) {
            if beganWithBond || entity.superScript?.isBraced == true {
                position = next
                self.writeBond(.single)
            } else {
                self.addSign()
            }
        } else if self.isHyphen(before: next) {
            position = next
            // the letter of a prefix such as n-Pr
            if entity.base.count == 1, let c = entity.base[0].nucleus.first, c.isASCIILowercase {
                entity.base[0].fontStyle = .defaultStyle
            }
            self.writeHyphen()
        } else if let superScript = entity.superScript, superScript.end == position, self.isNumber(superScript) {
            self.addSign() // SO4^2-Ba
        } else {
            position = next
            self.writeBond(.single)
        }
        return true
    }

    /// Whether what follows a `-` shows that it is a charge.
    private func isChargeEnd(_ index: Int) -> Bool {
        guard !self.isDelimiter(index), let c = character(index) else { return true }
        if c == "_" || c == "/" { return true }
        // a state of aggregation
        guard c == "(" else { return false }
        var i = index + 1
        while let c = character(i), c.isASCIILowercase { i += 1 }
        return i > index + 1 && character(i) == ")"
    }

    private func isHyphen(before next: Int) -> Bool {
        let hasScripts = entity.subScript != nil || entity.superScript != nil
        if !hasScripts && self.isDigit(next) { return true }
        // the overlap of orbitals
        for orbital in ["sp", "s", "p", "d"] where self.has(orbital, at: next) {
            let i = next + orbital.count
            if !self.isLetter(i) && !self.isDigit(i) { return true }
        }
        if entity.isOrbital { return true }
        guard entity.base.count == 1, let c = entity.base[0].nucleus.first else { return false }
        return entity.base[0].type == .variable && !c.isASCIICapital
    }

    /// `=`, `#`, `<` and `>` within an entity.
    private mutating func parseBond() -> Bool {
        let type: MTBond.BondType
        switch character(position) {
        case "=":             type = .double
        case "#", "\u{2261}": type = .triple
        case "<":             type = .less
        case ">":             type = .greater
        default: return false
        }
        position += 1
        self.writeBond(type)
        return true
    }

    // MARK: Amounts and letters

    /// Words that would otherwise be read as an amount and an element.
    private static let words = ["pOH", "pH", "pC", "pK", "iPr", "iBu"]

    /// A word or an orbital, such as `1s` or `sp`.
    private mutating func parseWord() -> Bool {
        guard entity.isAmountAtMost else { return false }
        for word in Self.words where self.has(word, at: position) && !self.isLetter(position + word.count) {
            position += word.count
            entity.base = word.map { Self.upright($0) }
            return true
        }
        guard entity.isEmpty else { return false }
        let letters = self.digitsEnd(position)
        guard letters - position <= 2, let c = character(letters) else { return false }
        let orbitalEnd: Int
        if self.has("sp", at: letters) {
            orbitalEnd = letters + 2
        } else if letters > position && "spdfgh".contains(c) {
            orbitalEnd = letters + 1
        } else {
            return false
        }
        guard !self.isLetter(orbitalEnd) else { return false }
        entity.base = source.text[position ..< orbitalEnd].map { Self.upright($0) }
        entity.isOrbital = true
        position = orbitalEnd
        return true
    }

    private mutating func parseAmount() -> Bool {
        guard entity.isEmpty else { return false }
        var i = position
        var atoms = [MTMathAtom]()

        func addCharacters(_ range: Range<Int>) {
            for c in source.text[range] { atoms.append(Self.numberCharacter(c)) }
        }

        if self.has("(", at: i) { // (1/2)
            let slash = self.digitsEnd(i + 1)
            let close = self.digitsEnd(slash + 1)
            guard slash > i + 1, character(slash) == "/", close > slash + 1, character(close) == ")" else { return false }
            atoms.append(MTMathAtom(type: .open, value: "("))
            addCharacters(i + 1 ..< close)
            atoms.append(MTMathAtom(type: .close, value: ")"))
            i = close + 1
        } else if let c = character(i), c == "$" { // $n$
            guard let close = (i + 1 ..< end).first(where: { character($0) == "$" }),
                  self.isFormula(Array(source.text[i + 1 ..< close])) else { return false }
            atoms = source.tex(i + 1 ..< close)
            i = close + 1
        } else {
            if let c = character(i), c == "-" || c == "+" {
                guard context == .start || context == .inner else { return false }
                atoms.append(Self.numberCharacter(c))
                i += 1
            }
            let digits = self.digitsEnd(i)
            let isLetterAmount = digits == i && character(i)?.isASCIILowercase == true
            let numeratorEnd = isLetterAmount ? i + 1 : digits
            let denominatorEnd = self.digitsEnd(numeratorEnd + 1)
            if numeratorEnd > i, character(numeratorEnd) == "/", denominatorEnd > numeratorEnd + 1 {
                let fraction = MTFraction()
                fraction.forcedStyle = .script
                fraction.numerator = MTMathList(atoms: source.text[i ..< numeratorEnd].map { Self.numberCharacter($0) })
                fraction.denominator = MTMathList(atoms: source.text[numeratorEnd + 1 ..< denominatorEnd].map { Self.numberCharacter($0) })
                atoms.append(fraction)
                i = denominatorEnd
            } else if isLetterAmount {
                guard atoms.isEmpty, self.isBeforeCapital(i + 1) else { return false }
                addCharacters(i ..< i + 1)
                i += 1
            } else {
                var numberEnd = digits
                if let c = character(digits), c == "." || (c == "," && digits > i), self.isDigit(digits + 1) {
                    numberEnd = self.digitsEnd(digits + 1)
                }
                guard numberEnd > i else { return false }
                addCharacters(i ..< numberEnd)
                i = numberEnd
            }
            if !isLetterAmount, character(i)?.isASCIILowercase == true, self.isBeforeCapital(i + 1) { // 2n
                addCharacters(i ..< i + 1)
                i += 1
            }
        }
        entity.amount = atoms
        position = i
        return true
    }

    private static let greekLetters: Set<String> = [
        "alpha", "beta", "gamma", "delta", "epsilon", "varepsilon", "zeta", "eta", "theta", "vartheta", "iota", "kappa",
        "varkappa", "lambda", "mu", "nu", "xi", "omicron", "pi", "varpi", "rho", "varrho", "sigma", "varsigma", "tau",
        "upsilon", "phi", "varphi", "chi", "psi", "omega", "Gamma", "Delta", "Theta", "Lambda", "Xi", "Pi", "Sigma",
        "Upsilon", "Phi", "Psi", "Omega",
    ]

    /// Reads a letter, or the command of a Greek one with the spaces or the empty group that end it.
    static func letter(_ source: MTMhchemSource, at index: Int, before end: Int) -> (atom: MTMathAtom, end: Int)? {
        guard index < end else { return nil }
        let c = source.text[index]
        if c.isLetter || c == "?" || c == "@" { return (upright(c), index + 1) }
        guard c == "\\" else { return nil }
        var i = index + 1
        while i < end, source.text[i].isASCIILetter { i += 1 }
        let name = String(source.text[index + 1 ..< i])
        guard greekLetters.contains(name), let atom = source.tables.atom(forSymbol: name) else { return nil }
        atom.fontStyle = .roman
        if let group = source.group(at: i, before: end), group.isEmpty {
            i += 2
        } else {
            while i < end, source.text[i] == " " { i += 1 }
        }
        return (atom, i)
    }

    private mutating func parseLetters() -> Bool {
        guard var letter = Self.letter(source, at: position, before: end) else { return false }
        if let superScript = entity.superScript, self.isNumber(superScript) {
            // H^3HO: the number belongs to the next element
            entity.superScript = nil
            self.flush()
            self.write(MTMathSpace(space: 2))
            entity.superPrescript = superScript
        } else if entity.subScript != nil || entity.superScript != nil {
            self.flush()
        }
        while true {
            entity.base.append(letter.atom)
            position = letter.end
            guard let next = Self.letter(source, at: position, before: end) else { return true }
            letter = next
        }
    }

    private mutating func parseDigits() -> Bool {
        guard self.isDigit(position) else { return false }
        guard entity.hasBase, entity.subScript == nil else {
            // nothing it could be the number of, so it starts a new entity as an amount
            self.flush()
            return true
        }
        let digits = position ..< self.digitsEnd(position)
        self.setSubScript(Script(range: digits, end: digits.upperBound))
        position = digits.upperBound
        return true
    }

    // MARK: Dots, brackets and punctuation

    private mutating func parseDots() -> Bool {
        if self.has("...", at: position) {
            position += 3
            if entity.hasBase {
                self.writeBond(.threeDots)
            } else {
                self.flush()
                self.writePendingSpace()
                self.write(Self.symbol("ldots"))
                context = .entity
            }
            return true
        }
        // an addition compound
        guard let c = character(position), ".*\u{00B7}\u{2022}\u{22C5}".contains(c) else { return false }
        position += 1
        self.flush()
        isSpacePending = false
        beganWithBond = false
        self.write([MTMathSpace(space: 3), Self.ordinarySymbol("cdot"), MTMathSpace(space: 3)])
        context = .start
        self.skipSpaces()
        return true
    }

    private mutating func parseStateOfAggregation() -> Bool {
        guard let content = self.stateOfAggregation(at: position, before: end), self.isDelimiter(content.upperBound + 1) else {
            return false
        }
        self.flush()
        isSpacePending = false
        self.write(MTMathSpace(space: 2))
        self.write(MTMathAtom(type: .open, value: "("))
        self.write(self.text(content, isMath: true))
        self.write(MTMathAtom(type: .close, value: ")"))
        position = content.upperBound + 1
        context = .entity
        return true
    }

    private mutating func parseBracket() -> Bool {
        guard let c = character(position) else { return false }
        let isEscaped = c == "\\"
        guard let bracket = isEscaped ? character(position + 1) : c else { return false }
        switch (bracket, isEscaped) {
        case ("(", false), ("[", false), ("{", true):
            self.flush(isAmountOfNext: true)
            self.writePendingSpace()
            self.write(MTMathAtom(type: .open, value: String(bracket)))
            bracketDepth += 1
            context = .inner
        case (")", false), ("]", false), ("}", true):
            self.flush()
            isSpacePending = false
            entity.base = [MTMathAtom(type: .close, value: String(bracket))]
            bracketDepth -= 1
        default: return false
        }
        position += isEscaped ? 2 : 1
        return true
    }

    private mutating func parseComma() -> Bool {
        guard let c = character(position), c == "," || c == ";" else { return false }
        position += 1
        self.flush()
        isSpacePending = false
        beganWithBond = false
        self.write(MTMathAtom(type: .punctuation, value: String(c)))
        if character(position) == " " && bracketDepth <= 0 {
            self.write(MTMathSpace(space: 3)) // in addition to the space that follows punctuation
        }
        self.skipSpaces()
        context = .start
        return true
    }

    // MARK: Scripts

    private mutating func setSuperScript(_ script: Script) {
        if entity.superScript != nil {
            self.flush()
            entity.base = [Self.emptyAtom()]
        }
        entity.superScript = script
        entity.isSuperFirst = entity.subScript == nil
    }

    private mutating func setSubScript(_ script: Script) {
        if entity.subScript != nil {
            self.flush()
            entity.base = [Self.emptyAtom()]
        }
        entity.subScript = script
    }

    private mutating func parseScript() -> Bool {
        guard let c = character(position) else { return false }
        if c == "'" {
            if entity.superScript?.end == position && entity.superScript?.isBraced == false {
                self.addSign()
                return true
            }
            if !entity.hasBase { // 5'
                entity.base = entity.amount.isEmpty ? [Self.emptyAtom()] : entity.amount
                entity.amount = []
            }
            self.setSuperScript(Script(range: position ..< position + 1, end: position + 1))
            position += 1
            return true
        }
        guard c == "^" || c == "_" else { return false }
        position += 1
        guard let script = self.scriptArgument(at: position, before: end, isSuper: c == "^") else { return true }
        position = script.end
        switch (entity.hasBase, c == "^") {
        case (true, true):   self.setSuperScript(script)
        case (true, false):  self.setSubScript(script)
        case (false, true):  entity.superPrescript = script
        case (false, false): entity.subPrescript = script
        }
        return true
    }

    // MARK: Groups and commands

    private mutating func parseGroup() -> Bool {
        if let group = source.group(at: position, before: end) {
            position = group.upperBound + 1
            if group.isEmpty {
                // ends the entity
                self.flush()
                if character(position) == "^" && !list.atoms.isEmpty { self.write(MTMathSpace(space: 2)) }
            } else if group.count == 1 && source.text[group.lowerBound] == "-" {
                self.writeHyphen()
            } else {
                self.addToBase(self.text(group))
            }
            return true
        }
        guard character(position) == "$" else { return false }
        guard let math = source.math(at: position, before: end) else { return true } // an error
        position = math.upperBound + 1
        self.flushBase()
        self.addToBase(source.tex(math))
        return true
    }

    private mutating func flushBase() {
        if entity.hasBase { self.flush() }
    }

    private mutating func addToBase(_ atoms: [MTMathAtom]) {
        if entity.subScript != nil || entity.superScript != nil { self.flush() }
        entity.base.append(contentsOf: atoms)
    }

    private mutating func parseCommand() -> Bool {
        guard character(position) == "\\" else { return false }
        let command = self.command(at: position, before: end)
        position = command.end
        guard let first = command.atoms.first else { return true }
        if first is MTBond {
            // written as a bond, so that what follows it is read accordingly
            self.writeBond((first as! MTBond).bondType)
        } else if command.name == "ca" {
            self.flush()
            self.writePendingSpace()
            self.write(first)
            context = .inner
        } else if command.atoms.count == 1 && (first.type == .relation || first.type == .binaryOperator) {
            self.writeOperator(first)
        } else if command.atoms.allSatisfy({ $0.type == .space }) {
            self.flush()
            isSpacePending = false
            self.write(command.atoms)
        } else {
            self.addToBase(command.atoms)
        }
        return true
    }

    private mutating func parseOther() -> Bool {
        let c = source.text[position]
        position += 1
        self.flush()
        if c == "~" {
            isSpacePending = true
            context = .space
        } else {
            self.writePendingSpace()
            self.write(Self.upright(c))
            context = .inner
        }
        return true
    }
}

// MARK: - Characters

extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) && isASCII }
    var isASCIILowercase: Bool { ("a"..."z").contains(self) && isASCII }
    var isASCIICapital: Bool { ("A"..."Z").contains(self) && isASCII }
    var isASCIILetter: Bool { isASCIILowercase || isASCIICapital }
}
