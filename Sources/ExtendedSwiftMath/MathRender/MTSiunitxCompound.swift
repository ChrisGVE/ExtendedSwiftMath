//
//  MTSiunitxCompound.swift
//  ExtendedSwiftMath
//
//  The lists, products, ranges and complex numbers of the LaTeX `siunitx` package.
//

import Foundation

// MARK: - Several numbers

extension MTSiunitxFormatter {

    /// What stands between several numbers.
    private struct Separators {
        /// In front of the first number, if there are more.
        var start = [MTMathAtom]()
        /// Between only two numbers.
        var pair: [MTMathAtom]
        var middle: [MTMathAtom]
        var last: [MTMathAtom]
    }

    /// Writes numbers that are separated by semicolons. All of them have the unit, if there is one.
    func list(_ text: String, _ unit: String? = nil) throws -> [MTMathAtom] {
        let separators = Separators(pair: try self.words(options.listPairSeparator), middle: try self.words(options.listSeparator),
                                    last: try self.words(options.listFinalSeparator))
        return try self.compound(MTSiunitxOptions.parts(of: text, separatedBy: ";"), unit, options.list, separators)
    }

    /// Writes numbers that are separated by the letter x.
    func product(_ text: String, _ unit: String? = nil) throws -> [MTMathAtom] {
        let isPhrase = options.productMode == .phrase
        let separator = isPhrase ? try self.words(options.productPhrase) : try self.latex("{}\(options.productSymbol){}")
        let separators = Separators(pair: separator, middle: separator, last: separator)
        return try self.compound(MTSiunitxOptions.parts(of: text, separatedBy: "x"), unit, options.product, separators)
    }

    /// Writes two numbers.
    func range(_ start: String, _ end: String, _ unit: String? = nil) throws -> [MTMathAtom] {
        let separator = try self.words(options.rangePhrase)
        let separators = Separators(start: try self.words(options.rangeOpenPhrase), pair: separator, middle: separator, last: separator)
        return try self.compound([start, end], unit, options.range, separators)
    }

    private func compound(_ texts: [String], _ unit: String?, _ style: MTSiunitxOptions.Compound,
                          _ separators: Separators) throws -> [MTMathAtom] {
        let texts = texts.filter { !$0.allSatisfy { $0.isWhitespace } }
        if texts.isEmpty { return [] }
        if let unit = unit, style.hasIndependentPrefix, options.prefixMode == .combineExponent, texts.count > 1 {
            let atoms = try separators.start + self.joined(texts.map { try self.quantity($0, unit) }, separators)
            atoms.extendLineGroups()
            return atoms
        }

        var formatter = self
        let isRepeated = unit != nil && style.units == .repeat
        // The uncertainties belong to one number each, also if the package adds brackets to them in `\qty`
        formatter.options.separateUncertaintyUnits = .bracket
        if unit != nil && !isRepeated { formatter.options.bracketsAmbiguousNumbers = false }

        var items = [[MTMathAtom]](), exponent = [MTMathAtom](), unitLatex = MTSiunitxUnitLatex()
        if options.parsesNumbers {
            let isPower = style.units == .power || style.units == .bracketPower
            // A prefix that becomes a power of ten is the same for all numbers
            let isCombined = !isRepeated && texts.count > 1
                && (style.exponents != .individual || unit != nil && options.prefixMode == .extractExponent)
            var numbers = try texts.compactMap { try MTSiunitxNumber.read($0, options: options) }
            if numbers.isEmpty { return [] }
            let firstExponent = isCombined && isPower ? try numbers[0].exponentValue() : 0
            var extractedExponent = 0
            unitLatex = try self.unitLatex(unit ?? "", factor: isPower ? texts.count : 1, for: &numbers) {
                if isCombined && isPower { extractedExponent = try $0[0].exponentValue() - firstExponent }
                try self.process(&$0, haveSameExponent: isCombined || unit != nil && options.prefixMode == .combineExponent)
            }
            if isCombined {
                if isPower && style.exponents == .individual {
                    // The product contains the power of ten of each number, but that of the unit only once
                    let value = try numbers[0].exponentValue()
                    numbers[0].setExponent(value + (numbers.count - 1) * (value - extractedExponent))
                }
                exponent = try self.exponent(of: numbers[0], isCommon: true)
                for i in numbers.indices { numbers[i].removeExponent() }
                formatter.options.printsZeroExponent = false
            }
            items = try numbers.map {
                isRepeated ? try formatter.atoms(of: $0, unit: unitLatex)
                    : try formatter.atoms(of: $0, hasCommonExponent: !exponent.isEmpty).inLineGroup()
            }
        } else {
            unitLatex = try self.unitLatex(unit ?? "")
            items = try texts.map {
                let number = try self.math($0).inLineGroup()
                return isRepeated ? try self.joined(number, unitLatex) : number
            }
        }

        let hasUnitBrackets = unit != nil && (style.units == .bracket || style.units == .bracketPower)
        let open = try self.latex(style.openBracket), close = try self.latex(style.closeBracket)
        let start = items.count > 1 ? separators.start : []
        var atoms = self.joined(items, separators)
        if !exponent.isEmpty {
            let hasBrackets = hasUnitBrackets || style.exponents == .combineBracket
            atoms = start + (hasBrackets ? open + atoms + close : atoms) + exponent
        } else {
            atoms = hasUnitBrackets ? open + start + atoms + close : start + atoms
        }
        // A line can break behind the separators. Brackets and a common exponent stay with the number next to them.
        atoms.extendLineGroups()
        return isRepeated ? atoms : try self.joined(atoms, unitLatex)
    }

    /// Changes numbers as the options say. They can all get the exponent of the first one.
    private func process(_ numbers: inout [MTSiunitxNumber], haveSameExponent: Bool) throws {
        try numbers[0].process(options)
        var options = self.options
        if haveSameExponent {
            options.exponentMode = .fixed
            options.fixedExponent = try numbers[0].exponentValue()
        }
        for i in numbers.indices.dropFirst() { try numbers[i].process(options) }
    }

    private func joined(_ items: [[MTMathAtom]], _ separators: Separators) -> [MTMathAtom] {
        var atoms = [MTMathAtom]()
        for (index, item) in items.enumerated() {
            if index > 0 {
                let separator = items.count == 2 ? separators.pair : index == items.count - 1 ? separators.last : separators.middle
                atoms += separator.map { $0.copy() }
            }
            atoms += item
        }
        return atoms
    }
}

// MARK: - Complex numbers

extension MTSiunitxFormatter {

    /// Writes a complex number, which is a sum like `1+2i`, or a magnitude and a phase like `1:30`.
    func complexNumber(_ text: String, _ unit: String = "") throws -> [MTMathAtom] {
        // The brackets would look like those around the whole number
        var formatter = self
        formatter.options.bracketsNegativeNumbers = false
        let parts = MTSiunitxOptions.parts(of: text, separatedBy: ":")
        if parts.count > 1 {
            guard parts.count == 2, !parts.contains(where: { $0.allSatisfy { $0.isWhitespace } }) else {
                throw MTSiunitxError("Invalid polar form '\(text)'")
            }
            return try formatter.polar(parts[0], parts[1], unit)
        }
        return options.parsesNumbers ? try formatter.cartesian(text, unit) : try self.quantity(text, unit)
    }

    private func cartesian(_ text: String, _ unit: String) throws -> [MTMathAtom] {
        let number = try MTSiunitxNumber.readComplex(text, options: options)
        var numbers = [number.real, number.imaginary].compactMap { $0 }
        if numbers.isEmpty { return [] }
        let unit = try self.unitLatex(unit, for: &numbers, process: self.processWithSameExponent)
        guard var imaginary = numbers.last, number.imaginary != nil else { return try self.atoms(of: numbers[0], unit: unit) }

        let exponent = try self.exponent(of: imaginary, isCommon: true)
        for i in numbers.indices { numbers[i].removeExponent() }
        var formatter = self
        formatter.options.printsZeroExponent = false
        var atoms = numbers.count > 1 ? try formatter.parts(of: numbers[0]).atoms : []
        if !atoms.isEmpty && imaginary.sign.isEmpty { imaginary.sign = "+" }
        imaginary.removeExponent()
        atoms += try formatter.imaginary(imaginary)
        if !exponent.isEmpty && options.bracketsAmbiguousNumbers || !unit.isEmpty && numbers.count > 1 {
            atoms = [Self.open] + atoms + [Self.close]
        }
        return try self.joined((atoms + exponent).inLineGroup(), unit)
    }

    /// Writes a number with the imaginary unit, which can stand on both sides of the digits. Without brackets, the
    /// imaginary unit in 4.5 ± 0.6 i would seem to belong only to the uncertainty, and in i 4.5 ± 0.6 only to the number.
    private func imaginary(_ number: MTSiunitxNumber) throws -> [MTMathAtom] {
        let root = try self.latex(options.complexRoot)
        let signs = self.signs(of: number)
        var digits = number
        (digits.comparator, digits.sign) = ("", "")
        let isOne = (number.integer.isEmpty || number.integer == "1") && number.decimals.isEmpty && !number.keepsDecimalMarker
            && number.uncertainties.isEmpty
        var formatter = self
        formatter.options.printsMantissaPlus = false
        var parts = isOne && !options.printsComplexUnity ? NumberParts() : try formatter.parts(of: digits)
        if !parts.tolerance.isEmpty && options.bracketsAmbiguousNumbers { parts.addBrackets() }
        return signs.comparator + signs.sign + (options.complexRootPosition == .afterNumber ? parts.atoms + root : root + parts.atoms)
    }

    /// Gives both parts the larger one of their exponents.
    private func processWithSameExponent(_ numbers: inout [MTSiunitxNumber]) throws {
        for i in numbers.indices { try numbers[i].process(options) }
        let exponents = try numbers.map { try $0.exponentValue() }
        guard let largest = exponents.max(), let smaller = exponents.firstIndex(where: { $0 != largest }) else { return }
        var options = self.options
        options.exponentMode = .fixed
        options.fixedExponent = largest
        try numbers[smaller].process(options)
        // A zero keeps its exponent
        numbers[smaller].setExponent(largest)
    }

    private func polar(_ magnitude: String, _ phase: String, _ unit: String) throws -> [MTMathAtom] {
        var phaseFormatter = self
        phaseFormatter.options.inputExponentMarkers = ""
        let phase = try phaseFormatter.polarPhase(phase)
        var atoms: [MTMathAtom], unitLatex: MTSiunitxUnitLatex
        if options.parsesNumbers {
            guard let number = try MTSiunitxNumber.read(magnitude, options: options) else {
                throw MTSiunitxError("Invalid number '\(magnitude)'")
            }
            var numbers = [number]
            unitLatex = try self.unitLatex(unit, for: &numbers) { try $0[0].process(options) }
            atoms = try self.atoms(of: numbers[0])
        } else {
            atoms = try self.math(magnitude)
            unitLatex = try self.unitLatex(unit)
        }
        atoms += try self.latex("\\angle") + phase
        return try self.joined(atoms.inLineGroup(), unitLatex)
    }

    private func polarPhase(_ text: String) throws -> [MTMathAtom] {
        if options.parsesNumbers, let number = try MTSiunitxNumber.read(text, options: options),
           !(number.comparator.isEmpty && number.uncertainties.isEmpty) {
            throw MTSiunitxError("Invalid number '\(text)'")
        }
        var atoms = try self.number(text)
        // After the angle sign, the sign would get the space of a subtraction
        if atoms.first?.type == .binaryOperator { atoms[0] = Self.ordinary(atoms[0]) }
        if options.complexAngleUnit == .radians { return atoms }
        let formatter = try self.applyingOptions(of: options.complexDegreeSymbol)
        return try formatter.joined(atoms, formatter.unitLatex(options.complexDegreeSymbol))
    }
}
