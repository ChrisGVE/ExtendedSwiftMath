//
//  MTMathListBuilder+Mhchem.swift
//  ExtendedSwiftMath
//
//  The commands of the LaTeX `mhchem` package.
//

import Foundation

extension MTMathListBuilder {

    /// Reads the argument of `\ce` and parses the formula in it. Returns nil and sets the error if it is invalid.
    mutating func chemicalFormula() -> MTMathList? {
        guard let source = self.chemicalArgument(of: "ce") else { return nil }
        let list = MTMhchemParser.formula(source, 0 ..< source.text.count)
        if let error = source.error {
            if self.error == nil { self.error = error }
            return nil
        }
        return list
    }

    /// Reads the text in braces that follows a command, without interpreting it.
    private mutating func chemicalArgument(of command: String) -> MTMhchemSource? {
        while self.hasCharacters && self.string[self.currentCharIndex] == " " {
            _ = self.getNextCharacter()
        }
        guard self.hasCharacters, self.string[self.currentCharIndex] == "{" else {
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
                if depth == 0 { return MTMhchemSource(String(self.string[start ..< index])) }
            default: break
            }
        }
        self.setError(.mismatchBraces, message: "Missing closing brace")
        return nil
    }
}
