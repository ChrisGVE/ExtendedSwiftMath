//
//  MTSiunitxUnits.swift
//  ExtendedSwiftMath
//
//  The units of the LaTeX `siunitx` package.
//

import Foundation

/// What the commands inside a unit mean. They are not known in the rest of a formula, where some of them, such as
/// `\pm`, are symbols.
struct MTSiunitxUnitTable {

    enum Macro {
        /// A symbol in LaTeX, or other units.
        case unit(String)
        /// A symbol, and the power of ten that it stands for.
        case prefix(String, power: Int?)
        /// Applies to the next unit, or else to the one before.
        case power(String, isBefore: Bool)
        case qualifier(String)
        /// Commands with an argument.
        case raiseto, tothe, of, highlight
        case per, cancel

        var hasArgument: Bool {
            switch self {
            case .raiseto, .tothe, .of, .highlight: return true
            default: return false
            }
        }
    }

    private(set) var macros = Self.standard
    /// Options that apply if a unit is the only one.
    private(set) var options = [
        "degree": "prefix-mode=input,quantity-product=", "arcminute": "prefix-mode=input,quantity-product=",
        "arcsecond": "prefix-mode=input,quantity-product=", "percent": "prefix-mode=input", "kWh": "inter-unit-product=",
    ]
    /// The symbols of the prefixes for powers of ten.
    private(set) var prefixes: [Int: String] = Dictionary(uniqueKeysWithValues: Self.decimalPrefixes.map { ($0.power, $0.symbol) })

    // MARK: Declaring

    mutating func declareUnit(_ name: String, _ definition: String, options: String?) {
        macros[name] = .unit(definition)
        self.options[name] = options
    }

    mutating func declarePrefix(_ name: String, _ symbol: String, power: Int?) {
        macros[name] = .prefix(symbol, power: power)
        if let power = power { prefixes[power] = symbol }
    }

    mutating func declarePower(_ name: String, _ power: String, isBefore: Bool) {
        macros[name] = .power(power, isBefore: isBefore)
    }

    mutating func declareQualifier(_ name: String, _ text: String) { macros[name] = .qualifier(text) }

    // MARK: The units of the package

    private static let decimalPrefixes: [(name: String, power: Int, symbol: String)] = [
        ("quecto", -30, "q"), ("ronto", -27, "r"), ("yocto", -24, "y"), ("zepto", -21, "z"), ("atto", -18, "a"),
        ("femto", -15, "f"), ("pico", -12, "p"), ("nano", -9, "n"), ("micro", -6, "\\mu "), ("milli", -3, "m"),
        ("centi", -2, "c"), ("deci", -1, "d"), ("deca", 1, "da"), ("hecto", 2, "h"), ("kilo", 3, "k"), ("mega", 6, "M"),
        ("giga", 9, "G"), ("tera", 12, "T"), ("peta", 15, "P"), ("exa", 18, "E"), ("zetta", 21, "Z"), ("yotta", 24, "Y"),
        ("ronna", 27, "R"), ("quetta", 30, "Q"),
    ]

    private static let binaryPrefixes = [
        "kibi": "Ki", "mebi": "Mi", "gibi": "Gi", "tebi": "Ti", "pebi": "Pi", "exbi": "Ei", "zebi": "Zi", "yobi": "Yi",
    ]

    private static let units = [
        // Base units
        "ampere": "A", "candela": "cd", "gram": "g", "kelvin": "K", "metre": "m", "mole": "mol", "second": "s",
        "kilogram": "\\kilo\\gram", "meter": "\\metre",
        // Derived units with a name of their own
        "becquerel": "Bq", "coulomb": "C", "degreeCelsius": "\u{00B0}C", "farad": "F", "gray": "Gy", "henry": "H",
        "hertz": "Hz", "joule": "J", "katal": "kat", "lumen": "lm", "lux": "lx", "newton": "N", "ohm": "\\Omega ",
        "pascal": "Pa", "radian": "rad", "siemens": "S", "sievert": "Sv", "steradian": "sr", "tesla": "T", "volt": "V",
        "watt": "W", "weber": "Wb", "celsius": "\\degreeCelsius",
        // Other units
        "arcminute": "{}^{\\prime}", "arcsecond": "{}^{\\prime\\prime}", "astronomicalunit": "au", "bel": "B", "bit": "bit",
        "byte": "B", "dalton": "Da", "day": "d", "decibel": "\\deci\\bel", "degree": "\u{00B0}", "electronvolt": "eV",
        "hectare": "ha", "hour": "h", "litre": "L", "liter": "\\litre", "minute": "min", "neper": "Np", "percent": "\\%",
        "tonne": "t",
        // Units that are no longer recommended
        "angstrom": "\\AA ", "atomicmassunit": "u", "bar": "bar", "barn": "b", "bohr": "\\mathit{a}_0",
        "clight": "\\mathit{c}_0", "electronmass": "\\mathit{m}_{\\mathrm{e}}", "elementarycharge": "\\mathit{e}",
        "hartree": "\\mathit{E}_{\\mathrm{h}}", "knot": "kn", "mmHg": "mmHg", "nauticalmile": "M", "planckbar": "\\hbar ",
    ]

    /// Short names. The prefix is the part in front of the unit.
    private static let abbreviations: [(unit: String, short: String, prefixes: [String])] = [
        ("ampere", "A", ["p", "n", "u", "m", "k"]), ("hertz", "Hz", ["m", "k", "M", "G", "T"]),
        ("mole", "mol", ["f", "p", "n", "u", "m", "k"]), ("volt", "V", ["p", "n", "u", "m", "k"]),
        ("litre", "l", ["h", "m", "u"]), ("litre", "L", ["h", "m", "u"]), ("gram", "g", ["f", "p", "n", "u", "m", "k"]),
        ("watt", "W", ["n", "u", "m", "k", "M", "G"]), ("joule", "J", ["u", "m", "k"]),
        ("electronvolt", "eV", ["m", "k", "M", "G", "T"]), ("metre", "m", ["p", "n", "u", "m", "c", "d", "k"]),
        ("kelvin", "K", []), ("farad", "F", ["f", "p", "n", "u", "m"]), ("henry", "H", ["f", "p", "n", "u", "m"]),
        ("coulomb", "C", ["n", "u", "m"]), ("tesla", "T", ["u", "m"]), ("newton", "N", ["m", "k", "M"]),
        ("pascal", "Pa", ["k", "M", "G"]), ("second", "s", ["a", "f", "p", "n", "u", "m"]),
    ]

    private static let standard: [String: Macro] = {
        var macros: [String: Macro] = [
            "per": .per, "cancel": .cancel, "highlight": .highlight, "of": .of, "raiseto": .raiseto, "tothe": .tothe,
            "square": .power("2", isBefore: true), "squared": .power("2", isBefore: false),
            "cubic": .power("3", isBefore: true), "cubed": .power("3", isBefore: false),
            "deka": .prefix("da", power: 1),
            "dB": .unit("\\deci\\bel"), "kWh": .unit("\\kilo\\watt\\hour"),
            "mohm": .unit("\\milli\\ohm"), "kohm": .unit("\\kilo\\ohm"), "Mohm": .unit("\\mega\\ohm"),
        ]
        var prefixNames = [String: String]()
        for prefix in decimalPrefixes {
            macros[prefix.name] = .prefix(prefix.symbol, power: prefix.power)
            prefixNames[prefix.name == "micro" ? "u" : prefix.symbol] = prefix.name
        }
        for (name, symbol) in binaryPrefixes { macros[name] = .prefix(symbol, power: nil) }
        for (name, definition) in units { macros[name] = .unit(definition) }
        for (unit, short, prefixes) in abbreviations {
            macros[short] = .unit("\\\(unit)")
            for prefix in prefixes { macros[prefix + short] = .unit("\\\(prefixNames[prefix]!)\\\(unit)") }
        }
        return macros
    }()
}

/// The LaTeX of units, which can depend on the style in which they are used.
struct MTSiunitxUnitLatex {
    var display = ""
    /// In all other styles.
    var inline = ""
    var isEmpty: Bool { display.isEmpty }
}

/// A unit with its prefix and its power.
struct MTSiunitxUnit {

    var prefix = ""
    /// The power of ten of the prefix. Nil if it has none, or if there is no prefix.
    var prefixPower: Int?
    var symbol = ""
    /// Whether this is the gram, which has a prefix in the unit of the mass.
    var isGram = false
    var qualifier: String?
    /// The text of the power, which does not have to be a number. Nil if there is none.
    var power: String?
    var isCancelled = false

    var isInDenominator: Bool { power?.hasPrefix("-") == true }

    /// Multiplies the power. It is left out if the result is 1.
    mutating func multiplyPower(by factor: Decimal) throws {
        let product = try self.powerValue() * factor
        power = product == 1 ? nil : product.description
    }

    /// Whether the power is a number, and not a variable or a formula.
    var hasNumericPower: Bool {
        guard let power = power else { return true }
        let digits = power.drop { $0 == "-" }
        return power.count - digits.count <= 1 && digits.contains { $0.isASCIIDigit }
            && digits.allSatisfy { $0.isASCIIDigit || $0 == "." } && digits.filter { $0 == "." }.count <= 1
    }

    func powerValue() throws -> Decimal {
        guard let power = power else { return 1 }
        guard self.hasNumericPower, let value = Decimal(string: power, locale: Locale(identifier: "en_US_POSIX")) else {
            throw MTSiunitxError("The power '\(power)' of a unit of siunitx is not a number")
        }
        // `Decimal` would leave out digits after this many
        guard power.count <= 38 else { throw MTSiunitxError("The power '\(power)' of a unit of siunitx has too many digits") }
        return value
    }
}

// MARK: - Reading

/// Reads units that are written with commands, such as `\kilo\metre\per\second\squared`.
struct MTSiunitxUnitReader {

    enum Token {
        /// The name of a command, without the backslash.
        case command(String)
        /// What is between a pair of braces.
        case group(String)
        case character(Character)

        /// The token as an argument of a command, without braces.
        var text: String {
            switch self {
            case .command(let name): return "\\" + name
            case .group(let text): return text
            case .character(let character): return String(character)
            }
        }
    }

    /// Units can contain others. More of them than this can only come from definitions that need each other.
    static let maximumCount = 1000
    static let maximumDepth = 50

    private let table: MTSiunitxUnitTable
    private let isPerSticky: Bool

    private var units = [MTSiunitxUnit]()
    /// Whether each unit follows `\per`.
    private var reciprocals = [Bool]()
    /// The parts that belong to the next unit.
    private var next = MTSiunitxUnit()
    private var isNextReciprocal = false
    private var count = 0

    /// Returns nil if there is something else than commands of units, so that the text has to be taken as it is.
    static func units(in text: String, table: MTSiunitxUnitTable, isPerSticky: Bool) throws -> [MTSiunitxUnit]? {
        let tokens = self.tokens(in: text)
        guard self.areSymbolic(tokens, table) else { return nil }
        var reader = MTSiunitxUnitReader(table: table, isPerSticky: isPerSticky)
        try reader.read(tokens, depth: 0)
        return try reader.finish()
    }

    private init(table: MTSiunitxUnitTable, isPerSticky: Bool) {
        self.table = table
        self.isPerSticky = isPerSticky
    }

    static func tokens(in text: String) -> [Token] {
        var tokens = [Token]()
        let characters = Array(MTSiunitxFormatter.withPlainExponents(text))
        var i = 0
        while i < characters.count {
            let start = i
            i += 1
            if characters[start] == "\\" {
                while i < characters.count && characters[i].isASCIILetter { i += 1 }
                if i == start + 1 && i < characters.count { i += 1 }
                tokens.append(.command(String(characters[(start + 1) ..< i])))
            } else if characters[start] == "{" {
                var depth = 1
                while i < characters.count && depth > 0 {
                    if characters[i] == "\\" { i += 1 } else if characters[i] == "{" { depth += 1 } else if characters[i] == "}" { depth -= 1 }
                    i += 1
                }
                i = min(i, characters.count)
                tokens.append(.group(String(characters[(start + 1) ..< (depth == 0 ? i - 1 : i)])))
            } else if !characters[start].isWhitespace {
                tokens.append(.character(characters[start]))
            }
        }
        return tokens
    }

    /// Whether there are only commands of units, each one with its argument.
    private static func areSymbolic(_ tokens: [Token], _ table: MTSiunitxUnitTable) -> Bool {
        var i = 0
        while i < tokens.count {
            guard case .command(let name) = tokens[i], let macro = table.macros[name] else { return false }
            i += macro.hasArgument ? 2 : 1
        }
        return true
    }

    private mutating func read(_ tokens: [Token], depth: Int) throws {
        var tokens = tokens[...]
        while case .command(let name)? = tokens.popFirst(), let macro = table.macros[name] {
            count += 1
            guard count <= Self.maximumCount && depth <= Self.maximumDepth else { throw Self.tooLong(name) }
            let argument = try macro.hasArgument ? Self.argument(of: name, &tokens) : ""
            switch macro {
            case .unit(let definition): try self.addUnit(name, definition, depth: depth)
            case .prefix(let symbol, let power):
                guard next.prefix.isEmpty else { throw Self.duplicate(name) }
                next.prefix = symbol
                next.prefixPower = power
            case .power(let power, isBefore: true): try Self.set(\.power, of: &next, to: power, name)
            case .raiseto: try Self.set(\.power, of: &next, to: argument, name)
            case .power(let power, isBefore: false): try self.setOfLast(\.power, to: power, name)
            case .tothe: try self.setOfLast(\.power, to: argument, name)
            case .qualifier(let text): try self.setOfLast(\.qualifier, to: text, name)
            case .of: try self.setOfLast(\.qualifier, to: argument, name)
            case .per:
                if isNextReciprocal { throw Self.duplicate(name) }
                isNextReciprocal = true
            case .cancel: next.isCancelled = true
            case .highlight: break // It only changes the color
            }
        }
    }

    private mutating func addUnit(_ name: String, _ definition: String, depth: Int) throws {
        let tokens = Self.tokens(in: definition)
        if Self.areSymbolic(tokens, table) { return try MTStackGuard.run(throwing: { try self.read(tokens, depth: depth + 1) }) }
        next.symbol = definition
        next.isGram = name == "gram"
        units.append(next)
        reciprocals.append(isNextReciprocal)
        next = MTSiunitxUnit()
        if !isPerSticky { isNextReciprocal = false }
    }

    /// A power can follow its unit, so what is in the denominator is only known at the end.
    private mutating func finish() throws -> [MTSiunitxUnit] {
        if isNextReciprocal && !isPerSticky { throw MTSiunitxError("There is no unit after \\per") }
        if next.power != nil { throw MTSiunitxError("There is no unit after a power") }
        if !next.prefix.isEmpty { throw MTSiunitxError("There is no unit after the prefix \(next.prefix)") }
        for i in units.indices where reciprocals[i] { try units[i].multiplyPower(by: -1) }
        return units
    }

    static func argument(of name: String, _ tokens: inout ArraySlice<Token>) throws -> String {
        guard let argument = tokens.popFirst() else { throw MTSiunitxError("Missing { after \\\(name)") }
        return argument.text
    }

    private typealias Part = WritableKeyPath<MTSiunitxUnit, String?>

    private static func set(_ part: Part, of unit: inout MTSiunitxUnit, to value: String, _ name: String) throws {
        guard unit[keyPath: part] == nil else { throw self.duplicate(name) }
        unit[keyPath: part] = value
    }

    private mutating func setOfLast(_ part: Part, to value: String, _ name: String) throws {
        guard !units.isEmpty else { throw MTSiunitxError("There is no unit in front of \\\(name)") }
        try Self.set(part, of: &units[units.count - 1], to: value, name)
    }

    static func tooLong(_ name: String) -> MTSiunitxError { MTSiunitxError("The unit \\\(name) of siunitx has too many parts") }

    private static func duplicate(_ name: String) -> MTSiunitxError {
        MTSiunitxError("A unit cannot have two parts like \\\(name)")
    }
}

// MARK: - Writing

extension MTSiunitxFormatter {

    /// Reads units and writes them.
    func unit(_ text: String) throws -> [MTMathAtom] {
        try self.joined([], self.unitLatex(text))
    }

    /// The LaTeX of units, without commands of this package. `change` can adapt the units before they are written.
    func unitLatex(_ text: String, change: (inout [MTSiunitxUnit]) throws -> Void = { _ in }) throws -> MTSiunitxUnitLatex {
        try self.applyingOptions(of: text).singleUnitLatex(text, change: change)
    }

    private func singleUnitLatex(_ text: String, change: (inout [MTSiunitxUnit]) throws -> Void) throws -> MTSiunitxUnitLatex {
        guard options.parsesUnits else { return try self.literalUnitLatex(text) }
        guard var units = try MTSiunitxUnitReader.units(in: text, table: self.units, isPerSticky: options.hasStickyPer) else {
            if options.forbidsLiteralUnits { throw MTSiunitxError("The unit '\(text)' of siunitx is not made of commands") }
            return try self.literalUnitLatex(text)
        }
        try change(&units)
        let display = try self.latex(of: units, options.displayPerMode)
        let inline = try options.inlinePerMode == options.displayPerMode ? display : self.latex(of: units, options.inlinePerMode)
        return MTSiunitxUnitLatex(display: display, inline: inline)
    }

    private func roman(_ parts: String...) -> String { "\\mathrm{\(self.connected(parts))}" }

    /// Puts parts of LaTeX behind each other. A space ends the name of a command if letters follow it.
    private func connected(_ parts: [String]) -> String {
        parts.reduce(into: "") { latex, part in
            let name = latex.reversed().prefix { $0.isLetter }
            let isCommand = !name.isEmpty && latex.dropLast(name.count).reversed().prefix { $0 == "\\" }.count % 2 == 1
            if isCommand, let next = part.first, next.isLetter || next == "*" { latex += " " }
            latex += part
        }
    }

    private func latex(of units: [MTSiunitxUnit], _ perMode: MTSiunitxOptions.PerMode) throws -> String {
        var mode = perMode
        if mode == .singleSymbol {
            // This is what the package does. Its manual asks for exactly one unit in the denominator.
            mode = units.count > 1 && units.filter { $0.isInDenominator }.count % 2 == 1 ? .symbol : .power
        }
        let hasPositivePowers = mode == .fraction || mode == .symbol || mode == .repeatedSymbol
        let isSplit = mode == .fraction || mode == .symbol || mode == .powerPositiveFirst

        var result = "", denominator = [String]()
        var endsWithScript = false
        for unit in units {
            let isReciprocal = unit.isInDenominator
            let latex = try self.latex(of: unit, withPositivePower: hasPositivePowers)
            if isReciprocal && isSplit {
                denominator.append(latex)
            } else if isReciprocal && mode == .repeatedSymbol {
                result += (result.isEmpty ? "1" : "") + options.perSymbol + latex
            } else {
                result += (result.isEmpty ? "" : options.unitProduct) + latex
                endsWithScript = unit.power != nil
            }
        }
        if denominator.isEmpty { return result }

        let product = denominator.joined(separator: options.unitProduct)
        if mode == .powerPositiveFirst { return result + (result.isEmpty ? "" : options.unitProduct) + product }
        if result.isEmpty { result = "1" }
        if mode == .fraction { return "\\frac{\(result)}{\(product)}" }
        let hasBrackets = options.bracketsUnitDenominator && denominator.count > 1
        let symbol = self.connected([endsWithScript ? options.perSymbolScriptCorrection : "", options.perSymbol])
        return result + symbol + (hasBrackets ? "(\(product))" : product)
    }

    private func latex(of unit: MTSiunitxUnit, withPositivePower isPositive: Bool) throws -> String {
        var latex = self.roman(unit.prefix, unit.symbol)
        if let qualifier = unit.qualifier {
            switch options.qualifierMode {
            case .subscript: latex += "_{\(self.roman(qualifier))}"
            case .bracket: latex += "(\(self.roman(qualifier)))"
            case .combine: latex = self.roman(unit.prefix, unit.symbol, qualifier)
            case .phrase:
                latex += options.qualifierPhrase + self.roman(qualifier)
                if unit.power != nil { latex = "(\(latex))" }
            }
        }
        if var power = unit.power {
            let isReciprocal = power.hasPrefix("-")
            if isReciprocal && isPositive { power.removeFirst() }
            if options.writesHalfPowerAsRoot && power == "0.5" {
                latex = "\\sqrt{\(latex)}"
            } else if !(isReciprocal && power == "1") {
                let marker = options.decimalMarker == "," ? "{,}" : options.decimalMarker
                latex += "^{\(unit.hasNumericPower ? power.replacingOccurrences(of: ".", with: marker) : power)}"
            }
        }
        return unit.isCancelled ? "\\cancel{\(latex)}" : latex
    }

    // MARK: Literal units

    /// The LaTeX of units that are written with characters, such as `kg.m/s^2`.
    private func literalUnitLatex(_ text: String) throws -> MTSiunitxUnitLatex {
        var count = 0
        let tokens = try self.expanded(MTSiunitxUnitReader.tokens(in: text), depth: 0, count: &count)
        var latex = "", run = "", separator = ""
        func endRun() {
            if !latex.isEmpty { latex += separator }
            separator = ""
            if !run.isEmpty { latex += self.roman(run) }
            run = ""
        }
        var i = 0
        while i < tokens.count {
            switch tokens[i] {
            case .character("."), .character("~"), .character("/"):
                endRun()
                if case .character("/") = tokens[i] { separator = "/" } else { separator = options.unitProduct }
            case .character(let sign) where sign == "^" || sign == "_":
                endRun()
                i += 1
                guard i < tokens.count else { throw MTSiunitxError("The unit '\(text)' of siunitx ends with \(sign)") }
                latex += "\(sign){\(sign == "_" ? self.roman(tokens[i].text) : tokens[i].text)}"
            default: run += self.source(tokens[i], before: i + 1 < tokens.count ? tokens[i + 1] : nil)
            }
            i += 1
        }
        endRun()
        return MTSiunitxUnitLatex(display: latex, inline: latex)
    }

    /// The text of a token. The name of a command is separated from a letter after it.
    private func source(_ token: MTSiunitxUnitReader.Token, before next: MTSiunitxUnitReader.Token?) -> String {
        if case .group(let text) = token { return "{\(text)}" }
        if case .command(let name) = token, case .character? = next, name.last?.isASCIILetter == true { return token.text + " " }
        return token.text
    }

    /// Replaces the commands of units by what they stand for. The depth is the number of definitions around the tokens.
    private func expanded(_ tokens: [MTSiunitxUnitReader.Token], depth: Int, count: inout Int) throws -> [MTSiunitxUnitReader.Token] {
        var result = [MTSiunitxUnitReader.Token]()
        var tokens = tokens[...]
        while let token = tokens.popFirst() {
            if case .group(let text) = token, text.contains("\\") {
                let parts = try MTStackGuard.run(throwing: {
                    try self.expanded(MTSiunitxUnitReader.tokens(in: text), depth: depth, count: &count)
                })
                result.append(.group(parts.enumerated().map { source($1, before: $0 + 1 < parts.count ? parts[$0 + 1] : nil) }.joined()))
                continue
            }
            guard case .command(let name) = token, let macro = units.macros[name] else {
                result.append(token)
                continue
            }
            count += 1
            guard count <= MTSiunitxUnitReader.maximumCount && depth <= MTSiunitxUnitReader.maximumDepth else {
                throw MTSiunitxUnitReader.tooLong(name)
            }
            var argument = ""
            if macro.hasArgument { argument = try MTSiunitxUnitReader.argument(of: name, &tokens) }
            switch macro {
            case .unit(let text), .prefix(let text, _):
                result += try MTStackGuard.run(throwing: {
                    try self.expanded(MTSiunitxUnitReader.tokens(in: text), depth: depth + 1, count: &count)
                })
            case .power(let power, isBefore: true): argument = power; fallthrough
            case .raiseto:
                if let next = tokens.popFirst() { result += try self.expanded([next], depth: depth, count: &count) }
                result += [.character("^"), .group(argument)]
            case .power(let power, isBefore: false): result += [.character("^"), .group(power)]
            case .tothe: result += [.character("^"), .group(argument)]
            case .qualifier(let text): argument = text; fallthrough
            case .of: result += [.command(" "), .character("("), .group(argument), .character(")")]
            case .per: result.append(.character("/"))
            case .cancel, .highlight: break
            }
        }
        return result
    }
}
