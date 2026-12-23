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
    static let siunitx = MTPackage(builtIn: "siunitx", commands: [
        "num": .list { $0.siunitx($1) { command in
            let number = try command.next()
            return try command.formatter().number(number)
        } },
        "unit": .list { $0.siunitx($1) { command in
            let unit = try command.next()
            return try command.formatter(unit: unit).unit(unit)
        } },
        "qty": .list { $0.siunitx($1) { command in
            let number = try command.next(), unit = try command.next()
            return try command.formatter(unit: unit).quantity(number, unit)
        } },
        "ang": .list { $0.siunitx($1) { command in
            let angle = try command.next(), formatter = try command.formatter()
            return try formatter.sexagesimal(angle, formatter.options.angle)
        } },
        "duration": .list { $0.siunitx($1) { command in
            let duration = try command.next(), formatter = try command.formatter()
            return try formatter.sexagesimal(duration, formatter.options.duration)
        } },
        "numlist": .list { $0.siunitx($1) { try $0.formatter().list($0.next()) } },
        "numproduct": .list { $0.siunitx($1) { try $0.formatter().product($0.next()) } },
        "numrange": .list { $0.siunitx($1) { try $0.formatter().range($0.next(), $0.next()) } },
        "qtylist": .list { $0.siunitx($1) { command in
            let numbers = try command.next(), unit = try command.next()
            return try command.formatter(unit: unit).list(numbers, unit)
        } },
        "qtyproduct": .list { $0.siunitx($1) { command in
            let numbers = try command.next(), unit = try command.next()
            return try command.formatter(unit: unit).product(numbers, unit)
        } },
        "qtyrange": .list { $0.siunitx($1) { command in
            let start = try command.next(), end = try command.next(), unit = try command.next()
            return try command.formatter(unit: unit).range(start, end, unit)
        } },
        "complexnum": .list { $0.siunitx($1) { try $0.formatter().complexNumber($0.next()) } },
        "complexqty": .list { $0.siunitx($1) { command in
            let number = try command.next(), unit = try command.next()
            return try command.formatter(unit: unit).complexNumber(number, unit)
        } },
    ])
}

/// A command with its options and arguments, which are read one after the other.
private struct MTSiunitxCommand {

    let name: String
    var builder: MTMathListBuilder
    private var options = ""

    init(_ name: String, _ builder: MTMathListBuilder) throws {
        self.name = name
        self.builder = builder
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

    /// Writes what the command stands for. The options of the unit come first here, but they apply again where a unit
    /// or a single quantity is written. As in the package, those of the command only win for several numbers together.
    func formatter(unit: String = "") throws -> MTSiunitxFormatter {
        var formatter = try MTSiunitxFormatter(tables: builder.tables, mathMode: builder.mathMode).applyingOptions(of: unit)
        try formatter.options.set(options)
        return formatter
    }
}

extension MTMathListBuilder {

    /// The error that has stopped the parser, for passing it on.
    fileprivate var siunitxError: MTSiunitxError { MTSiunitxError(self.error?.localizedDescription ?? "") }

    /// Runs a command. Reports what goes wrong as the error of the formula.
    fileprivate mutating func siunitx(_ name: String, _ body: (inout MTSiunitxCommand) throws -> [MTMathAtom]) -> MTMathList? {
        do {
            var command = try MTSiunitxCommand(name, self)
            let atoms = try body(&command)
            self.currentCharIndex = command.builder.currentCharIndex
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

    var options = MTSiunitxOptions()
    var units = MTSiunitxUnitTable()
    /// What the commands inside options and unparsed arguments mean.
    let tables: MTCommandTables
    let mathMode: MTMathListBuilder.MathMode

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
        return ordinary
    }

    // MARK: LaTeX

    /// Parses the value of an option that stands between digits. A comma has no space after it there.
    func marker(_ text: String) throws -> [MTMathAtom] {
        text == "," ? [MTMathAtom(type: .ordinary, value: ",")] : try self.latex(text)
    }

    /// Parses the value of an option.
    func latex(_ text: String) throws -> [MTMathAtom] {
        // The value would be needed again to write the number inside it, without an end
        if let command = MTSiunitxNumber.tokens(in: text).first(where: { MTPackage.siunitx.commands[String($0.dropFirst())] != nil }) {
            throw MTSiunitxError("\(command) cannot be part of an option or a unit of siunitx")
        }
        return try self.math(text)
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
        guard text.contains(where: { superscripts[$0] != nil }) else { return text }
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
    private static func supported(_ text: String, isInText: Bool = false) throws -> String {
        var result = "", rest = text[...]
        while let character = rest.popFirst() {
            if character == "-" && isInText && rest.first == "-" {
                rest = rest.dropFirst()
                result += "{\\textendash}"
                continue
            }
            if character == "'" && !isInText {
                let others = rest.prefix { $0 == "'" }
                rest = rest.dropFirst(others.count)
                result += "^{\(String(repeating: "\\prime", count: others.count + 1))}"
                continue
            }
            guard character == "\\" else {
                let replacement = self.characters[character]
                // The parser would leave out the character
                if replacement == nil && !isInText && !character.isASCII && !character.isWhitespace
                    && MTMathAtomFactory.atom(forCharacter: character) == nil {
                    throw MTSiunitxError("The character '\(character)' has to be inside \\text")
                }
                result += replacement ?? String(character)
                continue
            }
            let name = rest.prefix { $0.isASCIILetter }
            if name.isEmpty {
                result.append(character)
                if let symbol = rest.popFirst() { result.append(symbol) }
                continue
            }
            rest = rest.dropFirst(name.count)
            let isText = name == "text" || name == "mbox"
            if isText || name == "ensuremath", case .group(let argument)? = MTSiunitxUnitReader.tokens(in: String(rest)).first {
                rest = rest.drop { $0 != "{" }.dropFirst(argument.count + 2)
                let argument = try MTStackGuard.run { Result { try self.supported(argument, isInText: isText) } }.get()
                result += isText ? "\\text{\(argument)}" : isInText ? "{\(argument)}" : argument + (rest.first?.isASCIILetter == true ? " " : "")
            } else {
                result += "\\" + name
            }
        }
        return result
    }

    /// Parses a part of the formula.
    func math(_ text: String) throws -> [MTMathAtom] {
        if text.isEmpty { return [] }
        var builder = MTMathListBuilder(string: try Self.supported(Self.withPlainExponents(text)), tables: tables)
        builder.mathMode = mathMode
        let list = builder.buildInternal(false)
        if builder.hasCharacters { builder.setError(.mismatchBraces, message: "Mismatched braces: \(text)") }
        if builder.error != nil { throw builder.siunitxError }
        return list?.atoms ?? []
    }
}
