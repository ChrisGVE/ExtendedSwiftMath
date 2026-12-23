//
//  MTMathListBuilder+Siunitx.swift
//  ExtendedSwiftMath
//
//  The commands of the LaTeX `siunitx` package.
//

import Foundation

public extension MTPackage {

    /// The LaTeX `siunitx` package: numbers with `\num`.
    static let siunitx = MTPackage(builtIn: "siunitx", commands: [
        "num": .list { $0.siunitx($1) { try $0.number(try $1.next()) } },
    ])
}

extension MTMathListBuilder {

    /// The arguments of a command, which are read one after the other.
    fileprivate struct SiunitxArguments {
        let command: String
        var builder: MTMathListBuilder

        /// The text of the next argument, which has to exist.
        mutating func next() throws -> String {
            guard let text = builder.verbatimArgument(of: command) else { throw builder.siunitxError }
            return text
        }

        /// The text of the next argument in square brackets.
        mutating func nextOption() throws -> String? {
            let text = builder.verbatimOptionalArgument(of: command)
            if builder.error != nil { throw builder.siunitxError }
            return text
        }
    }

    /// The error that has stopped the parser, for passing it on.
    fileprivate var siunitxError: MTSiunitxError { MTSiunitxError(self.error?.localizedDescription ?? "") }

    /// Reads the options of a command and then runs it. Reports what goes wrong as the error of the formula.
    fileprivate mutating func siunitx(_ command: String,
                                      _ body: (MTSiunitxFormatter, inout SiunitxArguments) throws -> [MTMathAtom]) -> MTMathList? {
        var arguments = SiunitxArguments(command: command, builder: self)
        defer {
            self.currentCharIndex = arguments.builder.currentCharIndex
            self.error = arguments.builder.error
        }
        do {
            var formatter = MTSiunitxFormatter(tables: self.tables, mathMode: self.mathMode)
            if let options = try arguments.nextOption() { try formatter.options.set(options) }
            return MTMathList(atoms: try body(formatter, &arguments))
        } catch {
            arguments.builder.setError((error as? MTSiunitxError)?.message ?? error.localizedDescription)
            return nil
        }
    }
}

// MARK: - MTSiunitxFormatter

/// Writes numbers, units and quantities as atoms.
struct MTSiunitxFormatter {

    var options = MTSiunitxOptions()
    /// What the commands inside options and unparsed arguments mean.
    let tables: MTCommandTables
    let mathMode: MTMathListBuilder.MathMode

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

    /// Parses a part of the formula.
    func math(_ text: String) throws -> [MTMathAtom] {
        if text.isEmpty { return [] }
        var builder = MTMathListBuilder(string: text, tables: tables)
        builder.mathMode = mathMode
        let list = builder.buildInternal(false)
        if builder.hasCharacters { builder.setError(.mismatchBraces, message: "Mismatched braces: \(text)") }
        if builder.error != nil { throw builder.siunitxError }
        return list?.atoms ?? []
    }
}
