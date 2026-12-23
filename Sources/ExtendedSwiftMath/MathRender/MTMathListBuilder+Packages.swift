//
//  MTMathListBuilder+Packages.swift
//  ExtendedSwiftMath
//
//  What the commands of a package use to read their arguments.
//

import Foundation

extension MTMathListBuilder {

    // MARK: - Arguments

    /// Reads and parses an argument, in braces or a single symbol. Reports an error and returns nil if there is none.
    public mutating func requiredArgument(of command: String) -> MTMathList? {
        if self.nextIs("}") || !self.hasCharacters {
            self.setError(.invalidCommand, message: "Missing argument for \\\(command)")
            return nil
        }
        return self.buildInternal(true)
    }

    /// Reads and parses an argument in square brackets. Returns nil if there is none.
    public mutating func optionalArgument() -> MTMathList? {
        guard self.nextIs("[") else { return nil }
        _ = self.getNextCharacter()
        return self.buildInternal(false, stopChar: "]")
    }

    /// Reads the text of an argument in braces without parsing it. Reports an error and returns nil if there is none.
    public mutating func verbatimArgument(of command: String) -> String? {
        guard self.nextIs("{") else {
            self.setError(.characterNotFound, message: "Missing { after \\\(command)")
            return nil
        }
        _ = self.getNextCharacter()
        let start = self.currentCharIndex
        var depth = 1
        while self.hasCharacters {
            let index = self.currentCharIndex
            switch self.getNextCharacter() {
            case "\\":
                if self.hasCharacters { _ = self.getNextCharacter() }
            case "{":
                depth += 1
            case "}":
                depth -= 1
                if depth == 0 { return String(self.string[start ..< index]) }
            default: break
            }
        }
        self.setError(.mismatchBraces, message: "Missing closing brace")
        return nil
    }

    /// Reads the text of an argument in square brackets without parsing it. Returns nil if there is none.
    mutating func verbatimOptionalArgument(of command: String) -> String? {
        guard self.nextIs("[") else { return nil }
        _ = self.getNextCharacter()
        let start = self.currentCharIndex
        var depth = 0
        while self.hasCharacters {
            let index = self.currentCharIndex
            switch self.getNextCharacter() {
            case "\\":
                if self.hasCharacters { _ = self.getNextCharacter() }
            case "{": depth += 1
            case "}": depth -= 1
            case "]" where depth == 0: return String(self.string[start ..< index])
            default: break
            }
        }
        self.setError(.characterNotFound, message: "Missing ] after \\\(command)")
        return nil
    }

    /// Whether the next character other than a space is `character`. Consumes only the spaces.
    public mutating func nextIs(_ character: Character) -> Bool {
        while self.hasCharacters && self.string[self.currentCharIndex] == " " {
            _ = self.getNextCharacter()
        }
        return self.hasCharacters && self.string[self.currentCharIndex] == character
    }

    /// Reads an argument only if it is in braces.
    mutating func bracedArgument() -> MTMathList? {
        self.nextIs("{") ? self.buildInternal(true) : nil
    }

    // MARK: - Errors

    /// Reports that a command is used wrongly. Only the first error of a formula is kept.
    public mutating func setError(_ message: String) {
        self.setError(.invalidCommand, message: message)
    }

    // MARK: - Results

    /// Puts the content between two delimiters. They grow with the content if `stretches`.
    func delimited(_ left: String, _ content: MTMathList?, _ right: String, stretches: Bool = true) -> MTInner {
        let inner = MTInner()
        let leftBoundary = MTCommandTables.base.boundary(forDelimiter: left)
        let rightBoundary = MTCommandTables.base.boundary(forDelimiter: right)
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
}
