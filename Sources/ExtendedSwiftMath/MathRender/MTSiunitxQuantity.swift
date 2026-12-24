//
//  MTSiunitxQuantity.swift
//  ExtendedSwiftMath
//
//  The quantities, angles and durations of the LaTeX `siunitx` package.
//

import Foundation

// MARK: - Quantities

extension MTSiunitxFormatter {

    /// Reads and writes a number with its unit. Either of them can be empty.
    func quantity(_ number: String, _ unit: String) throws -> [MTMathAtom] {
        try self.applyingOptions(of: unit).singleQuantity(number, unit)
    }

    private func singleQuantity(_ number: String, _ unit: String) throws -> [MTMathAtom] {
        guard options.parsesNumbers else { return try self.joined(self.math(number).inLineGroup(), self.unitLatex(unit)) }
        guard let value = try MTSiunitxNumber.read(number, options: options) else { return try self.unit(unit) }
        var numbers = [value]
        let unit = try self.unitLatex(unit, for: &numbers) { try $0[0].process(options) }
        return try self.atoms(of: numbers[0], unit: unit)
    }

    /// Writes a unit as LaTeX, with its powers multiplied by `factor`. The function `process` changes the numbers as
    /// the options say. Powers of ten move between the numbers and the prefixes of the unit if the options ask for
    /// it. When they become a prefix, `process` has to give all numbers the same one.
    func unitLatex(_ unit: String, factor: Int = 1, for numbers: inout [MTSiunitxNumber],
                   process: (inout [MTSiunitxNumber]) throws -> Void) throws -> MTSiunitxUnitLatex {
        func multiplyPowers(_ units: inout [MTSiunitxUnit]) throws {
            if factor != 1 { for i in units.indices { try units[i].multiplyPower(by: Decimal(factor)) } }
        }
        switch options.prefixMode {
        case .input:
            try process(&numbers)
            return try self.unitLatex(unit, change: multiplyPowers)
        case .combineExponent:
            try process(&numbers)
            return try self.unitLatex(unit) {
                if !$0.isEmpty, let exponent = try numbers.first?.exponentValue() {
                    try $0[0].combine(withExponent: exponent, prefixes: units.prefixes)
                    for i in numbers.indices { numbers[i].removeExponent() }
                }
                try multiplyPowers(&$0)
            }
        case .extractExponent:
            var exponent = Decimal(0)
            let latex = try self.unitLatex(unit) {
                try multiplyPowers(&$0)
                for i in $0.indices {
                    exponent += try $0[i].extractPrefix(units.prefixes, isMassInKilograms: options.extractsMassInKilograms)
                }
            }
            for i in numbers.indices { try numbers[i].addExponent(exponent) }
            try process(&numbers)
            return latex
        }
    }

    /// Writes a number with its unit. The unit belongs to the number and to the uncertainty.
    func atoms(of number: MTSiunitxNumber, unit: MTSiunitxUnitLatex) throws -> [MTMathAtom] {
        var parts = try self.parts(of: number)
        if parts.tolerance.isEmpty { return try self.joined(parts.atoms.inLineGroup(), unit) }
        switch options.separateUncertaintyUnits {
        case .single: break
        case .bracket: parts.addBrackets()
        case .repeat:
            let tolerance = parts.tolerance + parts.exponent.map { $0.copy() }
            parts.tolerance = []
            let quantity = try self.joined(parts.atoms.inLineGroup(), unit)
            tolerance.setLineGroup(quantity.last?.lineGroup)
            return try quantity + self.joined(tolerance, unit)
        }
        return try self.joined(parts.atoms.inLineGroup(), unit)
    }

    /// Puts a unit after a number, which has its line groups already. The unit belongs to the last of them, unless a line
    /// can break in front of it.
    func joined(_ number: [MTMathAtom], _ unit: MTSiunitxUnitLatex) throws -> [MTMathAtom] {
        let numberGroup = number.last?.lineGroup ?? MTLineGroup()
        let unitGroup = options.allowsQuantityBreaks ? MTLineGroup() : numberGroup
        func atoms(_ unit: String) throws -> [MTMathAtom] {
            var product = [MTMathAtom](), atoms: [MTMathAtom], group = unitGroup
            if number.isEmpty || unit.isEmpty {
                atoms = try self.latex(unit)
            } else if unit.hasPrefix("1") {
                // The number takes the place of the 1 in 1/s
                atoms = try self.latex(String(unit.dropFirst()))
                group = numberGroup
            } else {
                product = try self.latex(options.quantityProduct)
                atoms = try self.latex(unit)
            }
            product.setLineGroup(numberGroup)
            atoms.setLineGroup(group)
            return product + atoms
        }
        let display = try atoms(unit.display)
        if unit.inline == unit.display { return number + display }
        builder.styleChoices.exist = true
        return try number + [MTStyleChoice(display: display, inline: atoms(unit.inline))]
    }
}

extension MTSiunitxNumber {

    mutating func removeExponent() {
        exponent = ""
        exponentSign = ""
    }

    fileprivate mutating func addExponent(_ change: Decimal) throws {
        if change == 0 { return }
        let sum = Decimal(try self.exponentValue()) + change
        guard let value = Int(sum.description) else { throw MTSiunitxError("The exponent \(sum) of siunitx is not an integer") }
        self.setExponent(value)
    }

    /// The value of a number without an uncertainty, for converting angles.
    fileprivate var decimalValue: Decimal? {
        guard comparator.isEmpty, uncertainties.isEmpty, sign.isEmpty || sign == "-" || sign == "+",
              let exponent = try? self.exponentValue(), abs(exponent) < 30 else { return nil }
        let digits = (integer.isEmpty ? "1" : integer) + "." + (decimals.isEmpty ? "0" : decimals)
        return Decimal(string: (sign == "-" ? "-" : "") + digits + "e\(exponent)", locale: Locale(identifier: "en_US_POSIX"))
    }
}

extension MTSiunitxUnit {

    /// Changes the prefix so that it includes a power of ten.
    fileprivate mutating func combine(withExponent exponent: Int, prefixes: [Int: String]) throws {
        if exponent == 0 { return }
        guard prefix.isEmpty || prefixPower != nil else {
            throw MTSiunitxError("The prefix \(prefix) of siunitx cannot be combined with a power of ten")
        }
        let power = try self.powerValue()
        guard power != 0 else { throw MTSiunitxError("A unit of siunitx with the power 0 cannot be combined with a power of ten") }
        let sum = Decimal(exponent) / power + Decimal(prefixPower ?? 0)
        if sum == 0 {
            prefix = ""
            prefixPower = nil
        } else if let power = prefixes.keys.first(where: { Decimal($0) == sum }) {
            prefix = prefixes[power]!
            prefixPower = power
        } else {
            throw MTSiunitxError("There is no prefix of siunitx for the power of ten \(sum)")
        }
    }

    /// Takes away the prefix and returns the power of ten that it stands for. Masses can keep their kilogram.
    fileprivate mutating func extractPrefix(_ prefixes: [Int: String], isMassInKilograms: Bool) throws -> Decimal {
        guard prefix.isEmpty || prefixPower != nil else { return 0 }
        var exponent = prefixPower ?? 0
        prefix = ""
        prefixPower = nil
        if isGram && isMassInKilograms {
            exponent -= 3
            prefix = prefixes[3]!
            prefixPower = 3
        }
        return exponent == 0 ? 0 : try Decimal(exponent) * self.powerValue()
    }
}

// MARK: - Angles and durations

extension MTSiunitxFormatter {

    /// Writes an angle or a duration, which is one number, or up to three numbers separated by semicolons.
    func sexagesimal(_ text: String, _ style: MTSiunitxOptions.Sexagesimal) throws -> [MTMathAtom] {
        let texts = MTSiunitxOptions.parts(of: text, separatedBy: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        guard texts.count <= 3 else { throw MTSiunitxError("'\(text)' has more than three parts") }
        guard options.parsesNumbers else { return try self.components(texts.map { try self.math($0) }, style) }

        var numbers = try self.sexagesimalNumbers(texts, in: text)
        if (texts.count == 1 && style.mode == .components) || (texts.count > 1 && style.mode == .decimal) {
            if numbers.allSatisfy({ $0 == nil }) { return [] }
            guard let value = Self.value(ofComponents: numbers) else { throw MTSiunitxError("Invalid number '\(text)'") }
            numbers = style.mode == .decimal ? [try self.number(value)] : try self.components(of: value)
        }
        if numbers.count > 1 { self.fillComponents(&numbers, style) }
        let atoms: [[MTMathAtom]] = try numbers.enumerated().map { index, number in
            guard var number = number else { return [] }
            if index == 2 || style.mode != .components { try number.process(options) }
            return try self.atoms(of: number)
        }
        return try self.components(atoms, style)
    }

    /// Reads the parts. Only the first one can have a sign, and only the last one an uncertainty or an exponent.
    private func sexagesimalNumbers(_ texts: [String], in text: String) throws -> [MTSiunitxNumber?] {
        if texts.count == 1 { return [try MTSiunitxNumber.read(text, options: options)] }
        var options = self.options
        options.retainsNegativeZero = true
        var numbers = [MTSiunitxNumber?]()
        for text in texts {
            let number = try MTSiunitxNumber.read(text, options: options)
            if let number = number {
                let isFirst = numbers.allSatisfy { $0 == nil }
                let isPlain = number.uncertainties.isEmpty && number.exponent.isEmpty
                guard isFirst || number.sign.isEmpty && number.comparator.isEmpty, numbers.count == 2 || isPlain else {
                    throw MTSiunitxError("Invalid number '\(text)'")
                }
            }
            numbers.append(number)
        }
        return numbers
    }

    /// Adds zeros for the parts that are missing, and puts the sign in front of the first part. The package leaves out
    /// the first part if it is the text `-0`.
    private func fillComponents(_ numbers: inout [MTSiunitxNumber?], _ style: MTSiunitxOptions.Sexagesimal) {
        let signed = numbers.compactMap { $0 }.first ?? MTSiunitxNumber()
        if signed.sign == "-" && signed.integer == "0" && signed.decimals.isEmpty { numbers[0] = nil }
        while numbers.count < 3 { numbers.append(nil) }
        for i in 0 ..< 3 where style.fills[i] && numbers[i] == nil { numbers[i] = MTSiunitxNumber(integer: "0") }
        for i in 0 ..< 3 where numbers[i] != nil {
            numbers[i]!.sign = ""
            numbers[i]!.comparator = ""
        }
        guard let first = numbers.firstIndex(where: { $0 != nil }) else { return }
        numbers[first]!.sign = signed.sign
        numbers[first]!.comparator = signed.comparator
    }

    private static func value(ofComponents numbers: [MTSiunitxNumber?]) -> Decimal? {
        var sum = Decimal(0), divisor = Decimal(1)
        for number in numbers {
            if let number = number {
                guard let value = number.decimalValue else { return nil }
                sum += abs(value) / divisor
            }
            divisor *= 60
        }
        return numbers.contains { $0?.sign == "-" } ? -sum : sum
    }

    /// The degrees or hours, the minutes and the seconds of a value. Each one is rounded before it is split, so that
    /// there are never 60 seconds.
    private func components(of value: Decimal) throws -> [MTSiunitxNumber?] {
        func split(_ value: Decimal) -> (integer: Decimal, rest: Decimal) {
            var value = value, integer = Decimal()
            NSDecimalRound(&integer, &value, 0, .down)
            return (integer, value - integer)
        }
        let major = split(Self.rounded(abs(value)))
        var numbers: [MTSiunitxNumber?] = [try self.number(major.integer), nil, nil]
        if major.rest != 0 {
            let minutes = split(Self.rounded(major.rest * 60))
            numbers[1] = try self.number(minutes.integer)
            numbers[2] = try self.number(minutes.rest * 60)
        }
        if value < 0 { numbers[0]!.sign = "-" }
        return numbers
    }

    /// The package calculates with 16 digits.
    private static func rounded(_ value: Decimal) -> Decimal {
        var value = value, rounded = Decimal()
        NSDecimalRound(&rounded, &value, 16 - value.significand.description.count - value.exponent, .bankers)
        return rounded
    }

    private func number(_ value: Decimal) throws -> MTSiunitxNumber {
        var options = self.options
        options.inputDecimalMarkers = "."
        options.inputIgnore = ""
        guard let number = try MTSiunitxNumber.read(Self.rounded(value).description, options: options) else { return MTSiunitxNumber(integer: "0") }
        return number
    }

    /// Writes the parts that are not empty with their units.
    private func components(_ parts: [[MTMathAtom]], _ style: MTSiunitxOptions.Sexagesimal) throws -> [MTMathAtom] {
        var atoms = [MTMathAtom]()
        for (part, unit) in zip(parts, style.units) where !part.isEmpty {
            let number = try (atoms.isEmpty ? [] : self.words(style.separator)) + part
            number.setLineGroup(atoms.last?.lineGroup ?? MTLineGroup())
            let formatter = try self.applyingOptions(of: unit)
            atoms += try formatter.joined(number, formatter.unitLatex(unit))
        }
        return atoms
    }
}
