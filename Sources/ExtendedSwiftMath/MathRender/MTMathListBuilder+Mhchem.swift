//
//  MTMathListBuilder+Mhchem.swift
//  ExtendedSwiftMath
//
//  The commands of the LaTeX `mhchem` package.
//

import Foundation

public extension MTPackage {

    /// The LaTeX `mhchem` package: chemical formulas with `\ce`, and quantities with units with `\pu`.
    static let mhchem = MTPackage(builtIn: "mhchem", commands: [
        "ce": .list { $0.chemicalNotation(of: $1, parsedBy: MTMhchemParser.formula) },
        "pu": .list { $0.chemicalNotation(of: $1, parsedBy: MTMhchemUnitParser.quantity) },
    ])
}

extension MTMathListBuilder {

    /// Reads the argument of `\ce` or `\pu` and parses the formula or the quantity in it. Returns nil and sets the
    /// error if it is invalid.
    fileprivate mutating func chemicalNotation(of command: String,
                                               parsedBy parse: (MTMhchemSource, Range<Int>) -> MTMathList?) -> MTMathList? {
        guard let text = self.verbatimArgument(of: command) else { return nil }
        let source = MTMhchemSource(text, tables: self.tables)
        source.packageState = self.packageState
        source.styleChoices = self.styleChoices
        let list = parse(source, 0 ..< source.text.count)
        if let error = source.error {
            if self.error == nil { self.error = error }
            return nil
        }
        return list
    }
}
