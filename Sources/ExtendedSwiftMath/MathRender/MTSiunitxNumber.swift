//
//  MTSiunitxNumber.swift
//  ExtendedSwiftMath
//
//  The numbers of the LaTeX `siunitx` package.
//

import Foundation

/// A number in parts. The digits stay text, so that none of them is lost, however many there are.
struct MTSiunitxNumber {

    /// An uncertainty in units of the last digit of the number, without zeros in front.
    enum Uncertainty {
        case symmetric(String)
        case asymmetric(plus: String, minus: String)

        fileprivate func map(_ change: (String) -> String) -> Uncertainty {
            switch self {
            case .symmetric(let digits): return .symmetric(change(digits))
            case .asymmetric(let plus, let minus): return .asymmetric(plus: change(plus), minus: change(minus))
            }
        }
    }

    /// A relation in front of the number, as a character or a command.
    var comparator = ""
    /// `+`, `-`, `\pm` or `\mp`.
    var sign = ""
    /// The digits in front of the decimal marker. Empty if there is only an exponent.
    var integer = ""
    var decimals = ""
    /// Whether to write the decimal marker of a number like `10.` that has no decimals.
    var keepsDecimalMarker = false
    var uncertainties = [Uncertainty]()
    var exponentSign = ""
    /// The digits of the exponent. Empty if there is none.
    var exponent = ""

    /// More digits than this are not added to a number.
    private static let maximumAddedDigits = 1000

    private static func zeros(_ count: Int) throws -> String {
        guard count <= maximumAddedDigits else { throw MTSiunitxError("A number of siunitx would need too many digits") }
        return String(repeating: "0", count: max(count, 0))
    }

    fileprivate static func isZero(_ digits: String) -> Bool { digits.allSatisfy { $0 == "0" } }

    fileprivate static func withoutLeadingZeros(_ digits: String) -> String { String(digits.drop { $0 == "0" }) }

    fileprivate var isZero: Bool { !integer.isEmpty && Self.isZero(integer) && Self.isZero(decimals) }
}

// MARK: - Reading

extension MTSiunitxNumber {

    /// Reads a number such as `<-1.23(4)e5`. Returns nil if the text is empty.
    static func read(_ text: String, options: MTSiunitxOptions) throws -> MTSiunitxNumber? {
        let tokens = self.normalized(self.tokens(in: text), ignoring: Set(self.tokens(in: options.inputIgnore)))
        if tokens.isEmpty { return nil }
        guard let number = MTSiunitxNumberReader(options: options).number(tokens[...]) else {
            throw MTSiunitxError("Invalid number '\(text)'")
        }
        return number
    }

    /// Reads a complex number such as `1+2i` or `1+i2`. One of its two parts can be missing, and the exponent belongs
    /// to both. Returns nil for both parts if the text is empty.
    static func readComplex(_ text: String, options: MTSiunitxOptions) throws -> (real: MTSiunitxNumber?, imaginary: MTSiunitxNumber?) {
        let tokens = self.normalized(self.tokens(in: text), ignoring: Set(self.tokens(in: options.inputIgnore)))
        if tokens.isEmpty { return (nil, nil) }
        guard let number = MTSiunitxNumberReader(options: options).complexNumber(tokens[...]) else {
            throw MTSiunitxError("Invalid number '\(text)'")
        }
        return number
    }

    /// The characters and commands in the text, without spaces and braces.
    static func tokens(in text: String) -> [String] {
        var tokens = [String]()
        var isInCommand = false
        for character in text {
            if isInCommand, let command = tokens.last {
                if command == "\\" || character.isASCIILetter {
                    tokens[tokens.count - 1].append(character)
                    isInCommand = character.isASCIILetter
                    continue
                }
                isInCommand = false
            }
            if character == "\\" {
                tokens.append("\\")
                isInCommand = true
            } else if !character.isWhitespace && character != "{" && character != "}" {
                tokens.append(String(character))
            }
        }
        return tokens
    }

    private static let pairs = [
        "-+": "\\mp", "+-": "\\pm", "<<": "\\ll", "<=": "\\le", ">>": "\\gg", ">=": "\\ge",
    ]

    /// Replaces pairs of characters that stand for one symbol, and leaves out ignored tokens.
    private static func normalized(_ tokens: [String], ignoring ignored: Set<String>) -> [String] {
        var result = [String]()
        var i = 0
        while i < tokens.count {
            if i + 1 < tokens.count, let symbol = pairs[tokens[i] + tokens[i + 1]] {
                result.append(symbol)
                i += 2
                continue
            }
            if !ignored.contains(tokens[i]) { result.append(tokens[i] == "~" ? "\\sim" : tokens[i]) }
            i += 1
        }
        return result
    }
}

/// Reads the parts of a number. The functions return nil if the number is invalid.
private struct MTSiunitxNumberReader {

    private typealias Tokens = ArraySlice<String>

    /// Digits with an optional decimal marker.
    private struct Value {
        var integer = ""
        var decimals = ""
        var hasMarker = false
        var isEmpty: Bool { integer.isEmpty && !hasMarker }
    }

    private static let comparators: Set<String> = [
        "<", "=", ">", "\\approx", "\\ge", "\\geq", "\\gg", "\\le", "\\leq", "\\ll", "\\sim",
    ]
    private static let signs: Set<String> = ["+", "-", "\\pm", "\\mp"]

    private let options: MTSiunitxOptions
    private let decimalMarkers: Set<String>
    private let exponentMarkers: Set<String>

    init(options: MTSiunitxOptions) {
        self.options = options
        decimalMarkers = Set(MTSiunitxNumber.tokens(in: options.inputDecimalMarkers))
        exponentMarkers = Set(MTSiunitxNumber.tokens(in: options.inputExponentMarkers))
    }

    func number(_ tokens: ArraySlice<String>) -> MTSiunitxNumber? {
        var tokens = tokens
        var number = MTSiunitxNumber()
        if let first = tokens.first, Self.comparators.contains(first) {
            number.comparator = first
            tokens.removeFirst()
        }
        number.sign = self.sign(&tokens)
        guard !tokens.isEmpty else { return nil }

        if let marker = tokens.firstIndex(where: exponentMarkers.contains) {
            guard self.readExponent(tokens[(marker + 1)...], into: &number) else { return nil }
            tokens = tokens[..<marker]
        }
        guard tokens.isEmpty || self.readMantissa(tokens, into: &number) else { return nil }
        if number.sign == "-" && number.isZero && !options.retainsNegativeZero { number.sign = "" }
        return number
    }

    func complexNumber(_ tokens: ArraySlice<String>) -> (real: MTSiunitxNumber?, imaginary: MTSiunitxNumber?)? {
        let roots: Set<String> = ["i", "j"]
        var tokens = tokens
        // What stands in front belongs to the first part, and the exponent to both
        var start = [String]()
        if let first = tokens.first, Self.comparators.contains(first) { start.append(tokens.removeFirst()) }
        if let first = tokens.first, Self.signs.contains(first) { start.append(tokens.removeFirst()) }
        let end = tokens[(tokens.firstIndex(where: exponentMarkers.contains) ?? tokens.endIndex)...]
        tokens = tokens[..<end.startIndex]

        guard let root = tokens.firstIndex(where: roots.contains) else {
            guard let real = self.number((start + tokens + end)[...]) else { return nil }
            return (real, nil)
        }
        let before = tokens[..<root], after = tokens[(root + 1)...]
        var real = before[..<before.startIndex], sign = [String](), imaginary = before + after
        if let split = before.firstIndex(where: Self.signs.contains) {
            // The root is on one side of the digits
            guard split > before.startIndex, after.isEmpty || split == before.endIndex - 1 else { return nil }
            real = before[..<split]
            sign = [before[split]]
            imaginary = before[(split + 1)...] + after
        } else if !before.isEmpty && !after.isEmpty {
            return nil
        }
        if imaginary.isEmpty { imaginary = ["1"] }
        if real.isEmpty {
            guard let number = self.number((start + imaginary + end)[...]) else { return nil }
            return (nil, number)
        }
        guard let first = self.number((start + real + end)[...]), let second = self.number((sign + imaginary + end)[...])
        else { return nil }
        return (first, second)
    }

    private func sign(_ tokens: inout Tokens) -> String {
        guard let sign = tokens.first, Self.signs.contains(sign) else { return "" }
        tokens.removeFirst()
        return sign == "+" && !options.retainsExplicitPlus ? "" : sign
    }

    private func readExponent(_ tokens: Tokens, into number: inout MTSiunitxNumber) -> Bool {
        var tokens = tokens
        number.exponentSign = self.sign(&tokens)
        guard !tokens.isEmpty, tokens.allSatisfy(self.isDigit) else { return false }
        number.exponent = MTSiunitxNumber.withoutLeadingZeros(tokens.joined())
        if number.exponent.isEmpty {
            number.exponent = "0"
            number.exponentSign = ""
        }
        return true
    }

    private func readMantissa(_ tokens: Tokens, into number: inout MTSiunitxNumber) -> Bool {
        var tokens = tokens
        let value = self.value(&tokens)
        if value.isEmpty { return false }
        number.integer = value.integer
        number.decimals = value.decimals
        switch tokens.first {
        case nil:
            number.keepsDecimalMarker = value.hasMarker && value.decimals.isEmpty && options.retainsExplicitDecimalMarker
        case "(", "\\pm":
            if value.hasMarker && value.decimals.isEmpty { number.decimals = "0" }
            guard tokens.first == "(" ? self.readBrackets(tokens, into: &number) : self.readTolerances(tokens, into: &number)
            else { return false }
        default: return false
        }
        let integer = MTSiunitxNumber.withoutLeadingZeros(number.integer)
        number.integer = integer.isEmpty ? "0" : integer
        return true
    }

    private func value(_ tokens: inout Tokens) -> Value {
        var value = Value()
        value.integer = self.digits(&tokens)
        if let marker = tokens.first, decimalMarkers.contains(marker) {
            value.hasMarker = true
            tokens.removeFirst()
            value.decimals = self.digits(&tokens)
        }
        return value
    }

    private func digits(_ tokens: inout Tokens) -> String {
        let digits = tokens.prefix(while: self.isDigit)
        tokens = tokens.dropFirst(digits.count)
        return digits.joined()
    }

    private func isDigit(_ token: String) -> Bool { token.count == 1 && token.first!.isASCIIDigit }

    // MARK: Uncertainties

    /// Reads uncertainties such as `(12)(3:4)`, whose digits belong to the last ones of the number, or `(1.2)`.
    private func readBrackets(_ tokens: Tokens, into number: inout MTSiunitxNumber) -> Bool {
        var tokens = tokens
        /// How many decimals the first uncertainty has. The others need the same number.
        var decimalCount: Int?
        func bound() -> String? {
            let value = self.value(&tokens)
            if value.hasMarker {
                let count = value.decimals.count
                guard decimalCount == nil || decimalCount == count else { return nil }
                decimalCount = count
                Self.pad(&number.decimals, to: count)
            } else if decimalCount == nil {
                decimalCount = 0
            }
            let digits = value.integer + value.decimals
            return value.hasMarker ? Self.padded(digits, by: number.decimals.count - value.decimals.count) : digits
        }
        while let open = tokens.first {
            guard open == "(" else { return false }
            tokens.removeFirst()
            guard var first = bound() else { return false }
            var second: String?
            if tokens.first == ":" {
                tokens.removeFirst()
                if first.isEmpty { first = "0" }
                second = bound()
                if second == nil { return false }
            }
            guard tokens.first == ")", !first.isEmpty, second != "" else { return false }
            tokens.removeFirst()
            self.add(first, second, to: &number)
        }
        return true
    }

    /// Reads uncertainties such as `\pm 0.4 \pm 0.01`.
    private func readTolerances(_ tokens: Tokens, into number: inout MTSiunitxNumber) -> Bool {
        var tokens = tokens
        var values = [Value]()
        while tokens.first == "\\pm" {
            tokens.removeFirst()
            let value = self.value(&tokens)
            if value.isEmpty { return false }
            values.append(value)
        }
        guard tokens.isEmpty else { return false }
        for value in values { Self.pad(&number.decimals, to: value.decimals.count) }
        for value in values {
            let digits = value.integer + value.decimals
            self.add(Self.padded(digits, by: number.decimals.count - value.decimals.count), nil, to: &number)
        }
        return true
    }

    /// Adds an uncertainty, unless it is zero.
    private func add(_ first: String, _ second: String?, to number: inout MTSiunitxNumber) {
        let isZero = MTSiunitxNumber.isZero(first + (second ?? ""))
        if isZero && !options.retainsZeroUncertainty { return }
        func significant(_ digits: String) -> String {
            let digits = MTSiunitxNumber.withoutLeadingZeros(digits)
            return digits.isEmpty ? "0" : digits
        }
        if let second = second {
            number.uncertainties.append(.asymmetric(plus: significant(first), minus: significant(second)))
        } else {
            number.uncertainties.append(.symmetric(significant(first)))
        }
    }

    private static func pad(_ digits: inout String, to count: Int) { digits = padded(digits, by: count - digits.count) }

    // The input has as many digits in another place, so there is no need for a limit.
    private static func padded(_ digits: String, by count: Int) -> String {
        digits + String(repeating: "0", count: max(count, 0))
    }
}

// MARK: - Processing

extension MTSiunitxNumber {

    /// The value of the exponent, which is 0 without one.
    func exponentValue() throws -> Int {
        // An exponent with \pm has no value, and one with more digits would need too many zeros anyway
        guard exponentSign != "\\pm", exponentSign != "\\mp", exponent.count < 10 else {
            throw MTSiunitxError("The exponent '\(exponentSign)\(exponent)' of siunitx cannot be changed")
        }
        return (exponentSign == "-" ? -1 : 1) * (Int(exponent) ?? 0)
    }

    mutating func setExponent(_ value: Int) {
        exponentSign = value < 0 ? "-" : ""
        exponent = String(abs(value))
    }

    /// Changes the exponent, rounds and pads, as the options say.
    mutating func process(_ options: MTSiunitxOptions) throws {
        if options.dropsUncertainty { uncertainties = [] }
        if !self.isZero { try self.applyExponentMode(options) }
        try self.round(options)
        if options.dropsExponent {
            exponentSign = ""
            exponent = "0"
        }
        if options.dropsZeroDecimal && uncertainties.isEmpty && Self.isZero(decimals) { decimals = "" }
        integer = try Self.zeros(options.minimumIntegerDigits - integer.count) + integer
        try self.addDecimals(options.minimumDecimalDigits - decimals.count)
    }

    /// Adds zeros at the end. The uncertainties count the last digits, so they get them as well.
    private mutating func addDecimals(_ count: Int) throws {
        let zeros = try Self.zeros(count)
        if zeros.isEmpty { return }
        decimals += zeros
        uncertainties = uncertainties.map { $0.map { $0 + zeros } }
    }

    // MARK: Exponent

    private mutating func applyExponentMode(_ options: MTSiunitxOptions) throws {
        if options.exponentMode == .input { return }
        let isPower = integer.isEmpty
        if isPower { integer = "1" }
        let value = try self.exponentValue()
        /// How many places the decimal marker moves to the left if one digit stays in front of it.
        let shift = integer != "0" ? integer.count - 1 : -(decimals.prefix { $0 == "0" }.count + 1)
        var exponent = value + shift
        switch options.exponentMode {
        case .input: break
        case .fixed: exponent = options.fixedExponent
        case .scientific: break
        case .engineering: exponent -= (exponent % 3 + 3) % 3
        case .threshold:
            if exponent > options.exponentThresholds.lowerBound && exponent < options.exponentThresholds.upperBound { exponent = 0 }
        }
        try self.moveMarker(exponent - value)
        if exponent != value || self.exponent.isEmpty { self.setExponent(exponent) }
        if isPower && integer == "1" && decimals.isEmpty { integer = "" }
    }

    /// Moves the decimal marker to the left, or to the right if the number of places is negative.
    private mutating func moveMarker(_ places: Int) throws {
        if places == 0 { return }
        keepsDecimalMarker = false
        if places > 0 {
            let digits = try Self.zeros(places - integer.count + 1) + integer
            integer = String(digits.dropLast(places))
            decimals = digits.suffix(places) + decimals
        } else {
            try self.addDecimals(-places - decimals.count)
            let digits = Self.withoutLeadingZeros(integer + decimals.prefix(-places))
            integer = digits.isEmpty ? "0" : digits
            decimals = String(decimals.dropFirst(-places))
        }
    }

    // MARK: Rounding

    private mutating func round(_ options: MTSiunitxOptions) throws {
        if integer.isEmpty || options.roundMode == .none { return }
        keepsDecimalMarker = false
        switch options.roundMode {
        case .none: break
        case .places: if uncertainties.isEmpty { try self.roundToPlaces(options) }
        case .figures: if uncertainties.isEmpty && !self.isZero { try self.roundToFigures(options) }
        case .uncertainty: try self.roundToUncertainty(options)
        }
    }

    private mutating func roundToPlaces(_ options: MTSiunitxOptions) throws {
        let excess = decimals.count - options.roundPrecision
        if excess > 0 {
            if self.round(droppingDigits: excess, options), try self.restoreExponentMode(options) {
                decimals = String(decimals.prefix(max(options.roundPrecision, 0)))
            }
        } else if options.roundPads {
            try self.addDecimals(-excess)
        }
        guard self.isZero else { return }
        if let minimum = try MTSiunitxNumber.read(options.roundMinimum, options: options), !minimum.isZero {
            comparator = sign == "-" ? ">" : "<"
            integer = minimum.integer
            decimals = minimum.decimals
        } else if sign == "-" && options.roundZeroPositive {
            sign = ""
        }
    }

    private mutating func roundToFigures(_ options: MTSiunitxOptions) throws {
        guard options.roundPrecision > 0 else {
            self = MTSiunitxNumber(integer: "0", exponent: "0")
            return
        }
        let excess = Self.withoutLeadingZeros(integer + decimals).count - options.roundPrecision
        if excess > 0 {
            guard self.round(droppingDigits: excess, options) else { return }
            _ = try self.restoreExponentMode(options)
            // Rounding up has added a digit in front, so there is one too many at the end
            let count = integer == "0" ? Self.withoutLeadingZeros(decimals).count : integer.count + decimals.count
            decimals = String(decimals.dropLast(max(count - options.roundPrecision, 0)))
        } else if options.roundPads {
            try self.addDecimals(-excess)
        }
    }

    /// Rounds the uncertainty to a number of figures, and the number to the same place.
    private mutating func roundToUncertainty(_ options: MTSiunitxOptions) throws {
        guard options.roundPrecision > 0 else {
            uncertainties = []
            return
        }
        guard uncertainties.count == 1, case .symmetric(let digits) = uncertainties[0] else { return }
        var excess = digits.count - options.roundPrecision
        guard excess > 0 else { return }
        var rounded = Self.rounded(digits, dropping: excess, options.uncertaintyRoundDirection, options.roundHalf)
        if rounded.count > options.roundPrecision {
            rounded.removeLast()
            excess += 1
        }
        uncertainties = [.symmetric(try rounded + Self.zeros(excess - decimals.count))]
        if self.round(droppingDigits: excess, options) { _ = try self.restoreExponentMode(options) }
    }

    /// Rounding can add a digit in front, such as in 9.99, and then the exponent is no longer the right one. Returns
    /// whether it has changed.
    private mutating func restoreExponentMode(_ options: MTSiunitxOptions) throws -> Bool {
        let before = exponent
        try self.applyExponentMode(options)
        return exponent != before
    }

    /// Rounds the digits before the last ones, and puts zeros in place of those in front of the decimal marker.
    /// Returns whether there is one more digit in front than before.
    private mutating func round(droppingDigits count: Int, _ options: MTSiunitxOptions) -> Bool {
        let digits = integer + decimals
        let zeros = max(count - decimals.count, 0)
        decimals = String(decimals.dropLast(count))
        guard count <= digits.count else {
            integer = "0"
            return false
        }
        let before = Self.withoutLeadingZeros(String(digits.dropLast(count))).count
        let rounded = Self.rounded(digits, dropping: count, options.roundDirection, options.roundHalf)
        let after = Self.withoutLeadingZeros(rounded).count
        let all = Self.withoutLeadingZeros(rounded.dropLast(decimals.count) + String(repeating: "0", count: zeros))
        integer = all.isEmpty ? "0" : all
        decimals = String(rounded.suffix(decimals.count))
        return after > before
    }

    /// The digits without the last ones. If rounding needs one more digit in front, it is added.
    private static func rounded(_ digits: String, dropping count: Int, _ direction: MTSiunitxOptions.RoundDirection,
                                _ half: MTSiunitxOptions.RoundHalf) -> String {
        let dropped = digits.suffix(count)
        var kept = Array(digits.dropLast(count).utf8)
        let isUp: Bool
        switch direction {
        case .down: isUp = false
        case .up: isUp = !isZero(String(dropped))
        case .nearest:
            let isHalf = dropped.first == "5" && isZero(String(dropped.dropFirst()))
            let isEven = (kept.last ?? 0) % 2 == 0
            isUp = dropped.first! >= "5" && !(isHalf && half == .even && isEven)
        }
        if isUp {
            let nine = UInt8(ascii: "9")
            var i = kept.count - 1
            while i >= 0 && kept[i] == nine {
                kept[i] = UInt8(ascii: "0")
                i -= 1
            }
            if i >= 0 { kept[i] += 1 } else { kept.insert(UInt8(ascii: "1"), at: 0) }
        }
        return String(decoding: kept, as: UTF8.self)
    }
}

// MARK: - Writing

extension MTSiunitxFormatter {

    /// The atoms of a number, separated at the places where a unit or brackets can be added.
    struct NumberParts {
        var comparator = [MTMathAtom]()
        /// The number and the uncertainties that are written without a sign between them.
        var mantissa = [MTMathAtom]()
        /// The uncertainties that follow a plus-minus sign, with that sign.
        var tolerance = [MTMathAtom]()
        var exponent = [MTMathAtom]()
        var end = [MTMathAtom]()

        var atoms: [MTMathAtom] { comparator + mantissa + tolerance + exponent + end }
    }

    /// Reads a number, changes it as the options say, and writes it.
    func number(_ text: String) throws -> [MTMathAtom] {
        guard options.parsesNumbers else { return try self.math(text).inLineGroup() }
        guard var number = try MTSiunitxNumber.read(text, options: options) else { return [] }
        try number.process(options)
        return try self.atoms(of: number).inLineGroup()
    }

    /// The atoms of a number. An exponent can also follow after several numbers.
    func atoms(of number: MTSiunitxNumber, hasCommonExponent: Bool = false) throws -> [MTMathAtom] {
        var parts = try self.parts(of: number)
        let hasExponent = hasCommonExponent || !parts.exponent.isEmpty
        if options.bracketsAmbiguousNumbers && options.uncertaintyMode == .separate && hasExponent && !number.uncertainties.isEmpty {
            parts.addBrackets()
        }
        return parts.atoms
    }

    func parts(of number: MTSiunitxNumber) throws -> NumberParts {
        var parts = NumberParts()
        (parts.comparator, parts.mantissa) = self.signs(of: number)
        if number.sign == "-" && options.bracketsNegativeNumbers {
            parts.mantissa = [Self.open]
            parts.end = [Self.close]
        }
        parts.mantissa += try self.mantissa(of: number)
        try self.addUncertainties(of: number, to: &parts)
        parts.exponent = try self.exponent(of: number)
        return parts
    }

    /// What stands in front of the digits.
    func signs(of number: MTSiunitxNumber) -> (comparator: [MTMathAtom], sign: [MTMathAtom]) {
        let comparator = number.comparator.isEmpty ? [] : [Self.ordinary(self.symbol(number.comparator))]
        if number.sign.isEmpty && !options.printsMantissaPlus { return (comparator, []) }
        let sign = self.symbol(number.sign.isEmpty ? "+" : number.sign)
        return (comparator, [comparator.isEmpty ? sign : Self.ordinary(sign)])
    }

    private func mantissa(of number: MTSiunitxNumber) throws -> [MTMathAtom] {
        let hasExponent = options.printsZeroExponent || !(number.exponent.isEmpty || number.exponent == "0")
        if number.integer.isEmpty { return hasExponent ? [] : try self.digits("1", isInteger: true) }
        var atoms = [MTMathAtom]()
        if (options.printsZeroInteger || number.integer != "0") && !(hasExponent && self.omitsMantissa(of: number)) {
            atoms = try self.digits(number.integer, isInteger: true)
        }
        if !number.decimals.isEmpty || number.keepsDecimalMarker {
            atoms += try self.marker(options.decimalMarker) + self.digits(number.decimals, isInteger: false)
        }
        return atoms
    }

    /// Whether the number is a power of ten that is written without the 1 in front.
    private func omitsMantissa(of number: MTSiunitxNumber) -> Bool {
        number.integer.isEmpty || !options.printsUnityMantissa && number.integer == "1" && number.decimals.isEmpty
            && !number.keepsDecimalMarker && number.uncertainties.isEmpty
    }

    /// Digits in groups. The first group is the one next to the decimal marker.
    private func digits(_ digits: String, isInteger: Bool) throws -> [MTMathAtom] {
        let atoms = digits.map { MTMathAtom(type: .number, value: String($0)) }
        let isGrouped = options.groupedDigits == .all || options.groupedDigits == (isInteger ? .integer : .decimal)
        guard isGrouped && atoms.count >= options.groupMinimumDigits else { return atoms }

        let separator = try self.marker(options.groupSeparator)
        var ends = [Int]()
        var end = max(options.firstGroupSize, 1)
        // The last group can be too short to be one of its own
        while end < atoms.count && atoms.count - end >= options.finalGroupMinimumSize {
            ends.append(isInteger ? atoms.count - end : end)
            end += max(options.otherGroupSize, 1)
        }
        let separated = Set(ends)
        return atoms.enumerated().flatMap { index, atom in
            separated.contains(index) ? separator.map { $0.copy() } + [atom] : [atom]
        }
    }

    // MARK: Uncertainties

    private func addUncertainties(of number: MTSiunitxNumber, to parts: inout NumberParts) throws {
        for uncertainty in number.uncertainties {
            switch uncertainty {
            case .asymmetric(let plus, let minus) where !(options.simplifiesUncertainty && plus == minus):
                let scripts = MTMhchemParser.emptyAtom()
                scripts.superScript = MTMathList(atoms: try [self.symbol("+")] + self.tolerance(plus, of: number))
                scripts.subScript = MTMathList(atoms: try [self.symbol("-")] + self.tolerance(minus, of: number))
                if parts.tolerance.isEmpty { parts.mantissa.append(scripts) } else { parts.tolerance.append(scripts) }
            case .symmetric(let digits) where number.uncertainties.count == 1 && options.uncertaintyMode != .separate:
                parts.mantissa += try self.latex(options.uncertaintySeparator) + self.latex(options.openUncertainty)
                parts.mantissa += try self.bracketed(digits, of: number)
                parts.mantissa += try self.latex(options.closeUncertainty)
            case .symmetric(let digits), .asymmetric(let digits, _):
                let sign = self.symbol("\\pm")
                parts.tolerance += try [options.hasTightSpacing ? Self.ordinary(sign) : sign] + self.tolerance(digits, of: number)
            }
        }
    }

    /// An uncertainty in brackets after the number.
    private func bracketed(_ digits: String, of number: MTSiunitxNumber) throws -> [MTMathAtom] {
        let isLongerThanDecimals = !number.decimals.isEmpty && digits.count > number.decimals.count
        if options.uncertaintyMode == .full || options.uncertaintyMode == .compactMarker && isLongerThanDecimals {
            return try self.tolerance(digits, of: number)
        }
        return digits.map { MTMathAtom(type: .number, value: String($0)) }
    }

    /// An uncertainty with a decimal marker at the same place as in the number.
    private func tolerance(_ digits: String, of number: MTSiunitxNumber) throws -> [MTMathAtom] {
        let zeros = String(repeating: "0", count: max(number.decimals.count + 1 - digits.count, 0))
        let digits = zeros + digits
        let integer = try self.digits(String(digits.dropLast(number.decimals.count)), isInteger: true)
        if number.decimals.isEmpty { return integer }
        return try integer + self.marker(options.decimalMarker)
            + self.digits(String(digits.suffix(number.decimals.count)), isInteger: false)
    }

    // MARK: Exponent

    /// The power of ten of a number with the sign in front of it. It can also be the one of several numbers.
    func exponent(of number: MTSiunitxNumber, isCommon: Bool = false) throws -> [MTMathAtom] {
        let digits = number.exponent.isEmpty ? "0" : number.exponent
        guard digits != "0" || options.printsZeroExponent else { return [] }
        let hasMarker = !options.exponentMarker.isEmpty
        var script = try self.digits(digits, isInteger: true)
        let sign = number.exponentSign.isEmpty && options.printsExponentPlus && digits != "0" ? "+" : number.exponentSign
        if !sign.isEmpty { script.insert(hasMarker ? Self.ordinary(self.symbol(sign)) : self.symbol(sign), at: 0) }
        if hasMarker { return try self.latex(options.exponentMarker) + script }

        var base = try self.latex(options.exponentBase)
        if base.last == nil || base.last?.superScript != nil { base.append(MTMhchemParser.emptyAtom()) }
        base.last?.superScript = MTMathList(atoms: script)
        if !isCommon && self.omitsMantissa(of: number) { return base }
        let product = try self.latex(options.exponentProduct)
        return (options.hasTightSpacing ? product.map(Self.ordinary) : product) + base
    }
}

extension MTSiunitxFormatter.NumberParts {

    /// Puts brackets around the number with its uncertainties.
    mutating func addBrackets() {
        mantissa.insert(MTSiunitxFormatter.open, at: 0)
        tolerance.append(MTSiunitxFormatter.close)
    }
}
