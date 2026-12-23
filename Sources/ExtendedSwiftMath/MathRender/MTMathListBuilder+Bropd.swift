//
//  MTMathListBuilder+Bropd.swift
//  ExtendedSwiftMath
//
//  Commands of the LaTeX `bropd` package: brackets and differentials.
//

import Foundation

public extension MTPackage {

    /// The LaTeX `bropd` package: brackets that choose their kind, and derivatives. `\odd` and `\pdd` are not part of
    /// the original.
    static let bropd = MTPackage(builtIn: "bropd", commands: [
        "br": .atom { $0.automaticBrackets($1) },
        "od": .atom { $0.ordinaryDerivative($1) },
        "odd": .atom { $0.higherDerivative($1) },
        "pdd": .atom { $0.higherDerivative($1) },
        "pd": .list { $0.partialDerivative($1) },
    ])
}

extension MTMathListBuilder {

    // MARK: - Brackets

    /// How many levels of `\br` the part read last contains.
    private var bracketLevels: Int {
        get { self.packageState[MTPackage.bropd.name] as? Int ?? 0 }
        set { self.packageState[MTPackage.bropd.name] = newValue }
    }

    /// `\br{x}` puts brackets around its content that grow with it. Their kind depends on the levels
    /// of `\br` inside: parentheses, then square brackets, then braces, and then parentheses again.
    fileprivate mutating func automaticBrackets(_ command: String) -> MTMathAtom? {
        let levelsBefore = self.bracketLevels
        self.bracketLevels = 0
        guard let content = self.requiredArgument(of: command) else { return nil }
        let level = self.bracketLevels
        self.bracketLevels = max(levelsBefore, level + 1)
        let (left, right) = [("(", ")"), ("[", "]"), ("lbrace", "rbrace")][level % 3]
        return self.delimited(left, content, right)
    }

    // MARK: - Differentials

    /// `\od{y}{x}` and `\od[n]{y}{x}`.
    fileprivate mutating func ordinaryDerivative(_ command: String) -> MTMathAtom? {
        let order = self.optionalArgument()
        guard let function = self.requiredArgument(of: command),
              let variable = self.requiredArgument(of: command) else { return nil }
        return Self.derivative(isPartial: false, order: order, of: function, by: [(variable, order)])
    }

    /// `\pd{u}{t}`, `\pd[n]{u}{t}` and `\pd{u}{x,x,t}`, where the order follows from the number of variables.
    ///
    /// Without a function, `\pd{}{x}{a+b}` puts the third argument in brackets after the derivative.
    /// `\pd{!}{x}` has neither a function nor brackets.
    fileprivate mutating func partialDerivative(_ command: String) -> MTMathList? {
        let order = self.optionalArgument()
        guard var function = self.requiredArgument(of: command),
              let variables = self.requiredArgument(of: command) else { return nil }
        let takesBrackets = function.atoms.isEmpty
        if function.atoms.count == 1 && function.atoms[0].nucleus == "!" { function = MTMathList() }

        let derivative: MTFraction
        if let order = order {
            derivative = Self.derivative(isPartial: true, order: order, of: function, by: [(variables, order)])
        } else {
            derivative = Self.partialDerivative(of: function, by: Self.separated(variables))
        }
        guard takesBrackets && self.nextIs("{") else { return self.error == nil ? MTMathList(atom: derivative) : nil }
        guard let brackets = self.automaticBrackets(command) else { return nil }
        return MTMathList(atoms: [derivative, brackets])
    }

    /// `\odd{y}{x}{n}` is the derivative of order n, and `\pdd{u}{x}{y}` the second one by two variables.
    /// They are not part of the package.
    fileprivate mutating func higherDerivative(_ command: String) -> MTMathAtom? {
        guard let function = self.requiredArgument(of: command),
              let variable = self.requiredArgument(of: command),
              let last = self.requiredArgument(of: command) else { return nil }
        if command == "pdd" {
            return Self.partialDerivative(of: function, by: [variable, last])
        }
        return Self.derivative(isPartial: false, order: last, of: function, by: [(variable, last)])
    }

    /// The partial derivative by each of the variables. Equal ones that follow each other are written as a power.
    private static func partialDerivative(of function: MTMathList, by variables: [MTMathList]) -> MTFraction {
        var powers = [(variable: MTMathList, latex: String, count: Int)]()
        for variable in variables {
            variable.resolveChoices(isDisplay: false) // so that they can be compared
            let latex = self.mathListToString(variable)
            if let last = powers.last, last.latex == latex {
                powers[powers.count - 1].count += 1
            } else {
                powers.append((variable, latex, 1))
            }
        }
        func order(_ count: Int) -> MTMathList? {
            count > 1 ? MTMathAtomFactory.atomList(for: String(count)) : nil
        }
        return self.derivative(isPartial: true, order: order(variables.count), of: function,
                               by: powers.map { ($0.variable, order($0.count)) })
    }

    /// The parts of the list between its commas.
    private static func separated(_ list: MTMathList) -> [MTMathList] {
        list.atoms.split(whereSeparator: { $0.type == .punctuation && $0.nucleus == "," })
            .map { MTMathList(atoms: Array($0)) }
    }
}
