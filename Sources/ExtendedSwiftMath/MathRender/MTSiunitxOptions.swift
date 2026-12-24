//
//  MTSiunitxOptions.swift
//  ExtendedSwiftMath
//
//  The options of the LaTeX `siunitx` package.
//

import Foundation

/// What is wrong with a number, a unit or an option.
struct MTSiunitxError: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

/// The options that `\sisetup` and the optional arguments of the commands set, with the defaults of the package.
///
/// Options whose value is LaTeX, such as the decimal marker, keep its text. It is parsed when it is used.
struct MTSiunitxOptions {

    // MARK: Values of the options that accept only some

    enum RoundMode: String { case none, figures, places, uncertainty }
    enum RoundDirection: String { case nearest, up, down }
    enum RoundHalf: String { case up, even }
    enum ExponentMode: String { case input, fixed, scientific, engineering, threshold }
    enum DigitGroups: String { case all, integer, decimal, none }
    enum UncertaintyMode: String { case compact, compactMarker = "compact-marker", full, separate }
    enum PerMode: String {
        case power, powerPositiveFirst = "power-positive-first", fraction, symbol
        case repeatedSymbol = "repeated-symbol", singleSymbol = "single-symbol"
    }
    enum QualifierMode: String { case `subscript`, bracket, combine, phrase }
    enum PrefixMode: String { case input, combineExponent = "combine-exponent", extractExponent = "extract-exponent" }
    enum UncertaintyUnits: String { case bracket, `repeat`, single }
    enum CompoundUnits: String { case `repeat`, single, bracket, power, bracketPower = "bracket-power" }
    enum CompoundExponents: String { case individual, combine, combineBracket = "combine-bracket" }
    enum ProductMode: String { case symbol, phrase }
    enum SexagesimalMode: String { case input, components, decimal }
    enum AngleUnit: String { case degrees, radians }
    enum RootPosition: String { case afterNumber = "after-number", beforeNumber = "before-number" }
    private enum Switch: String { case `true`, `false` }

    /// How several numbers or quantities are written together.
    struct Compound {
        var openBracket = "("
        var closeBracket = ")"
        var units = CompoundUnits.repeat
        var exponents = CompoundExponents.individual
        var hasIndependentPrefix = false
    }

    /// How an angle or a duration is written.
    struct Sexagesimal {
        var mode = SexagesimalMode.input
        var separator = ""
        /// The units of the three parts, from the largest one to the smallest.
        var units: [String]
        /// Whether each part is added if it is missing.
        var fills = [false, false, false]
    }

    // MARK: Numbers

    // Reading
    var parsesNumbers = true
    var inputDecimalMarkers = ".,"
    var inputExponentMarkers = "dDeE"
    var inputIgnore = "\\,"
    var retainsExplicitDecimalMarker = false
    var retainsExplicitPlus = false
    var retainsNegativeZero = false
    var retainsZeroUncertainty = false

    // Processing
    var roundMode = RoundMode.none
    var roundPrecision = 2
    var roundHalf = RoundHalf.up
    var roundDirection = RoundDirection.nearest
    var uncertaintyRoundDirection = RoundDirection.nearest
    var roundPads = true
    var roundMinimum = "0"
    var roundZeroPositive = true
    var exponentMode = ExponentMode.input
    var fixedExponent = 0
    /// Exponents between these two are not written in the mode `threshold`.
    var exponentThresholds = -3 ... 3
    var dropsExponent = false
    var dropsUncertainty = false
    var dropsZeroDecimal = false
    var minimumIntegerDigits = 0
    var minimumDecimalDigits = 0

    // Writing
    var groupedDigits = DigitGroups.all
    var groupSeparator = "\\,"
    var groupMinimumDigits = 5
    var firstGroupSize = 3
    var otherGroupSize = 3
    var finalGroupMinimumSize = 1
    var decimalMarker = "."
    var exponentBase = "10"
    var exponentProduct = "\\times"
    var exponentMarker = ""
    var uncertaintyMode = UncertaintyMode.compact
    var uncertaintySeparator = ""
    var openUncertainty = "("
    var closeUncertainty = ")"
    var simplifiesUncertainty = false
    var bracketsAmbiguousNumbers = true
    var bracketsNegativeNumbers = false
    var hasTightSpacing = false
    var printsMantissaPlus = false
    var printsExponentPlus = false
    var printsUnityMantissa = true
    var printsZeroExponent = false
    var printsZeroInteger = true

    // MARK: Units and quantities

    var parsesUnits = true
    var forbidsLiteralUnits = false
    var unitProduct = "\\,"
    var displayPerMode = PerMode.power
    var inlinePerMode = PerMode.power
    var perSymbol = "/"
    var perSymbolScriptCorrection = "\\!"
    var bracketsUnitDenominator = true
    var hasStickyPer = false
    var qualifierMode = QualifierMode.subscript
    var qualifierPhrase = ""
    var writesHalfPowerAsRoot = false
    var quantityProduct = "\\,"
    var prefixMode = PrefixMode.input
    var extractsMassInKilograms = true
    var separateUncertaintyUnits = UncertaintyUnits.bracket
    /// Whether a line can break between a number and its unit.
    var allowsQuantityBreaks = false

    // MARK: Several numbers

    var list = Compound()
    var listSeparator = ", "
    var listFinalSeparator = " and "
    var listPairSeparator = " and "
    var product = Compound()
    var productMode = ProductMode.symbol
    var productSymbol = "\\times"
    var productPhrase = " by "
    var range = Compound()
    var rangePhrase = " to "
    var rangeOpenPhrase = ""
    var complexAngleUnit = AngleUnit.degrees
    var complexRoot = "\\mathrm{i}"
    var complexRootPosition = RootPosition.afterNumber
    var complexDegreeSymbol = "\\degree"
    var printsComplexUnity = false

    // MARK: Angles and durations

    var angle = Sexagesimal(units: ["\\degree", "\\arcminute", "\\arcsecond"])
    var duration = Sexagesimal(separator: "\\ ", units: ["\\hour", "\\minute", "\\second"])
}

// MARK: - The names of the options

extension MTSiunitxOptions {

    private static let switches: [String: WritableKeyPath<MTSiunitxOptions, Bool>] = [
        "parse-numbers": \.parsesNumbers,
        "retain-explicit-decimal-marker": \.retainsExplicitDecimalMarker,
        "retain-explicit-plus": \.retainsExplicitPlus,
        "retain-negative-zero": \.retainsNegativeZero,
        "retain-zero-uncertainty": \.retainsZeroUncertainty,
        "round-pad": \.roundPads,
        "round-zero-positive": \.roundZeroPositive,
        "drop-exponent": \.dropsExponent,
        "drop-uncertainty": \.dropsUncertainty,
        "drop-zero-decimal": \.dropsZeroDecimal,
        "simplify-uncertainty": \.simplifiesUncertainty,
        "bracket-ambiguous-numbers": \.bracketsAmbiguousNumbers,
        "bracket-negative-numbers": \.bracketsNegativeNumbers,
        "tight-spacing": \.hasTightSpacing,
        "print-mantissa-implicit-plus": \.printsMantissaPlus,
        "print-exponent-implicit-plus": \.printsExponentPlus,
        "print-unity-mantissa": \.printsUnityMantissa,
        "print-zero-exponent": \.printsZeroExponent,
        "print-zero-integer": \.printsZeroInteger,
        "parse-units": \.parsesUnits,
        "forbid-literal-units": \.forbidsLiteralUnits,
        "bracket-unit-denominator": \.bracketsUnitDenominator,
        "sticky-per": \.hasStickyPer,
        "power-half-as-sqrt": \.writesHalfPowerAsRoot,
        "extract-mass-in-kilograms": \.extractsMassInKilograms,
        "allow-quantity-breaks": \.allowsQuantityBreaks,
        "list-independent-prefix": \.list.hasIndependentPrefix,
        "product-independent-prefix": \.product.hasIndependentPrefix,
        "range-independent-prefix": \.range.hasIndependentPrefix,
        "print-complex-unity": \.printsComplexUnity,
        "fill-angle-degrees": \.angle.fills[0],
        "fill-angle-minutes": \.angle.fills[1],
        "fill-angle-seconds": \.angle.fills[2],
        "fill-duration-hours": \.duration.fills[0],
        "fill-duration-minutes": \.duration.fills[1],
        "fill-duration-seconds": \.duration.fills[2],
    ]

    private static let integers: [String: WritableKeyPath<MTSiunitxOptions, Int>] = [
        "round-precision": \.roundPrecision,
        "fixed-exponent": \.fixedExponent,
        "minimum-integer-digits": \.minimumIntegerDigits,
        "minimum-decimal-digits": \.minimumDecimalDigits,
        "group-minimum-digits": \.groupMinimumDigits,
        "digit-group-first-size": \.firstGroupSize,
        "digit-group-other-size": \.otherGroupSize,
        "final-digit-group-min-size": \.finalGroupMinimumSize,
    ]

    private static let texts: [String: WritableKeyPath<MTSiunitxOptions, String>] = [
        "input-decimal-markers": \.inputDecimalMarkers,
        "input-exponent-markers": \.inputExponentMarkers,
        "input-ignore": \.inputIgnore,
        "round-minimum": \.roundMinimum,
        "group-separator": \.groupSeparator,
        "output-decimal-marker": \.decimalMarker,
        "exponent-base": \.exponentBase,
        "exponent-product": \.exponentProduct,
        "output-exponent-marker": \.exponentMarker,
        "uncertainty-separator": \.uncertaintySeparator,
        "output-open-uncertainty": \.openUncertainty,
        "output-close-uncertainty": \.closeUncertainty,
        "inter-unit-product": \.unitProduct,
        "per-symbol": \.perSymbol,
        "per-symbol-script-correction": \.perSymbolScriptCorrection,
        "qualifier-phrase": \.qualifierPhrase,
        "quantity-product": \.quantityProduct,
        "list-separator": \.listSeparator,
        "list-final-separator": \.listFinalSeparator,
        "list-pair-separator": \.listPairSeparator,
        "list-open-bracket": \.list.openBracket,
        "list-close-bracket": \.list.closeBracket,
        "product-symbol": \.productSymbol,
        "product-phrase": \.productPhrase,
        "product-open-bracket": \.product.openBracket,
        "product-close-bracket": \.product.closeBracket,
        "range-phrase": \.rangePhrase,
        "range-open-phrase": \.rangeOpenPhrase,
        "range-open-bracket": \.range.openBracket,
        "range-close-bracket": \.range.closeBracket,
        "output-complex-root": \.complexRoot,
        "complex-symbol-degree": \.complexDegreeSymbol,
        "angle-separator": \.angle.separator,
        "angle-symbol-degree": \.angle.units[0],
        "angle-symbol-minute": \.angle.units[1],
        "angle-symbol-second": \.angle.units[2],
        "duration-separator": \.duration.separator,
        "duration-unit-hour": \.duration.units[0],
        "duration-unit-minute": \.duration.units[1],
        "duration-unit-second": \.duration.units[2],
    ]

    /// Options that set others to the same value, among them the names of older versions of the package.
    private static let otherNames: [String: [String]] = [
        "digit-group-size": ["digit-group-first-size", "digit-group-other-size"],
        "print-implicit-plus": ["print-mantissa-implicit-plus", "print-exponent-implicit-plus"],
        "per-mode": ["display-per-mode", "inline-per-mode"],
        "add-arc-degree-zero": ["fill-angle-degrees"],
        "add-arc-minute-zero": ["fill-angle-minutes"],
        "add-arc-second-zero": ["fill-angle-seconds"],
        "allow-number-unit-breaks": ["allow-quantity-breaks"],
        "arc-separator": ["angle-separator"],
        "bracket-numbers": ["bracket-ambiguous-numbers"],
        "number-unit-product": ["quantity-product"],
        "number-unit-separator": ["quantity-product"],
        "omit-uncertainty": ["drop-uncertainty"],
        "retain-unity-mantissa": ["print-unity-mantissa"],
        "retain-zero-exponent": ["print-zero-exponent"],
        "zero-decimal-to-integer": ["drop-zero-decimal"],
        "fraction-function": ["fraction-command"],
        "complex-symbol-angle": ["complex-phase-command"],
    ]

    /// Older options, or older values of an option, with the settings that replace them.
    private static let replacements: [String: [String: String]] = [
        "add-decimal-zero": ["true": "minimum-decimal-digits=1", "false": "minimum-decimal-digits=0"],
        // The package does not look at the value either
        "add-integer-zero": ["true": "print-zero-integer", "false": "print-zero-integer"],
        "display-per-mode": ["reciprocal": "display-per-mode=power", "symbol-or-fraction": "display-per-mode=fraction",
                             "reciprocal-positive-first": "display-per-mode=power-positive-first"],
        "inline-per-mode": ["reciprocal": "inline-per-mode=power", "symbol-or-fraction": "inline-per-mode=symbol",
                            "reciprocal-positive-first": "inline-per-mode=power-positive-first"],
        "explicit-sign": ["+": "print-implicit-plus"],
        "exponent-to-prefix": ["true": "prefix-mode=combine-exponent", "false": "prefix-mode=input"],
        "group-digits": ["true": "group-digits=all", "false": "group-digits=none"],
        "group-four-digits": ["true": "group-minimum-digits=4", "false": "group-minimum-digits=5"],
        "list-units": ["brackets": "list-units=bracket"],
        "product-units": ["brackets": "product-units=bracket"],
        "range-units": ["brackets": "range-units=bracket"],
        "multi-part-units": ["brackets": "separate-uncertainty-units=bracket", "repeat": "separate-uncertainty-units=repeat",
                             "single": "separate-uncertainty-units=single"],
        "prefixes-as-symbols": ["true": "prefix-mode=input", "false": "prefix-mode=extract-exponent"],
        "qualifier-mode": ["brackets": "qualifier-mode=bracket", "text": "qualifier-mode=combine",
                           "space": "qualifier-mode=phrase,qualifier-phrase=\\ "],
        "scientific-notation": ["true": "exponent-mode=scientific", "false": "exponent-mode=input",
                                "fixed": "exponent-mode=fixed", "engineering": "exponent-mode=engineering"],
        "separate-uncertainty": ["true": "uncertainty-mode=separate", "false": "uncertainty-mode=compact"],
        "table-omit-exponent": ["true": "drop-exponent,exponent-mode=fixed", "false": "drop-exponent=false"],
        "locale": ["BR": locale("\\times", "\\,", "{,}"), "DE": locale("\\cdot", "\\,", "{,}"),
                   "FR": locale("\\times", "\\,", "{,}"), "IT": locale("\\times", "\\,", "{,}"),
                   "PL": locale("\\cdot", "\\cdot", "{,}"), "SI": locale("\\times", "\\,", "{,}"),
                   "UK": locale("\\times", "\\,", "."), "US": locale("\\times", "\\,", "."),
                   "ZA": locale("\\times", "\\cdot", "{,}")],
    ]

    private static func locale(_ exponentProduct: String, _ unitProduct: String, _ decimalMarker: String) -> String {
        "exponent-product=\(exponentProduct),inter-unit-product=\(unitProduct),output-decimal-marker=\(decimalMarker)"
    }

    /// Options that are accepted without an effect, because they are about text mode, fonts, colors, tables or commands
    /// outside formulas, or because the package has removed them.
    private static let ignored: Set<String> = [
        // Fonts, text mode and colors
        "color", "number-color", "unit-color", "negative-color", "mode", "number-mode", "unit-mode", "propagate-math-font",
        "reset-math-version", "reset-text-family", "reset-text-series", "reset-text-shape", "text-family-to-math",
        "text-series-to-math", "text-font-command", "text-subscript-command", "text-superscript-command",
        "unit-font-command", "detect-all", "detect-family", "detect-mode", "detect-none", "detect-shape", "detect-weight",
        "reset-font-series",
        // A line never breaks inside a number
        "allow-uncertainty-breaks",
        // Commands outside formulas
        "free-standing-units", "overwrite-commands", "overwrite-functions", "space-before-unit", "unit-optional-argument",
        "use-xspace", "disable-deprecated-commands", "disable-deprecated-options",
        // Without an effect as long as the option that needs them is not supported
        "uncertainty-descriptor-mode", "uncertainty-descriptor-separator", "zero-symbol",
        // Tables
        "table-align-comparator", "table-align-exponent", "table-align-text-after", "table-align-text-before",
        "table-align-text-post", "table-align-text-pre", "table-align-uncertainty", "table-alignment", "table-alignment-mode",
        "table-auto-round", "table-column-type", "table-column-width", "table-comparator", "table-figures-decimal",
        "table-figures-exponent", "table-figures-integer", "table-figures-uncertainty", "table-fixed-width", "table-format",
        "table-model-setup", "table-number-alignment", "table-parse-only", "table-sign-exponent", "table-sign-mantissa",
        "table-space-text-post", "table-space-text-pre", "table-text-alignment",
        // Removed from the package
        "abbreviations", "binary-units", "load-configurations", "version-1-compatibility", "detect-display-math",
        "detect-inline-family", "detect-inline-weight", "math-rm", "math-sf", "math-tt", "number-math-rm", "number-math-sf",
        "number-math-tt", "number-text-rm", "number-text-sf", "number-text-tt", "text-rm", "text-sf", "text-tt",
        "unit-math-rm", "unit-math-sf", "unit-math-tt", "unit-text-rm", "unit-text-sf", "unit-text-tt", "math-angstrom",
        "math-arcminute", "math-arcsecond", "math-celsius", "math-degree", "math-micro", "math-ohm", "text-angstrom",
        "text-arcminute", "text-arcsecond", "text-celsius", "text-degree", "text-micro", "text-ohm", "input-protect-tokens",
        "input-quotient", "output-product", "quotient-mode", "close-bracket", "open-bracket", "explicit-sign", "round-integer-to-decimal",
        "literal-superscript-as-power", "power-font",
    ]

    /// Options that are not supported and would change the content, with the only value that is accepted: the default.
    private static let unsupported: [String: String] = [
        "angle-symbol-over-decimal": "false",
        "complex-phase-command": "\\angle",
        "evaluate-expression": "false",
        "expression": "#1",
        "fraction-command": "\\frac",
        "input-close-uncertainty": ")",
        "input-comparators": "<=>\\approx\\ge\\geq\\gg\\le\\leq\\ll\\sim",
        "input-complex-root": "ij",
        "input-digits": "0123456789",
        "input-open-uncertainty": "(",
        "input-signs": "+-\\mp\\pm",
        "input-symbols": "",
        "input-uncertainty-divider": ":",
        "input-uncertainty-signs": "\\pm",
        "list-input-separator": ";",
        "number-angle-product": "",
        "product-input-separator": "x",
        "uncertainty-descriptors": "",
        "zero-decimal-as-symbol": "false",
        // Only for the authors of other packages
        "compound-boundary-mode": "text", "compound-close-boundary": "", "compound-close-bracket": ")",
        "compound-exponents": "individual", "compound-final-separator": "", "compound-independent-prefix": "false",
        "compound-open-boundary": "", "compound-open-bracket": "(", "compound-pair-separator": "", "compound-separator": "",
        "compound-separator-mode": "text", "compound-units": "repeat",
        "fill-sexagesimal-intermediate": "false", "fill-sexagesimal-major": "false", "fill-sexagesimal-minor": "false",
        "sexagesimal-mode": "input", "sexagesimal-separator": "", "sexagesimal-unit-intermediate": "",
        "sexagesimal-unit-major": "", "sexagesimal-unit-minor": "", "sexagesimal-unit-over-decimal": "false",
    ]

    // MARK: Setting options

    /// Sets the options in a text such as `round-mode = places, round-precision = 3`.
    mutating func set(_ text: String) throws {
        for (name, value) in Self.settings(in: text) { try self.set(name, to: value) }
    }

    /// A value of nil means that the option was given without one.
    private mutating func set(_ name: String, to value: String?) throws {
        if let replacement = Self.replacements[name]?[value ?? "true"] {
            try self.set(replacement)
        } else if let names = Self.otherNames[name] {
            for name in names { try self.set(name, to: value) }
        } else if let option = Self.switches[name] {
            self[keyPath: option] = try Self.choice(name, value ?? "true", as: Switch.self) == .true
        } else if let option = Self.integers[name] {
            self[keyPath: option] = try Self.integer(name, value)
        } else if let option = Self.texts[name] {
            self[keyPath: option] = value ?? ""
        } else if let allowed = Self.unsupported[name] {
            guard value?.filter({ $0 != " " }) == allowed else {
                throw MTSiunitxError("The option \(name) of siunitx is not supported")
            }
        } else if !Self.ignored.contains(name) {
            try self.setChoice(name, to: value ?? "")
        }
    }

    private mutating func setChoice(_ name: String, to value: String) throws {
        switch name {
        case "round-mode": roundMode = try Self.choice(name, value)
        case "round-direction": roundDirection = try Self.choice(name, value)
        case "round-half": roundHalf = try Self.choice(name, value)
        case "uncertainty-round-direction": uncertaintyRoundDirection = try Self.choice(name, value)
        case "exponent-mode": exponentMode = try Self.choice(name, value)
        case "exponent-thresholds": exponentThresholds = try Self.thresholds(name, value)
        case "group-digits": groupedDigits = value.isEmpty ? .all : try Self.choice(name, value)
        case "uncertainty-mode": uncertaintyMode = try Self.choice(name, value)
        case "display-per-mode": displayPerMode = try Self.choice(name, value)
        case "inline-per-mode": inlinePerMode = try Self.choice(name, value)
        case "qualifier-mode": qualifierMode = try Self.choice(name, value)
        case "prefix-mode": prefixMode = try Self.choice(name, value)
        case "separate-uncertainty-units": separateUncertaintyUnits = try Self.choice(name, value)
        case "list-units": list.units = try Self.choice(name, value, except: [.power, .bracketPower])
        case "list-exponents": list.exponents = try Self.choice(name, value)
        case "product-units": product.units = try Self.choice(name, value)
        case "product-exponents": product.exponents = try Self.choice(name, value)
        case "product-mode": productMode = try Self.choice(name, value)
        case "range-units": range.units = try Self.choice(name, value, except: [.power, .bracketPower])
        case "range-exponents": range.exponents = try Self.choice(name, value)
        case "complex-mode":
            guard value == "input" else { throw MTSiunitxError("The option \(name) of siunitx is not supported") }
        case "complex-angle-unit": complexAngleUnit = try Self.choice(name, value)
        case "complex-root-position": complexRootPosition = try Self.choice(name, value)
        case "angle-mode": angle.mode = try Self.sexagesimalMode(name, value, components: "arc")
        case "duration-mode": duration.mode = try Self.sexagesimalMode(name, value, components: "component")
        default:
            if Self.replacements[name] != nil { throw Self.invalid(name, value) }
            throw MTSiunitxError("Unknown option \(name) of siunitx")
        }
    }

    // MARK: Reading values

    private static func invalid(_ name: String, _ value: String) -> MTSiunitxError {
        MTSiunitxError("Invalid value '\(value)' of the option \(name) of siunitx")
    }

    private static func choice<Choice: RawRepresentable & Equatable>(_ name: String, _ value: String, as type: Choice.Type = Choice.self,
                                                                     except excluded: [Choice] = []) throws -> Choice
    where Choice.RawValue == String {
        guard let choice = Choice(rawValue: value), !excluded.contains(choice) else { throw invalid(name, value) }
        return choice
    }

    private static func integer(_ name: String, _ value: String?) throws -> Int {
        let digits = (value ?? "").filter { $0 != " " }
        // The range of integers in TeX
        guard let number = Int32(digits) else { throw invalid(name, value ?? "") }
        return Int(number)
    }

    private static func thresholds(_ name: String, _ value: String) throws -> ClosedRange<Int> {
        let limits = value.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard limits.count == 2 else { throw invalid(name, value) }
        let (lower, upper) = (try integer(name, limits[0]), try integer(name, limits[1]))
        guard lower <= upper else { throw invalid(name, value) }
        return lower ... upper
    }

    /// The mode in which all parts are written has different names for angles and durations.
    private static func sexagesimalMode(_ name: String, _ value: String, components: String) throws -> SexagesimalMode {
        if value == components { return .components }
        return try choice(name, value, except: [.components])
    }

    // MARK: Splitting the text

    /// The names and values in a text such as `a = 1, b, c = {1,2}`. Braces around a whole value are left out.
    static func settings(in text: String) -> [(name: String, value: String?)] {
        self.parts(of: text, separatedBy: ",").compactMap { part in
            let sides = self.parts(of: part, separatedBy: "=", limit: 2)
            let name = self.trimmed(sides[0])
            guard !name.isEmpty || sides.count > 1 else { return nil }
            return (name, sides.count > 1 ? self.withoutBraces(self.trimmed(sides[1])) : nil)
        }
    }

    /// Splits a text at the separators that are not inside braces and do not belong to a command such as `\,`.
    static func parts(of text: String, separatedBy separator: Character, limit: Int = .max) -> [String] {
        var parts = [""]
        var depth = 0
        var isEscaped = false
        for character in text {
            if character == separator && depth == 0 && !isEscaped && parts.count < limit {
                parts.append("")
                continue
            }
            if !isEscaped && character == "{" { depth += 1 }
            if !isEscaped && character == "}" { depth -= 1 }
            isEscaped = character == "\\" && !isEscaped
            parts[parts.count - 1].append(character)
        }
        return parts
    }

    /// The text without the spaces around it. The space of the command `\ ` stays.
    static func trimmed(_ text: String) -> String {
        let start = text.drop { $0.isWhitespace }
        var end = start
        while let last = end.last, last.isWhitespace { end.removeLast() }
        let backslashes = end.reversed().prefix { $0 == "\\" }.count
        return String(end) + (backslashes % 2 == 1 && end.count < start.count ? " " : "")
    }

    /// The text without the braces around it, if one pair encloses all of it.
    static func withoutBraces(_ text: String) -> String {
        guard text.first == "{", text.last == "}" else { return text }
        let last = text.count - 1
        var depth = 0
        var isEscaped = false
        for (index, character) in text.enumerated() {
            if !isEscaped && character == "{" { depth += 1 }
            if !isEscaped && character == "}" { depth -= 1 }
            isEscaped = character == "\\" && !isEscaped
            if depth == 0 && index < last { return text }
        }
        return depth == 0 ? String(text.dropFirst().dropLast()) : text
    }
}
