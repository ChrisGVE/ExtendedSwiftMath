//
//  MTMathListBuilder+Siunitx.swift
//  ExtendedSwiftMath
//
//  The commands of the LaTeX `siunitx` package.
//

import Foundation

public extension MTPackage {

    /// The LaTeX `siunitx` package: numbers with `\num`, units with `\unit`, quantities with `\qty`, angles with
    /// `\ang`, and lists, products and ranges of numbers and quantities.
    ///
    /// Units, and prefixes such as `\kilo`, have a meaning only inside the argument for a unit. `\sisetup` and the
    /// commands that declare units apply to the rest of the formula. Settings for all formulas are possible with
    /// `siunitx(preamble:)`.
    static let siunitx = MTPackage(builtIn: "siunitx", commands: siunitxCommands(startingWith: .success(MTSiunitxState())))

    /// The `siunitx` package with commands that apply before each formula, as in the preamble of a document:
    ///
    ///     MTPackageRegistry.load(.siunitx(preamble: #"\sisetup{output-decimal-marker={,}} \DeclareSIUnit\foo{fo}"#))
    ///
    /// Loading it replaces the package that is loaded from the start. If the preamble is invalid, each command of the
    /// package reports the error.
    static func siunitx(preamble: String) -> MTPackage {
        MTPackage(builtIn: "siunitx", commands: siunitxCommands(startingWith: Result { try MTSiunitxState(preamble: preamble) }))
    }

    private static func siunitxCommands(startingWith state: Result<MTSiunitxState, Error>) -> [String: Command] {
        func command(_ body: @escaping (inout MTSiunitxCommand) throws -> [MTMathAtom]) -> Command {
            .list { $0.siunitx($1, state, body) }
        }
        let unit = command { command in
            let unit = try command.next()
            return try command.formatter(unit: unit).unit(unit)
        }
        let quantityList = command { command in
            let numbers = try command.next(), unit = try command.next()
            return try command.formatter(unit: unit).list(numbers, unit)
        }
        let quantityRange = command { command in
            let start = try command.next(), end = try command.next(), unit = try command.next()
            return try command.formatter(unit: unit).range(start, end, unit)
        }
        return [
            "num": command { try $0.formatter().number($0.next()) },
            "unit": unit,
            "qty": command { command in
                let number = try command.next(), unit = try command.next()
                return try command.formatter(unit: unit).quantity(number, unit)
            },
            "ang": command { command in
                let formatter = try command.formatter()
                return try formatter.sexagesimal(command.next(), formatter.options.angle)
            },
            "duration": command { command in
                let formatter = try command.formatter()
                return try formatter.sexagesimal(command.next(), formatter.options.duration)
            },
            "numlist": command { try $0.formatter().list($0.next()) },
            "numproduct": command { try $0.formatter().product($0.next()) },
            "numrange": command { try $0.formatter().range($0.next(), $0.next()) },
            "qtylist": quantityList,
            "qtyproduct": command { command in
                let numbers = try command.next(), unit = try command.next()
                return try command.formatter(unit: unit).product(numbers, unit)
            },
            "qtyrange": quantityRange,
            "complexnum": command { try $0.formatter().complexNumber($0.next()) },
            "complexqty": command { command in
                let number = try command.next(), unit = try command.next()
                return try command.formatter(unit: unit).complexNumber(number, unit)
            },

            // The commands of version 2
            "si": unit,
            "SI": command { command in
                let number = try command.next(), unitInFront = try command.nextOption(), unit = try command.next()
                let formatter = try command.formatter(unit: unit)
                let front = try formatter.unit(unitInFront ?? ""), quantity = try formatter.quantity(number, unit)
                if let group = quantity.first?.lineGroup { front.setLineGroup(group) }
                return front + quantity
            },
            "SIlist": quantityList,
            "SIrange": quantityRange,

            // Settings
            "sisetup": command {
                try $0.state.options.set($0.next())
                return []
            },
            "DeclareSIUnit": command {
                try $0.state.units.declareUnit($0.nextName(), $0.next(), options: $0.options)
                return []
            },
            "DeclareSIPrefix": command {
                try $0.state.units.declarePrefix($0.nextName(), $0.next(), power: $0.nextInteger())
                return []
            },
            // The power of a binary prefix is only used in text
            "DeclareBinaryPrefix": command {
                try $0.state.units.declarePrefix($0.nextName(), $0.next(), power: nil)
                _ = try $0.next()
                return []
            },
            "DeclareSIPower": command {
                let before = try $0.nextName(), after = try $0.nextName(), power = try $0.next()
                $0.state.units.declarePower(before, power, isBefore: true)
                $0.state.units.declarePower(after, power, isBefore: false)
                return []
            },
            "DeclareSIPrePower": command {
                try $0.state.units.declarePower($0.nextName(), $0.next(), isBefore: true)
                return []
            },
            "DeclareSIPostPower": command {
                try $0.state.units.declarePower($0.nextName(), $0.next(), isBefore: false)
                return []
            },
            "DeclareSIQualifier": command {
                try $0.state.units.declareQualifier($0.nextName(), $0.next())
                return []
            },
        ]
    }
}

/// What the settings of a formula change.
struct MTSiunitxState {
    var options = MTSiunitxOptions()
    var units = MTSiunitxUnitTable()
    /// Whether the formula is the value of an option or a unit.
    var isInsideOption = false
}

extension MTSiunitxState {

    fileprivate init(preamble: String) throws {
        let tables = MTCommandTables(packages: [.siunitx], added: MTCommandTables.AddedSymbols())
        var builder = MTMathListBuilder(string: preamble, tables: tables)
        let list = builder.buildInternal(false)
        if builder.hasCharacters { builder.setError(.mismatchBraces, message: "Mismatched braces") }
        if let error = builder.error { throw MTSiunitxError("Invalid preamble of siunitx: \(error.localizedDescription)") }
        guard list?.atoms.isEmpty ?? true else {
            throw MTSiunitxError("Invalid preamble of siunitx: only \\sisetup and commands that declare something can be in it")
        }
        self = builder.packageState[MTPackage.siunitx.name] as? MTSiunitxState ?? MTSiunitxState()
    }
}

/// A command with its options and arguments, which are read one after the other.
private struct MTSiunitxCommand {

    let name: String
    var builder: MTMathListBuilder
    var state: MTSiunitxState
    private(set) var options = ""

    init(_ name: String, _ builder: MTMathListBuilder, _ state: MTSiunitxState) throws {
        self.name = name
        self.builder = builder
        self.state = state
        self.options = try self.nextOption() ?? ""
    }

    /// The text of the next argument, which has to exist.
    mutating func next() throws -> String {
        guard let text = builder.verbatimArgument(of: name) else { throw builder.siunitxError }
        return text
    }

    /// The text of the next argument in square brackets.
    mutating func nextOption() throws -> String? {
        let text = builder.verbatimOptionalArgument(of: name)
        if builder.error != nil { throw builder.siunitxError }
        return text
    }

    /// The name of the command in the next argument, which can also be without braces.
    mutating func nextName() throws -> String {
        if builder.nextIs("\\") {
            _ = builder.getNextCharacter()
            let name = builder.readCommand()
            if !name.isEmpty { return name }
        } else if case .command(let name)? = MTSiunitxUnitReader.tokens(in: try self.next()).first {
            return name
        }
        throw MTSiunitxError("Missing command after \\\(name)")
    }

    mutating func nextInteger() throws -> Int {
        let text = try self.next().trimmingCharacters(in: .whitespaces)
        guard let value = Int(text) else { throw MTSiunitxError("'\(text)' is not an integer in \\\(name)") }
        return value
    }

    /// Writes what the command stands for. The options of the unit come first here, but they apply again where a unit
    /// or a single quantity is written. As in the package, those of the command only win for several numbers together.
    func formatter(unit: String = "") throws -> MTSiunitxFormatter {
        var formatter = try MTSiunitxFormatter(options: state.options, units: state.units, builder: builder).applyingOptions(of: unit)
        try formatter.options.set(options)
        return formatter
    }
}

extension MTMathListBuilder {

    /// The error that has stopped the parser, for passing it on.
    fileprivate var siunitxError: MTSiunitxError { MTSiunitxError(self.error?.localizedDescription ?? "") }

    /// Runs a command, starting with the given state if the formula has not changed it. Reports what goes wrong as the
    /// error of the formula.
    fileprivate mutating func siunitx(_ name: String, _ state: Result<MTSiunitxState, Error>,
                                      _ body: (inout MTSiunitxCommand) throws -> [MTMathAtom]) -> MTMathList? {
        let key = MTPackage.siunitx.name
        do {
            let state = try self.packageState[key] as? MTSiunitxState ?? state.get()
            // The value would be needed again to write the number inside it, without an end
            if state.isInsideOption { throw MTSiunitxError("\\\(name) cannot be part of an option or a unit of siunitx") }
            var command = try MTSiunitxCommand(name, self, state)
            let atoms = try body(&command)
            self.currentCharIndex = command.builder.currentCharIndex
            self.packageState[key] = command.state
            return MTMathList(atoms: atoms)
        } catch {
            self.setError((error as? MTSiunitxError)?.message ?? error.localizedDescription)
            return nil
        }
    }
}

// MARK: - MTSiunitxFormatter

/// Writes numbers, units and quantities as atoms.
struct MTSiunitxFormatter {

    var options: MTSiunitxOptions
    let units: MTSiunitxUnitTable
    /// The formula with the command, whose settings apply to options and unparsed arguments as well.
    let builder: MTMathListBuilder

    /// With the options that the only unit in the text has, if it has some.
    func applyingOptions(of unit: String) throws -> MTSiunitxFormatter {
        let tokens = MTSiunitxUnitReader.tokens(in: unit)
        guard tokens.count == 1, case .command(let name) = tokens[0], let options = units.options[name] else { return self }
        var formatter = self
        try formatter.options.set(options)
        return formatter
    }

    // MARK: Atoms

    static var open: MTMathAtom { MTMathAtom(type: .open, value: "(") }
    static var close: MTMathAtom { MTMathAtom(type: .close, value: ")") }

    /// The atom of a character or a command.
    func symbol(_ token: String) -> MTMathAtom {
        token.hasPrefix("\\") ? MTMhchemParser.symbol(String(token.dropFirst())) : MTMathAtomFactory.atom(forCharacter: Character(token))!
    }

    /// The same symbol without space around it.
    static func ordinary(_ atom: MTMathAtom) -> MTMathAtom {
        guard [.binaryOperator, .relation, .punctuation, .open, .close].contains(atom.type) else { return atom }
        let ordinary = MTMathAtom(type: .ordinary, value: atom.nucleus)
        ordinary.fontStyle = atom.fontStyle
        ordinary.superScript = atom.superScript
        ordinary.subScript = atom.subScript
        ordinary.lineGroup = atom.lineGroup
        return ordinary
    }

    // MARK: LaTeX

    /// Parses the value of an option that stands between digits. A comma has no space after it there.
    func marker(_ text: String) throws -> [MTMathAtom] {
        text == "," ? [MTMathAtom(type: .ordinary, value: ",")] : try self.latex(text)
    }

    /// Parses the value of an option.
    func latex(_ text: String) throws -> [MTMathAtom] {
        try self.math(text, isInsideOption: true)
    }

    /// Parses the value of an option that stands between numbers, such as ` to `. Without commands it is text, in which
    /// spaces count and two hyphens are a dash.
    func words(_ text: String) throws -> [MTMathAtom] {
        guard !text.contains(where: { "\\$^_{}~".contains($0) }) else { return try self.latex(text) }
        let words = text.split { $0.isWhitespace }.map { word -> String in
            word.contains { $0.isLetter } ? "\\text{\(word)}" : word.replacingOccurrences(of: "--", with: "\\textendash ")
        }
        if words.isEmpty { return try self.latex(text.isEmpty ? "" : "\\ ") }
        return try self.latex((text.first!.isWhitespace ? "\\ " : "") + words.joined(separator: "\\ ")
            + (text.last!.isWhitespace ? "\\ " : ""))
    }

    /// Characters that occur in units, and that the parser does not know. The micro sign becomes a letter, because
    /// not every font has it. For Swift the ohm and angstrom signs are the same as the letters.
    private static let characters: [Character: String] = [
        "\u{00B0}": "{\\degree}", "\u{00B5}": "{\\mu}", "\u{03BC}": "{\\mu}", "\u{03A9}": "{\\Omega}", "\u{00C5}": "{\\AA}",
        "\u{2032}": "{}^{\\prime}", "\u{2033}": "{}^{\\prime\\prime}", "\u{00B7}": "\\cdot ", "\u{2212}": "-", "\u{2013}": "\\textendash ", "~": "\\ ",
    ]
    private static let superscripts: [Character: Character] = [
        "\u{2070}": "0", "\u{00B9}": "1", "\u{00B2}": "2", "\u{00B3}": "3", "\u{2074}": "4", "\u{2075}": "5", "\u{2076}": "6",
        "\u{2077}": "7", "\u{2078}": "8", "\u{2079}": "9", "\u{207A}": "+", "\u{207B}": "-",
    ]

    /// Writes exponents such as the one in `m\u{00B2}` with `^`.
    static func withPlainExponents(_ text: String) -> String {
        guard text.utf8.contains(where: { $0 >= 0x80 }) else { return text }
        var result = "", exponent = ""
        for character in text {
            if let digit = superscripts[character] {
                exponent.append(digit)
                continue
            }
            if !exponent.isEmpty { result += "^{\(exponent)}" }
            exponent = ""
            result.append(character)
        }
        return result + (exponent.isEmpty ? "" : "^{\(exponent)}")
    }

    /// Replaces what is common in a document, but unknown to the parser.
    private static func supported(_ text: String) throws -> String {
        let characters = Array(text)
        var result = ""
        /// The groups around the current character: whether they contain text, and what to write at their end.
        var groups = [(isText: Bool, end: String)]()
        var i = 0
        /// Moves behind all characters from here on that fulfill the condition, and returns how many there were.
        func skip(while condition: (Character) -> Bool) -> Int {
            let start = i
            while i < characters.count && condition(characters[i]) { i += 1 }
            return i - start
        }
        while i < characters.count {
            let character = characters[i]
            let isInText = groups.last?.isText ?? false
            i += 1
            switch character {
            case "{":
                result.append(character)
                groups.append((isInText, "}"))
            case "}": result += groups.popLast()?.end ?? "}"
            case "-" where isInText && i < characters.count && characters[i] == "-":
                i += 1
                result += "{\\textendash}"
            case "'" where !isInText:
                result += "^{\(String(repeating: "\\prime", count: skip { $0 == "'" } + 1))}"
            case "\\":
                let start = i
                guard skip(while: { $0.isASCIILetter }) > 0 else {
                    result.append(character)
                    if i < characters.count { result.append(characters[i]) }
                    i += 1
                    continue
                }
                let name = String(characters[start ..< i])
                let end = i
                _ = skip { $0.isWhitespace }
                guard ["text", "mbox", "ensuremath"].contains(name), i < characters.count, characters[i] == "{" else {
                    i = end
                    result += "\\" + name
                    continue
                }
                i += 1
                if name != "ensuremath" {
                    result += "\\text{"
                    groups.append((true, "}"))
                } else {
                    // The spaces separate the content from the names of commands
                    result += isInText ? "{" : " "
                    groups.append((false, isInText ? "}" : " "))
                }
            default:
                let replacement = self.characters[character]
                // The parser would leave out the character
                if replacement == nil && !isInText && !character.isASCII && !character.isWhitespace
                    && MTMathAtomFactory.atom(forCharacter: character) == nil {
                    throw MTSiunitxError("The character '\(character)' has to be inside \\text")
                }
                result += replacement ?? String(character)
            }
        }
        return result
    }

    /// Parses a part of the formula.
    func math(_ text: String, isInsideOption: Bool = false) throws -> [MTMathAtom] {
        if text.isEmpty { return [] }
        var builder = MTMathListBuilder(string: try Self.supported(Self.withPlainExponents(text)), tables: self.builder.tables)
        builder.styleChoices = self.builder.styleChoices
        builder.packageState = self.builder.packageState
        builder.packageState[MTPackage.siunitx.name] = MTSiunitxState(options: options, units: units, isInsideOption: isInsideOption)
        let list = builder.buildInternal(false)
        if builder.hasCharacters { builder.setError(.mismatchBraces, message: "Mismatched braces: \(text)") }
        if builder.error != nil { throw builder.siunitxError }
        return list?.atoms ?? []
    }
}
