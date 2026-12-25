//
//  Created by Mike Griebling on 2022-12-31.
//  Translated from an Objective-C implementation by Kostub Deshmukh.
//
//  This software may be modified and distributed under the terms of the
//  MIT license. See the THIRD-PARTY-NOTICES.md file for details.
//

import Foundation

/** `MTMathListBuilder` is a class for parsing LaTeX into an `MTMathList` that
 can be rendered and processed mathematically.
 */
struct MTEnvProperties {
    var envName: String?
    var ended: Bool
    var numRows: Int
    var alignment: MTColumnAlignment?  // Optional alignment for starred matrix environments
    /// What was open where the rows began. Rows without an environment end together with it.
    var container: MTOpenedPart
    /// The distances in brackets after `\\`, by the row in front of them.
    var rowGaps = [Int: MTLength]()

    init(name: String?, alignment: MTColumnAlignment? = nil, container: MTOpenedPart = .formula) {
        self.container = container
        self.envName = name
        self.numRows = 0
        self.ended = false
        self.alignment = alignment
    }
}

/// The parts of a formula that have an end of their own. Only the one opened last can end.
enum MTOpenedPart: Equatable {
    /// The formula itself.
    case formula
    /// `\left`, up to `\right`.
    case left
    /// `\begin`, up to `\end`.
    case environment
    /// Rows without an environment, up to the end of the part around them.
    case rows
    /// Braces or brackets, up to the character that closes them.
    case until(Character)
}

/**
 The error encountered when parsing a LaTeX string.
 
 The `code` in the `NSError` is one of the following indicating why the LaTeX string
 could not be parsed.
 */
enum MTParseErrors:Int {
    /// The braces { } do not match.
    case mismatchBraces = 1
    /// A command in the string is not recognized.
    case invalidCommand
    /// An expected character such as ] was not found.
    case characterNotFound
    /// The \left or \right command was not followed by a delimiter.
    case missingDelimiter
    /// The delimiter following \left or \right was not a valid delimiter.
    case invalidDelimiter
    /// There is no \right corresponding to the \left command.
    case missingRight
    /// There is no \left corresponding to the \right command.
    case missingLeft
    /// The environment given to the \begin command is not recognized
    case invalidEnv
    /// A command is used which is only valid inside a \begin,\end environment
    case missingEnv
    /// There is no \begin corresponding to the \end command.
    case missingBegin
    /// There is no \end corresponding to the \begin command.
    case missingEnd
    /// The number of columns do not match the environment
    case invalidNumColumns
    /// Internal error, due to a programming mistake.
    case internalError
    /// Limit control applied incorrectly
    case invalidLimits
}

let MTParseError = "ParseError"

/** `MTMathListBuilder` is a class for parsing LaTeX into an `MTMathList` that
 can be rendered and processed mathematically.
 */
public struct MTMathListBuilder {
    /// The math mode determines rendering style (inline vs display)
    enum MathMode {
        /// Display style - larger operators, limits above/below (e.g., $$...$$, \[...\])
        case display
        /// Inline/text style - compact operators, limits to the side (e.g., $...$, \(...\))
        case inline

        /// Convert MathMode to MTLineStyle for rendering
        func toLineStyle() -> MTLineStyle {
            switch self {
            case .display:
                return .display
            case .inline:
                return .text
            }
        }
    }

    var string: String
    var currentCharIndex: String.Index
    var currentInnerAtom: MTInner?
    var currentEnv: MTEnvProperties?
    /// The part that was opened last and has not ended.
    var opened = MTOpenedPart.formula
    /// Whether a denominator has ended because a row or cell ends there, which contains the whole fraction.
    private var isAtEndOfCell = false
    var currentFontStyle:MTFontStyle
    var spacesAllowed:Bool
    /// What a package keeps while a formula is parsed, by the name of the package.
    public var packageState = [String: Any]()
    var mathMode: MathMode = .display
    /// Whether there are atoms that `build()` has to replace when the styles are known.
    var styleChoices = MTStyleChoices()
    /// What each command means. It stays the same while a formula is parsed, also if packages are loaded meanwhile.
    let tables: MTCommandTables

    /** Contains any error that occurred during parsing. */
    var error:NSError?
    
    // MARK: - Character-handling routines
    
    var hasCharacters: Bool { currentCharIndex < string.endIndex }
    
    // gets the next character and increments the index
    mutating func getNextCharacter() -> Character {
        assert(self.hasCharacters, "Retrieving character at index \(self.currentCharIndex) beyond length \(self.string.count)")
        let ch = string[currentCharIndex]
        currentCharIndex = string.index(after: currentCharIndex)
        return ch
    }
    
    mutating func unlookCharacter() {
        assert(currentCharIndex > string.startIndex, "Unlooking when at the first character.")
        if currentCharIndex > string.startIndex {
            currentCharIndex = string.index(before: currentCharIndex)
        }
    }

    // Peek at next command without consuming it (for \not lookahead)
    mutating func peekNextCommand() -> String {
        let savedIndex = currentCharIndex
        skipSpaces()

        guard hasCharacters else {
            currentCharIndex = savedIndex
            return ""
        }

        let char = getNextCharacter()
        let command: String

        if char == "\\" {
            command = readCommand()
        } else {
            command = ""
        }

        // Restore position
        currentCharIndex = savedIndex
        return command
    }

    // Consume the next command (after peeking)
    mutating func consumeNextCommand() {
        skipSpaces()

        guard hasCharacters else { return }

        let char = getNextCharacter()
        if char == "\\" {
            _ = readCommand()
        }
    }


    
    mutating func expectCharacter(_ ch: Character) -> Bool {
        MTAssertNotSpace(ch)
        self.skipSpaces()
        
        if self.hasCharacters {
            let nextChar = self.getNextCharacter()
            MTAssertNotSpace(nextChar)
            if nextChar == ch {
                return true
            } else {
                self.unlookCharacter()
                return false
            }
        }
        return false
    }
    
    public static let spaceToCommands: [CGFloat: String] = [
        3 : ",",
        4 : ">",
        5 : ";",
        (-3) : "!",
        18 : "quad",
        36 : "qquad",
    ]
    
    public static let styleToCommands: [MTLineStyle: String] = [
        .display: "displaystyle",
        .text: "textstyle",
        .script: "scriptstyle",
        .scriptOfScript: "scriptscriptstyle"
    ]

    // Comprehensive mapping of \not command combinations to Unicode negated symbols
    public static let notCombinations: [String: String] = [
        // Primary targets (user requested)
        "equiv": "\u{2262}",    // ≢ Not equivalent
        "subset": "\u{2284}",   // ⊄ Not subset
        "in": "\u{2209}",       // ∉ Not element of

        // Additional standard negations
        "sim": "\u{2241}",      // ≁ Not similar
        "approx": "\u{2249}",   // ≉ Not approximately equal
        "cong": "\u{2247}",     // ≇ Not congruent
        "parallel": "\u{2226}", // ∦ Not parallel
        "subseteq": "\u{2288}", // ⊈ Not subset or equal
        "supset": "\u{2285}",   // ⊅ Not superset
        "supseteq": "\u{2289}", // ⊉ Not superset or equal
        "=": "\u{2260}",        // ≠ Not equal (alternative to \neq)
    ]

    /// Delimiter sizing commands with their size multipliers (relative to font size).
    /// Values based on standard TeX: at 10pt, \big=8.5pt, \Big=11.5pt, \bigg=14.5pt, \Bigg=17.5pt
    /// These translate to approximately 0.85x, 1.15x, 1.45x, 1.75x of font size.
    /// We use slightly larger values to ensure visible size differences.
    public static let delimiterSizeCommands: [String: CGFloat] = [
        // Basic sizing commands
        "big": 1.0,
        "Big": 1.4,
        "bigg": 1.8,
        "Bigg": 2.2,
        // Left variants (same sizes, just semantic distinction in LaTeX)
        "bigl": 1.0,
        "Bigl": 1.4,
        "biggl": 1.8,
        "Biggl": 2.2,
        // Right variants
        "bigr": 1.0,
        "Bigr": 1.4,
        "biggr": 1.8,
        "Biggr": 2.2,
        // Middle variants (used between delimiters)
        "bigm": 1.0,
        "Bigm": 1.4,
        "biggm": 1.8,
        "Biggm": 2.2,
    ]

    init(string: String, tables: MTCommandTables = MTPackageRegistry.tables) {
        self.error = nil
        self.tables = tables
        self.string = string
        self.currentCharIndex = string.startIndex
        self.currentFontStyle = .defaultStyle
        self.spacesAllowed = false
    }

    // MARK: - Delimiter Detection

    /// Detects and strips LaTeX math delimiters from the input string.
    /// Returns the cleaned content and the detected math mode.
    /// Supports: $...$ \(...\) $$...$$ \[...\] and environments
    func detectAndStripDelimiters(from str: String) -> (String, MathMode) {
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)

        // Check display delimiters first (more specific patterns)

        // \[...\] - LaTeX display math
        if trimmed.hasPrefix("\\[") && trimmed.hasSuffix("\\]") && trimmed.count > 4 {
            let content = String(trimmed.dropFirst(2).dropLast(2))
            return (content, .display)
        }

        // $$...$$ - TeX display math (check before single $)
        if trimmed.hasPrefix("$$") && trimmed.hasSuffix("$$") && trimmed.count > 4 {
            let content = String(trimmed.dropFirst(2).dropLast(2))
            return (content, .display)
        }

        // Check inline delimiters

        // \(...\) - LaTeX inline math
        if trimmed.hasPrefix("\\(") && trimmed.hasSuffix("\\)") && trimmed.count > 4 {
            let content = String(trimmed.dropFirst(2).dropLast(2))
            return (content, .inline)
        }

        // $...$ - TeX inline math (must check after $$)
        if trimmed.hasPrefix("$") && trimmed.hasSuffix("$") && trimmed.count > 2 && !trimmed.hasPrefix("$$") {
            let content = String(trimmed.dropFirst(1).dropLast(1))
            return (content, .inline)
        }

        // Check if it's an environment (\begin{...}\end{...})
        // These are handled by existing logic and are display mode by default
        if trimmed.hasPrefix("\\begin{") {
            return (str, .display)
        }

        // No delimiters found - default to display mode (current behavior for backward compatibility)
        return (str, .display)
    }

    // MARK: - MTMathList builder functions

    /// Builds a mathlist from the internal `string`. Returns nil if there is an error.
    public mutating func build() -> MTMathList? {
        // Detect and strip delimiters, updating the string and mode
        let (cleanedString, mode) = detectAndStripDelimiters(from: self.string)
        self.string = cleanedString
        self.currentCharIndex = cleanedString.startIndex
        self.mathMode = mode

        // If inline mode, we could optionally prepend a \textstyle command
        // to force inline rendering of operators. For now, just track the mode.

        let list = self.buildInternal(false)
        if self.hasCharacters && error == nil {
            self.setError(.mismatchBraces, message: "Mismatched braces: \(self.string)")
            return nil
        }
        if error != nil {
            return nil
        }

        if styleChoices.exist { list?.resolveChoices(isDisplay: mode == .display) }

        // Note: For inline mode, we insert \textstyle to match LaTeX behavior.
        // However, fractionStyle() has been modified to keep fractions at the
        // same font size in both display and text modes (not one level smaller).
        // Large operators show limits above/below in text style due to the updated
        // condition in makeLargeOp() that checks both .display and .text styles.
        if mode == .inline && list != nil && !list!.atoms.isEmpty {
            // Prepend \textstyle to force inline rendering
            let styleAtom = MTMathStyle(style: .text)
            list!.atoms.insert(styleAtom, at: 0)
        }

        return list
    }
    
    /** Construct a math list from a given string. If there is parse error, returns
     nil. To retrieve the error use the function `MTMathListBuilder.build(fromString:error:)`.
     */
    public static func build(fromString string: String) -> MTMathList? {
        var builder = MTMathListBuilder(string: string)
        return builder.build()
    }
    
    /** Construct a math list from a given string. If there is an error while
     constructing the string, this returns nil. The error is returned in the
     `error` parameter.
     */
    public static func build(fromString string: String, error:inout NSError?) -> MTMathList? {
        var builder = MTMathListBuilder(string: string)
        let output = builder.build()
        if builder.error != nil {
            error = builder.error
            return nil
        }
        return output
    }

    /** Construct a math list from a given string and return the detected style.
     This method detects LaTeX delimiters like \[...\], $$...$$, $...$, \(...\)
     and returns the appropriate rendering style (.display or .text).

     If there is a parse error, returns nil for the MathList.

     - Parameter string: The LaTeX string to parse
     - Returns: A tuple containing the parsed MathList and the detected MTLineStyle
     */
    public static func buildWithStyle(fromString string: String) -> (mathList: MTMathList?, style: MTLineStyle) {
        var builder = MTMathListBuilder(string: string)
        let mathList = builder.build()
        let style = builder.mathMode.toLineStyle()
        return (mathList, style)
    }

    /** Construct a math list from a given string and return the detected style.
     This method detects LaTeX delimiters like \[...\], $$...$$, $...$, \(...\)
     and returns the appropriate rendering style (.display or .text).

     If there is an error while constructing the string, this returns nil for the MathList.
     The error is returned in the `error` parameter.

     - Parameters:
        - string: The LaTeX string to parse
        - error: An inout parameter that will contain any parse error
     - Returns: A tuple containing the parsed MathList and the detected MTLineStyle
     */
    public static func buildWithStyle(fromString string: String, error: inout NSError?) -> (mathList: MTMathList?, style: MTLineStyle) {
        var builder = MTMathListBuilder(string: string)
        let output = builder.build()
        let style = builder.mathMode.toLineStyle()
        if builder.error != nil {
            error = builder.error
            return (nil, style)
        }
        return (output, style)
    }
    
    public mutating func buildInternal(_ oneCharOnly: Bool) -> MTMathList? {
        self.buildInternal(oneCharOnly, stopChar: nil)
    }
    
    public mutating func buildInternal(_ oneCharOnly: Bool, stopChar stop: Character?) -> MTMathList? {
        guard let stop = stop else { return MTStackGuard.run { self.parseList(oneCharOnly, stopChar: nil) } }
        let oldOpened = opened, oldEnv = currentEnv
        opened = .until(stop)
        // Rows inside braces are not rows of the environment around the braces.
        if stop == "}" { currentEnv = nil }
        let list = MTStackGuard.run { self.parseList(oneCharOnly, stopChar: stop) }
        opened = oldOpened
        currentEnv = oldEnv
        return list
    }

    private mutating func parseList(_ oneCharOnly: Bool, stopChar stop: Character?, isDenominator: Bool = false) -> MTMathList? {
        let list = MTMathList()
        assert(!(oneCharOnly && stop != nil), "Cannot set both oneCharOnly and stopChar.")
        var prevAtom: MTMathAtom? = nil
        while self.hasCharacters {
            if error != nil { return nil } // If there is an error thus far then bail out.
            
            var atom: MTMathAtom? = nil
            let char = self.getNextCharacter()
            
            if oneCharOnly {
                if char == "^" || char == "}" || char == "_" || char == "&" {
                    // this is not the character we are looking for.
                    // They are meant for the caller to look at.
                    self.unlookCharacter()
                    return list
                }
            }
            // If there is a stop character, keep scanning 'til we find it
            if stop != nil && char == stop! {
                return list
            }
            
            if char == "^" {
                assert(!oneCharOnly, "This should have been handled before")
                if (prevAtom == nil || prevAtom!.superScript != nil || !prevAtom!.isScriptAllowed()) {
                    // If there is no previous atom, or if it already has a superscript
                    // or if scripts are not allowed for it, then add an empty node.
                    let base = MTMathAtom(type: .ordinary, value: "")
                    base.lineGroup = prevAtom?.lineGroup // a line cannot break in front of a script
                    prevAtom = base
                    list.add(base)
                }
                // this is a superscript for the previous atom
                // note: if the next char is the stopChar it will be consumed by the ^ and so it doesn't count as stop
                prevAtom!.superScript = self.buildInternal(true)
                continue
            } else if char == "_" {
                assert(!oneCharOnly, "This should have been handled before")
                if (prevAtom == nil || prevAtom!.subScript != nil || !prevAtom!.isScriptAllowed()) {
                    // If there is no previous atom, or if it already has a subcript
                    // or if scripts are not allowed for it, then add an empty node.
                    let base = MTMathAtom(type: .ordinary, value: "")
                    base.lineGroup = prevAtom?.lineGroup // a line cannot break in front of a script
                    prevAtom = base
                    list.add(base)
                }
                // this is a subscript for the previous atom
                // note: if the next char is the stopChar it will be consumed by the _ and so it doesn't count as stop
                prevAtom!.subScript = self.buildInternal(true)
                continue
            } else if char == "{" {
                // this puts us in a recursive routine, and sets oneCharOnly to false and no stop character
                if let subList = self.buildInternal(false, stopChar: "}") {
                    subList.endStyles(resolvingChoices: styleChoices.exist)
                    if !oneCharOnly { Self.makeGroupOrdinary(subList) }
                    prevAtom = subList.atoms.last
                    list.append(subList)
                    if oneCharOnly {
                        return list
                    }
                }
                continue
            } else if char == "}" {
                // \ means a command
                assert(!oneCharOnly, "This should have been handled before")
                // Special case: } terminates implicit table (envName == nil) created by \\
                // This happens when \\ is used inside braces: \substack{a \\ b}
                // If something else inside the braces is still open, the } is an error.
                if stop == nil && opened == .rows && openedExceptRows == .until("}") {
                    // Mark environment as ended, don't consume the }
                    self.currentEnv!.ended = true
                    return list
                }
                // We encountered a closing brace when there is no stop set, that means there was no
                // corresponding opening brace. Or something opened after it has not been closed.
                self.setError(.mismatchBraces, message:"Mismatched braces.")
                return nil
            } else if char == "\\" {
                let start = string.index(before: currentCharIndex)
                var command = readCommand()
                if oneCharOnly && Self.endsList(command) {
                    // The argument is missing. As with &, the caller looks at the command.
                    currentCharIndex = start
                    return list
                }
                if isDenominator && currentEnv == nil && stop != "]" && (command == "\\" || command == "cr") {
                    currentCharIndex = start
                    isAtEndOfCell = true
                    return list
                }
                if command == "middle" {
                    // \middle places a delimiter, stretched to the height of the enclosing
                    // \left...\right pair, in the middle of the expression.
                    guard currentInnerAtom != nil else {
                        self.setError(.missingLeft, message: "\\middle must appear between \\left and \\right")
                        return nil
                    }
                    guard let delim = self.readDelimiter(),
                          let boundary = tables.boundary(forDelimiter: delim) else {
                        self.setError(.invalidDelimiter, message: "Invalid delimiter following \\middle")
                        return nil
                    }
                    currentInnerAtom!.middleDelimiters.append((index: list.atoms.count, delimiter: boundary))
                    prevAtom = nil
                    continue
                }
                let done = stopCommand(command, list:list, stopChar:stop)
                if done != nil {
                    return done
                } else if error != nil {
                    return nil
                }
                if self.applyModifier(command, atom:prevAtom) {
                    continue
                }
                
                // From here on, packages can define what a command means.
                command = tables.aliases[command] ?? command
                if case .list(let build)? = tables.commands[command] {
                    guard let result = build(&self, command) else {
                        self.setInvalidCommand(command)
                        return nil
                    }
                    prevAtom = result.atoms.last
                    list.append(result)
                    if oneCharOnly {
                        return list
                    }
                    continue
                } else if case .atom(let build)? = tables.commands[command] {
                    atom = build(&self, command)
                    if atom == nil {
                        self.setInvalidCommand(command)
                        return nil
                    }
                } else if !tables.definesAtom(command), command == "nonumber" || command == "notag" {
                    // Equations are not numbered here anyway.
                    continue
                } else if !tables.definesAtom(command), command == "label" {
                    guard self.verbatimArgument(of: command) != nil else { return nil }
                    continue
                } else if !tables.definesAtom(command), let fontStyle = MTMathAtomFactory.fontStyleWithName(command) {
                    let oldSpacesAllowed = spacesAllowed
                    // Text has special consideration where it allows spaces without escaping.
                    spacesAllowed = command == "text"
                    let oldFontStyle = currentFontStyle
                    currentFontStyle = fontStyle
                    if let sublist = self.buildInternal(true) {
                        // Restore the font style.
                        currentFontStyle = oldFontStyle
                        spacesAllowed = oldSpacesAllowed
                        
                        prevAtom = sublist.atoms.last
                        list.append(sublist)
                        if oneCharOnly {
                            return list
                        }
                    }
                    continue
                } else {
                    atom = self.atomForCommand(command)
                    if atom == nil {
                        // this was an unknown command,
                        // we flag an error and return
                        // (note setError will not set the error if there is already one, so we flag internal error
                        // in the odd case that an _error is not set.
                        self.setError(.internalError, message:"Internal error")
                        return nil
                    }
                }
            } else if char == "&" {
                // used for column separation in tables
                assert(!oneCharOnly, "This should have been handled before")
                if stop == "]" { return self.missingBracket(before: "&") }
                if self.currentEnv != nil {
                    return list
                } else if isDenominator {
                    self.unlookCharacter()
                    isAtEndOfCell = true
                    return list
                } else {
                    // Create a new table with the current list and a default env
                    if let table = self.buildTable(env: nil, firstList: list, isRow: false) {
                        return MTMathList(atom: table)
                    } else {
                        return nil
                    }
                }
            } else if spacesAllowed && char == " " {
                // If spaces are allowed then spaces do not need escaping with a \ before being used.
                atom = MTCommandTables.base.atom(forSymbol: " ")
            } else if spacesAllowed && char == "-" {
                // In text this is a hyphen, not a minus sign.
                atom = MTMathAtom(type: .ordinary, value: "-")
            } else {
                atom = MTMathAtomFactory.atom(forCharacter: char)
                if atom == nil {
                    // Not a recognized character in standard math mode
                    // In text mode (spacesAllowed && roman style), accept any Unicode character for fallback font support
                    // This enables Chinese, Japanese, Korean, emoji, etc. in \text{} commands
                    if spacesAllowed && currentFontStyle == .roman {
                        atom = MTMathAtom(type: .ordinary, value: String(char))
                    } else {
                        // In math mode or non-text commands, skip unrecognized characters
                        continue
                    }
                }
            }
            
            assert(atom != nil, "Atom shouldn't be nil")
            // An atom of a package can have a font style of its own.
            if atom?.fontStyle == .defaultStyle { atom?.fontStyle = currentFontStyle }
            list.add(atom)
            prevAtom = atom
            
            if oneCharOnly {
                return list
            }
        }
        if stop != nil {
            if stop == "}" {
                // We did not find a corresponding closing brace.
                self.setError(.mismatchBraces, message:"Missing closing brace")
            } else {
                // we never found our stop character
                let errorMessage = "Expected character not found: \(stop!)"
                self.setError(.characterNotFound, message:errorMessage)
            }
        }
        return list
    }
    
    
    /// Whether the command ends the list in front of it, so that it cannot be an argument.
    private static func endsList(_ command: String) -> Bool {
        ["right", "end", "\\", "cr"].contains(command) || fractionCommands[command] != nil
    }

    /// Reports that a new cell or row starts inside brackets that are still open. It would end outside of them.
    private mutating func missingBracket(before text: String) -> MTMathList? {
        self.setError(.mismatchBraces, message: "Missing ] before \(text)")
        return nil
    }

    /// The types whose spacing a group of braces takes away.
    private static let spacedTypes: Set<MTMathAtomType> = [.binaryOperator, .relation, .punctuation, .open, .close]

    /// In TeX a group is an ordinary atom. That shows when it is empty (`{}+x` has a binary plus) and when
    /// it holds a single symbol (`1{,}5` has no space after the comma).
    private static func makeGroupOrdinary(_ list: MTMathList) {
        if list.atoms.isEmpty {
            list.add(MTMathAtom(type: .ordinary, value: ""))
        } else if list.atoms.count == 1, spacedTypes.contains(list.atoms[0].type) {
            list.atoms[0].type = .ordinary
        }
    }

    /// Whether the atom is an ordinary one that would be read as another type without braces around it.
    private static func needsBraces(_ atom: MTMathAtom) -> Bool {
        guard atom.type == .ordinary, atom.nucleus.count == 1, let character = atom.nucleus.first,
              character != "-" else { return false } // a hyphen is written as text
        if character == "\u{2212}" || character == "\u{2236}" { return true }
        let written: MTMathAtom?
        if let command = MTMathAtomFactory.latexSymbolName(for: atom) {
            written = MTMathAtomFactory.atom(forLatexSymbol: command)
        } else {
            written = MTMathAtomFactory.atom(forCharacter: character)
        }
        return written.map { spacedTypes.contains($0.type) } ?? false
    }

    // MARK: - MTMathList to LaTeX conversion
    
    /// This converts the MTMathList to LaTeX.
    public static func mathListToString(_ ml: MTMathList?) -> String {
        MTStackGuard.run { self.makeString(from: ml) }
    }

    private static func makeString(from ml: MTMathList?) -> String {
        var str = ""
        var currentfontStyle = MTFontStyle.defaultStyle
        /// Whether the string ends with a `\text{...}` that the next character can join.
        var endsWithText = false
        if let atomList = ml {
            // The style is not known here, so a choice is written in the form for display style.
            for atom in atomList.atoms.flatMap({ ($0 as? MTStyleChoice)?.displayForm ?? [$0] }) {
                // What only \text can contain is not in the font style around it.
                let isText = Self.isOnlyInText(atom)
                let joinsText = endsWithText && isText
                endsWithText = isText && atom.superScript == nil && atom.subScript == nil
                let fontStyle = isText ? .defaultStyle : atom.fontStyle
                if currentfontStyle != fontStyle {
                    if currentfontStyle != .defaultStyle {
                        str += "}"
                    }
                    if fontStyle != .defaultStyle {
                        let fontStyleName = MTMathAtomFactory.fontNameForStyle(fontStyle)
                        str += "\\\(fontStyleName){"
                    }
                    currentfontStyle = fontStyle
                }
                if atom.type == .fraction {
                    if let frac = atom as? MTFraction {
                        // A ruled fraction that also carries delimiters cannot be
                        // expressed by \frac (no delimiters) or \binom (no rule), so it
                        // must also round-trip through \genfrac.
                        let ruledWithDelimiters = frac.hasRule
                            && !(frac.leftDelimiter.isEmpty && frac.rightDelimiter.isEmpty)
                            && !frac.isContinuedFraction
                        if frac.forcedStyle != nil || frac.ruleThickness != nil || ruledWithDelimiters {
                            // Serialize as \genfrac to preserve explicit thickness/style/delimiters.
                            let thickness: String
                            if let t = frac.ruleThickness {
                                let num = (t == t.rounded()) ? String(format: "%.0f", t) : "\(t)"
                                thickness = "\(num)pt"
                            } else {
                                thickness = ""
                            }
                            let styleStr = frac.forcedStyle.map { "\($0.rawValue)" } ?? ""
                            str += "\\genfrac{\(frac.leftDelimiter)}{\(frac.rightDelimiter)}{\(thickness)}{\(styleStr)}{\(mathListToString(frac.numerator))}{\(mathListToString(frac.denominator))}"
                        } else if frac.isContinuedFraction {
                            // Generate \cfrac with optional alignment
                            if frac.alignment != "c" {
                                str += "\\cfrac[\(frac.alignment)]{\(mathListToString(frac.numerator))}{\(mathListToString(frac.denominator))}"
                            } else {
                                str += "\\cfrac{\(mathListToString(frac.numerator))}{\(mathListToString(frac.denominator))}"
                            }
                        } else if frac.hasRule {
                            str += "\\frac{\(mathListToString(frac.numerator))}{\(mathListToString(frac.denominator))}"
                        } else {
                            let command: String
                            if frac.leftDelimiter.isEmpty && frac.rightDelimiter.isEmpty {
                                command = "atop"
                            } else if frac.leftDelimiter == "(" && frac.rightDelimiter == ")" {
                                command = "choose"
                            } else if frac.leftDelimiter == "{" && frac.rightDelimiter == "}" {
                                command = "brace"
                            } else if frac.leftDelimiter == "[" && frac.rightDelimiter == "]" {
                                command = "brack"
                            } else {
                                command = "atopwithdelims\(frac.leftDelimiter)\(frac.rightDelimiter)"
                            }
                            str += "{\(mathListToString(frac.numerator)) \\\(command) \(mathListToString(frac.denominator))}"
                        }
                    }
                } else if atom.type == .radical {
                    str += "\\sqrt"
                    if let rad = atom as? MTRadical {
                        if rad.degree != nil {
                            str += "[\(mathListToString(rad.degree))]"
                        }
                        str += "{\(mathListToString(rad.radicand))}"
                    }
                } else if atom.type == .inner {
                    if let cases = (atom as? MTInner)?.casesTable {
                        // The environment adds the brace and the space itself
                        str += mathListToString(MTMathList(atom: cases))
                    } else if let inner = atom as? MTInner {
                        if inner.leftBoundary != nil || inner.rightBoundary != nil {
                            if inner.leftBoundary != nil {
                                str += "\\left\(delimToString(delim: inner.leftBoundary!)) "
                            } else {
                                str += "\\left. "
                            }
                            
                            // Interleave any \middle delimiters at their recorded
                            // atom indices so they round-trip (mirrors the segment
                            // splitting the typesetter performs in makeLeftRight).
                            let middles = inner.middleDelimiters.sorted { $0.index < $1.index }
                            if middles.isEmpty {
                                str += mathListToString(inner.innerList)
                            } else {
                                let allAtoms = inner.innerList?.atoms ?? []
                                var segStart = 0
                                func emitSegment(_ from: Int, _ to: Int) {
                                    guard from < to else { return }
                                    let seg = MTMathList()
                                    for atom in allAtoms[from..<to] { seg.add(atom) }
                                    str += mathListToString(seg)
                                }
                                for middle in middles {
                                    let clamped = max(segStart, min(middle.index, allAtoms.count))
                                    emitSegment(segStart, clamped)
                                    str += "\\middle\(delimToString(delim: middle.delimiter)) "
                                    segStart = clamped
                                }
                                emitSegment(segStart, allAtoms.count)
                            }

                            if inner.rightBoundary != nil {
                                str += "\\right\(delimToString(delim: inner.rightBoundary!)) "
                            } else {
                                str += "\\right. "
                            }
                        } else {
                            str += "{\(mathListToString(inner.innerList))}"
                        }
                    }
                } else if atom.type == .table {
                    if let table = atom as? MTMathTable {
                        // A matrix whose columns are not centered has an option for them
                        let alignment = table.environment == "matrix" ? table.get(alignmentForColumn: 0) : .center
                        let environment = alignment == .center ? table.environment : "matrix*"
                        if !table.environment.isEmpty {
                            str += "\\begin{\(environment)}"
                            if alignment != .center { str += alignment == .left ? "[l]" : "[r]" }
                        }
                        
                        for i in 0..<table.numRows {
                            let row = table.cells[i]
                            for j in 0..<row.count {
                                var atoms = row[j].atoms[...]
                                if ["matrix", "smallmatrix", "cases"].contains(table.environment) {
                                    if atoms.first?.type == .style {
                                        // leave out the first atom
                                        atoms.removeFirst()
                                    }
                                }
                                if table.environment == "eqalign" || table.environment == "aligned" || table.environment == "split" {
                                    if j == 1, let first = atoms.first, first.type == .ordinary && first.nucleus.count == 0 {
                                        // leave out the empty nucleus added for spacing
                                        atoms.removeFirst()
                                    }
                                }
                                str += mathListToString(MTMathList(atoms: Array(atoms)))
                                if j < row.count - 1 {
                                    str += "&"
                                }
                            }
                            if i < table.numRows - 1 {
                                str += "\\\\" + (table.rowGaps[i].map { "[\($0)]" } ?? "") + " "
                            }
                        }
                        if !table.environment.isEmpty {
                            str += "\\end{\(environment)}"
                        }
                    }
                } else if atom.type == .overline {
                    if let overline = atom as? MTOverLine {
                        str += "\\overline"
                        str += "{\(mathListToString(overline.innerList))}"
                    }
                } else if atom.type == .underline {
                    if let underline = atom as? MTUnderLine {
                        str += "\\underline"
                        str += "{\(mathListToString(underline.innerList))}"
                    }
                } else if atom.type == .accent {
                    if let accent = atom as? MTAccent {
                        // Without a name, the package of the accent is not loaded any more.
                        let command = MTMathAtomFactory.accentName(accent).map { "\\\($0)" } ?? ""
                        str += "\(command){\(mathListToString(accent.innerList))}"
                    }
                } else if atom.type == .overUnder {
                    if let overUnder = atom as? MTOverUnder {
                        if overUnder.isStackrel {
                            str += "\\stackrel{\(mathListToString(overUnder.over))}{\(mathListToString(overUnder.base))}"
                        } else if overUnder.over != nil {
                            str += "\\overset{\(mathListToString(overUnder.over))}{\(mathListToString(overUnder.base))}"
                        } else {
                            str += "\\underset{\(mathListToString(overUnder.under))}{\(mathListToString(overUnder.base))}"
                        }
                    }
                } else if atom.type == .cancel {
                    if let cancel = atom as? MTCancel {
                        let command: String
                        switch cancel.cancelType {
                        case .forward:  command = "cancel"
                        case .backward: command = "bcancel"
                        case .cross:    command = "xcancel"
                        }
                        str += "\\\(command){\(mathListToString(cancel.innerList))}"
                    }
                } else if atom.type == .overlap {
                    if let overlap = atom as? MTOverlap {
                        let command: String
                        switch overlap.overlapType {
                        case .left:   command = "mathllap"
                        case .right:  command = "mathrlap"
                        case .center: command = "mathclap"
                        }
                        str += "\\\(command){\(mathListToString(overlap.innerList))}"
                    }
                } else if atom.type == .phantom {
                    if let phantom = atom as? MTPhantom {
                        let command: String
                        switch phantom.phantomType {
                        case .full:       command = "phantom"
                        case .horizontal: command = "hphantom"
                        case .vertical:   command = "vphantom"
                        }
                        str += "\\\(command){\(mathListToString(phantom.innerList))}"
                    }
                } else if let color = atom as? MTMathColor {
                    str += "\\color{\(color.colorString)}{\(mathListToString(color.innerList))}"
                } else if let color = atom as? MTMathTextColor {
                    str += "\\textcolor{\(color.colorString)}{\(mathListToString(color.innerList))}"
                } else if let color = atom as? MTMathColorbox {
                    str += "\\colorbox{\(color.colorString)}{\(mathListToString(color.innerList))}"
                } else if atom.type == .bond {
                    if let bond = atom as? MTBond {
                        str += "\\ce{\\bond{\(bond.bondType.rawValue)}}"
                    }
                } else if atom.type == .extensibleArrow {
                    if let arrow = atom as? MTExtensibleArrow {
                        let command: String
                        switch arrow.direction {
                        case .right:     command = "xrightarrow"
                        case .left:      command = "xleftarrow"
                        case .leftRight: command = "xleftrightarrow"
                        case .rightLeftArrows:  command = "xrightleftarrows"
                        case .equilibrium:      command = "xrightleftharpoons"
                        case .rightEquilibrium: command = "xrightequilibrium"
                        case .leftEquilibrium:  command = "xleftequilibrium"
                        }
                        str += "\\\(command)"
                        if let under = arrow.underScript {
                            str += "[\(mathListToString(under))]"
                        }
                        str += "{\(mathListToString(arrow.overScript))}"
                    }
                } else if atom.type == .largeOperator {
                    let op = atom as? MTLargeOperator ?? MTLargeOperator(value: atom.nucleus, limits: false)
                    if let command = MTMathAtomFactory.latexSymbolName(for: atom),
                       let originalOp = MTMathAtomFactory.atom(forLatexSymbol: command) as? MTLargeOperator {
                        str += "\\\(command) "
                        if originalOp.limits != op.limits {
                            if op.limits {
                                str += "\\limits "
                            } else {
                                str += "\\nolimits "
                            }
                        }
                    } else {
                        // custom operator from \operatorname, which has no command of its own
                        str += "\\operatorname\(op.limits ? "*" : ""){\(Self.latex(ofCharacters: op.nucleus))}"
                    }
                } else if atom.type == .space {
                    if let space = atom as? MTMathSpace {
                        if let command = Self.spaceToCommands[space.space] {
                            str += "\\\(command) "
                        } else {
                            str += String(format: "\\mkern%.1fmu", space.space)
                        }
                    }
                } else if atom.type == .style {
                    if let style = atom as? MTMathStyle {
                        if let command = Self.styleToCommands[style.style] {
                            str += "\\\(command) "
                        }
                    }
                } else if atom.nucleus.isEmpty {
                    str += "{}"
                } else {
                    let isGroup = Self.needsBraces(atom)
                    if isGroup { str += "{" }
                    if atom.nucleus == "\u{2236}" {
                        // math colon
                        str += ":"
                    } else if atom.nucleus == "\u{2212}" {
                        // math minus
                        str += "-"
                    } else if let command = MTMathAtomFactory.latexSymbolName(for: atom) {
                        str += "\\\(command) "
                    } else if let negation = Self.negation(for: atom) {
                        str += negation
                    } else if joinsText {
                        str.insert(contentsOf: atom.nucleus, at: str.index(before: str.endIndex))
                    } else {
                        // A minus sign is U+2212, so this is a hyphen, which only text can contain.
                        str += Self.latex(ofCharacters: atom.nucleus, textOnly: "-")
                    }
                    if isGroup { str += "}" }
                }
                
                if currentfontStyle != .defaultStyle && (atom.superScript != nil || atom.subScript != nil) {
                    // The scripts have font styles of their own, so they go outside the braces.
                    str += "}"
                    currentfontStyle = .defaultStyle
                }

                if atom.superScript != nil {
                    str += "^{\(mathListToString(atom.superScript))}"
                }
                
                if atom.subScript != nil {
                    str += "_{\(mathListToString(atom.subScript))}"
                }
            }
        }
        if currentfontStyle != .defaultStyle {
            str += "}"
        }
        return str
    }
    
    /// The types of atoms that are written as their characters if they have no command.
    private static let characterTypes: Set<MTMathAtomType> =
        [.ordinary, .number, .variable, .binaryOperator, .unaryOperator, .relation, .open, .close, .punctuation]

    /// The characters that a list holds in another form than the one that is written.
    private static let writtenCharacters: [Character: Character] = ["\u{2212}": "-", "\u{2236}": ":"]

    /// Whether the parser reads the character only inside `\text`, and skips it elsewhere.
    private static func isOnlyInText(_ character: Character) -> Bool {
        !"\\{}^_&".contains(character) && writtenCharacters[character] == nil
            && MTMathAtomFactory.atom(forCharacter: character) == nil
    }

    /// The same for an atom, which must not have a command. Otherwise that is written.
    private static func isOnlyInText(_ atom: MTMathAtom) -> Bool {
        characterTypes.contains(atom.type) && !atom.nucleus.isEmpty && atom.nucleus.allSatisfy { isOnlyInText($0) }
            && MTMathAtomFactory.latexSymbolName(for: atom) == nil && negation(for: atom) == nil
    }

    /// The combination with `\not` that gives the atom.
    private static func negation(for atom: MTMathAtom) -> String? {
        guard atom.type == .relation, let negated = notCombinations.first(where: { $0.value == atom.nucleus })?.key else { return nil }
        return "\\not\\\(negated) "
    }

    /// Writes characters so that the parser reads each of them. `textOnly` are more of those that need `\text`.
    private static func latex(ofCharacters characters: String, textOnly: String = "") -> String {
        var latex = "", isInText = false
        for character in characters {
            let needsText = textOnly.contains(character) || isOnlyInText(character)
            if needsText != isInText { latex += needsText ? "\\text{" : "}" }
            isInText = needsText
            latex.append(writtenCharacters[character] ?? character)
        }
        return isInText ? latex + "}" : latex
    }

    /// The delimiter as it is written after `\left`. It is a dot, which stands for no delimiter, if the package that
    /// defines it is not loaded any more.
    public static func delimToString(delim: MTMathAtom) -> String {
        if let command = MTMathAtomFactory.getDelimiterName(of: delim) {
            let singleChars = [ "(", ")", "[", "]", "<", ">", "|", ".", "/"]
            if singleChars.contains(command) {
                return command
            } else if command == "||" {
                return "\\|"
            } else {
                return "\\\(command)"
            }
        }
        return delim.type == .boundary ? "." : ""
    }
    
    mutating func atomForCommand(_ command:String) -> MTMathAtom? {
        if let atom = tables.symbols[command] {
            return atom.copy()
        }
        if let accent = tables.accent(withName: command) {
            // The command is an accent
            accent.innerList = self.buildInternal(true)
            return accent;
        } else if command == "frac" {
            // A fraction command has 2 arguments
            let frac = MTFraction()
            frac.numerator = self.buildInternal(true)
            frac.denominator = self.buildInternal(true)
            return frac;
        } else if command == "cfrac" {
            // A continued fraction command with optional alignment and 2 arguments
            let frac = MTFraction()
            frac.isContinuedFraction = true

            // Parse optional alignment parameter [l], [r], [c]
            skipSpaces()
            if hasCharacters && string[currentCharIndex] == "[" {
                _ = getNextCharacter() // consume '['
                guard hasCharacters else {
                    self.setError(.characterNotFound, message: "Missing ] after \\cfrac")
                    return nil
                }
                let alignmentChar = getNextCharacter()
                if alignmentChar == "l" || alignmentChar == "r" || alignmentChar == "c" {
                    frac.alignment = String(alignmentChar)
                }
                // Consume closing ']'
                if hasCharacters && string[currentCharIndex] == "]" {
                    _ = getNextCharacter()
                }
            }

            frac.numerator = self.buildInternal(true)
            frac.denominator = self.buildInternal(true)
            return frac;
        } else if command == "dfrac" {
            // Display-style fraction command has 2 arguments
            let frac = MTFraction()
            let numerator = self.buildInternal(true)
            let denominator = self.buildInternal(true)

            // Prepend \displaystyle to force display mode rendering
            let displayStyle = MTMathStyle(style: .display)
            displayStyle.isIgnoredByChoices = true
            numerator?.insert(displayStyle, at: 0)
            denominator?.insert(displayStyle, at: 0)

            frac.numerator = numerator
            frac.denominator = denominator
            return frac;
        } else if command == "tfrac" {
            // Text-style fraction command has 2 arguments
            let frac = MTFraction()
            let numerator = self.buildInternal(true)
            let denominator = self.buildInternal(true)

            // Prepend \textstyle to force text mode rendering
            let textStyle = MTMathStyle(style: .text)
            numerator?.insert(textStyle, at: 0)
            denominator?.insert(textStyle, at: 0)

            frac.numerator = numerator
            frac.denominator = denominator
            return frac;
        } else if command == "binom" {
            // A binom command has 2 arguments
            let frac = MTFraction(hasRule: false)
            frac.numerator = self.buildInternal(true)
            frac.denominator = self.buildInternal(true)
            frac.leftDelimiter = "(";
            frac.rightDelimiter = ")";
            return frac;
        } else if command == "operatorname" || command == "operatorname*" {
            // \operatorname{name} creates a custom operator with proper spacing
            // \operatorname*{name} creates an operator with limits above/below
            let hasLimits = command.hasSuffix("*")

            // Parse the operator name
            let content = self.buildInternal(true)
            if content?.atoms.contains(where: { $0 is MTStyleChoice }) == true {
                self.setError(.invalidCommand, message: "The style inside \\\(command) is not known, so nothing in it can depend on the style")
                return nil
            }

            // Convert the parsed content to a string
            var operatorName = ""
            if let atoms = content?.atoms {
                for atom in atoms {
                    operatorName += atom.nucleus
                }
            }

            if operatorName.isEmpty {
                let errorMessage = "Missing operator name for \\operatorname"
                self.setError(.invalidCommand, message: errorMessage)
                return nil
            }

            return MTLargeOperator(value: operatorName, limits: hasLimits)
        } else if command == "sqrt" {
            // A sqrt command with one argument
            let rad = MTRadical()
            guard self.hasCharacters else {
                rad.radicand = self.buildInternal(true)
                return rad
            }
            let ch = self.getNextCharacter()
            if (ch == "[") {
                // special handling for sqrt[degree]{radicand}
                rad.degree = self.buildInternal(false, stopChar:"]")
                rad.radicand = self.buildInternal(true)
            } else {
                self.unlookCharacter()
                rad.radicand = self.buildInternal(true)
            }
            return rad;
        } else if command == "left" {
            // Save the current inner while a new one gets built.
            let oldInner = currentInnerAtom
            currentInnerAtom = MTInner()
            currentInnerAtom!.leftBoundary = self.getBoundaryAtom("left")
            if currentInnerAtom!.leftBoundary == nil {
                return nil;
            }
            let oldOpened = opened
            opened = .left
            currentInnerAtom!.innerList = self.buildInternal(false)
            opened = oldOpened
            if currentInnerAtom!.rightBoundary == nil {
                // A right node would have set the right boundary so we must be missing the right node.
                let errorMessage = "Missing \\right"
                self.setError(.missingRight, message:errorMessage)
                return nil
            }
            // reinstate the old inner atom.
            let newInner = currentInnerAtom;
            currentInnerAtom = oldInner;
            return newInner;
        } else if command == "overline" {
            // The overline command has 1 arguments
            let over = MTOverLine()
            over.innerList = self.buildInternal(true)
            return over
        } else if command == "underline" {
            // The underline command has 1 arguments
            let under = MTUnderLine()
            under.innerList = self.buildInternal(true)
            return under
        } else if command == "phantom" || command == "hphantom" || command == "vphantom" {
            let phantom = MTPhantom()
            switch command {
            case "hphantom": phantom.phantomType = .horizontal
            case "vphantom": phantom.phantomType = .vertical
            default:         phantom.phantomType = .full
            }
            phantom.innerList = self.buildInternal(true)
            return phantom
        } else if command == "mkern" || command == "mskip" {
            guard let space = self.readMathUnits() else {
                self.setError(.invalidCommand, message: "Expected a length in mu after \\\(command)")
                return nil
            }
            return MTMathSpace(space: space)
        } else if let direction = Self.extensibleArrows[command] {
            // \xrightarrow[under]{over} etc. The [under] argument is optional.
            let arrow = MTExtensibleArrow()
            arrow.direction = direction
            self.skipSpaces()
            if self.hasCharacters && self.string[self.currentCharIndex] == "[" {
                _ = self.getNextCharacter() // consume '['
                arrow.underScript = self.buildInternal(false, stopChar: "]")
            }
            arrow.overScript = self.buildInternal(true)
            return arrow
        } else if command == "genfrac" {
            // \genfrac{left}{right}{thickness}{style}{num}{den}
            let frac = MTFraction()

            let leftDelim = self.readBracedText()
            let rightDelim = self.readBracedText()
            let thicknessStr = self.readBracedText()
            let styleStr = self.readBracedText()

            // Delimiter arguments are scoped to a single delimiter character (the
            // forms used by \genfrac in practice: "(", ")", "[", "]", "|", etc.).
            // Empty or "." means "no delimiter". This is stored verbatim and
            // round-trips cleanly (the same convention used by \binom). Multi-
            // character / named delimiter tokens (e.g. \langle) are not supported
            // here and produce a parse error rather than a wrong glyph.
            func normalizeGenfracDelimiter(_ raw: String?) -> (value: String, ok: Bool) {
                let trimmed = (raw ?? "").trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty || trimmed == "." { return ("", true) }
                // Braces are grouping characters: a bare "{" or "}" cannot be
                // stored as a delimiter and re-serialized as `\genfrac{{}...`
                // without breaking `readBracedText`'s brace balancing, so it would
                // not round-trip. Real LaTeX spells brace delimiters as `\{`/`\}`
                // anyway. Reject bare braces explicitly rather than accept a value
                // that cannot round-trip.
                if trimmed == "{" || trimmed == "}" { return ("", false) }
                // Accept a single delimiter character only if it is a known,
                // *self-mapping* delimiter (e.g. "(", ")", "[", "]", "|", "/"):
                // one whose own glyph IS the delimiter glyph. The stored value is
                // re-rendered literally via `findGlyphForBoundary` (it draws the
                // glyph of the stored character, not a boundary-mapped nucleus), so
                // self-mapping is what makes both the render and the round-trip
                // correct — the stored value draws the right glyph AND re-parses to
                // itself.
                //
                // This deliberately excludes characters that map to a *different*
                // delimiter glyph, notably "<"/">" (which map to the angle brackets
                // U+2329/U+232A). Accepting them would either render the literal
                // less-than/greater-than glyph (wrong glyph) or, if we stored the
                // mapped nucleus, fail to round-trip (the angle code points are not
                // re-parseable delimiter tokens, and their named forms \langle /
                // \rangle are multi-char tokens rejected below by design). In real
                // TeX "<"/">" are not valid delimiters either — \langle/\rangle are
                // required — so this matches TeX scope. Likewise non-delimiters such
                // as "a" are rejected (they would force-unwrap to a crash during
                // typesetting). See also the bare-brace rejection above.
                if trimmed.count == 1,
                   tables.boundary(forDelimiter: trimmed)?.nucleus == trimmed {
                    return (trimmed, true)
                }
                return ("", false)
            }
            let (leftValue, leftOK) = normalizeGenfracDelimiter(leftDelim)
            let (rightValue, rightOK) = normalizeGenfracDelimiter(rightDelim)
            if !leftOK || !rightOK {
                self.setError(.invalidDelimiter, message: "Invalid delimiter for \\genfrac (use a single delimiter character)")
                return nil
            }
            frac.leftDelimiter = leftValue
            frac.rightDelimiter = rightValue

            // Thickness: empty (or whitespace-only) -> font default (with rule);
            // explicit -> use value, hasRule true only when thickness > 0.
            let thicknessTrimmed = (thicknessStr ?? "").trimmingCharacters(in: .whitespaces)
            if !thicknessTrimmed.isEmpty {
                if let parsed = self.parseLength(thicknessTrimmed) {
                    frac.ruleThickness = parsed
                    frac.hasRule = parsed > 0
                } else {
                    self.setError(.invalidCommand, message: "Invalid thickness for \\genfrac: \(thicknessTrimmed)")
                    return nil
                }
            } else {
                frac.ruleThickness = nil
                frac.hasRule = true
            }

            // Style: 0=display, 1=text, 2=script, 3=scriptscript. Empty (or
            // whitespace-only) -> inherit.
            let styleTrimmed = (styleStr ?? "").trimmingCharacters(in: .whitespaces)
            if !styleTrimmed.isEmpty {
                if let styleNum = Int(styleTrimmed), let forced = MTLineStyle(rawValue: styleNum) {
                    frac.forcedStyle = forced
                } else {
                    self.setError(.invalidCommand, message: "Invalid style for \\genfrac: \(styleTrimmed)")
                    return nil
                }
            }

            frac.numerator = self.buildInternal(true)
            frac.denominator = self.buildInternal(true)
            return frac
        } else if command == "mathllap" {
            // \mathllap{x} renders x with zero width, overlapping to the left.
            let overlap = MTOverlap()
            overlap.overlapType = .left
            overlap.innerList = self.buildInternal(true)
            return overlap
        } else if command == "mathrlap" {
            // \mathrlap{x} renders x with zero width, overlapping to the right.
            let overlap = MTOverlap()
            overlap.overlapType = .right
            overlap.innerList = self.buildInternal(true)
            return overlap
        } else if command == "lefteqn" {
            // \lefteqn{x} is the same in display style, for a long left side in eqnarray.
            let overlap = MTOverlap()
            overlap.overlapType = .right
            overlap.innerList = self.buildInternal(true)
            overlap.innerList?.insert(MTMathStyle(style: .display), at: 0)
            return overlap
        } else if command == "mathclap" {
            // \mathclap{x} renders x with zero width, centered on the insertion point.
            let overlap = MTOverlap()
            overlap.overlapType = .center
            overlap.innerList = self.buildInternal(true)
            return overlap
        } else if command == "cancel" {
            // \cancel{x} strikes through with a forward diagonal.
            let cancel = MTCancel()
            cancel.cancelType = .forward
            cancel.innerList = self.buildInternal(true)
            return cancel
        } else if command == "bcancel" {
            // \bcancel{x} strikes through with a backward diagonal.
            let cancel = MTCancel()
            cancel.cancelType = .backward
            cancel.innerList = self.buildInternal(true)
            return cancel
        } else if command == "xcancel" {
            // \xcancel{x} strikes through with both diagonals (X).
            let cancel = MTCancel()
            cancel.cancelType = .cross
            cancel.innerList = self.buildInternal(true)
            return cancel
        } else if command == "overset" {
            // \overset{annotation}{base} places the annotation above the base.
            let overUnder = MTOverUnder()
            overUnder.over = self.buildInternal(true)
            overUnder.base = self.buildInternal(true)
            return overUnder
        } else if command == "underset" {
            // \underset{annotation}{base} places the annotation below the base.
            let overUnder = MTOverUnder()
            overUnder.under = self.buildInternal(true)
            overUnder.base = self.buildInternal(true)
            return overUnder
        } else if command == "stackrel" {
            // \stackrel{annotation}{relation} places the annotation above the relation,
            // and the result is spaced as a relation.
            let overUnder = MTOverUnder()
            overUnder.over = self.buildInternal(true)
            overUnder.base = self.buildInternal(true)
            overUnder.isStackrel = true
            return overUnder
        } else if command == "substack" {
            // \substack reads ONE braced argument containing rows separated by \\
            // Similar to how \frac reads {numerator}{denominator}

            // Read the braced content using standard pattern
            let content = self.buildInternal(true)

            if content == nil {
                return nil
            }
            // The rows are in script style
            if styleChoices.exist { content!.resolveChoices(isDisplay: false) }

            // The content may already be a table if \\ was encountered
            // Check if we got a table from the \\ parsing
            if content!.atoms.count == 1, let tableAtom = content!.atoms.first as? MTMathTable {
                return tableAtom
            }

            // Otherwise, single row - wrap in table
            var rows = [[MTMathList]]()
            rows.append([content!])

            var error: NSError? = self.error
            let table = MTMathAtomFactory.table(withEnvironment: nil, rows: rows, error: &error)
            if table == nil && self.error == nil {
                self.error = error
                return nil
            }

            return table
        } else if command == "begin" {
            let env = self.readEnvironment()
            if env == nil {
                return nil;
            }
            var alignment: MTColumnAlignment? = nil
            if env!.hasSuffix("*") && MTMathAtomFactory.matrixEnvs[env!] != nil {
                alignment = self.readOptionalAlignment()
                if self.error != nil {
                    return nil
                }
            }
            let table = self.buildTable(env: env, alignment: alignment, firstList:nil, isRow:false)
            return table
        } else if command == "color" {
            // A color command has 2 arguments
            let mathColor = MTMathColor()
            let color = self.readColor()
            if color == nil {
                return nil;
            }
            mathColor.colorString = color!
            mathColor.innerList = self.buildInternal(true)
            return mathColor
        } else if command == "textcolor" {
            // A textcolor command has 2 arguments
            let mathColor = MTMathTextColor()
            let color = self.readColor()
            if color == nil {
                return nil;
            }
            mathColor.colorString = color!
            mathColor.innerList = self.buildInternal(true)
            return mathColor
        } else if command == "colorbox" {
            // A color command has 2 arguments
            let mathColorbox = MTMathColorbox()
            let color = self.readColor()
            if color == nil {
                return nil;
            }
            mathColorbox.colorString = color!
            mathColorbox.innerList = self.buildInternal(true)
            return mathColorbox
        } else if command == "pmod" {
            // A pmod command has 1 argument - creates (mod n)
            let inner = MTInner()
            inner.leftBoundary = MTCommandTables.base.boundary(forDelimiter: "(")
            inner.rightBoundary = MTCommandTables.base.boundary(forDelimiter: ")")

            let innerList = MTMathList()

            // Add the "mod" operator (upright text)
            let modOperator = MTCommandTables.base.atom(forSymbol: "mod")!
            innerList.add(modOperator)

            // Add medium space between "mod" and argument (6mu)
            let space = MTMathSpace(space: 6.0)
            innerList.add(space)

            // Parse the argument from braces
            let argument = self.buildInternal(true)
            if let argList = argument {
                innerList.append(argList)
            }

            inner.innerList = innerList
            return inner
        } else if command == "not" {
            // Handle \not command with lookahead for comprehensive negation support
            let nextCommand = self.peekNextCommand()

            if let negatedUnicode = Self.notCombinations[nextCommand] {
                self.consumeNextCommand() // Remove base symbol from stream
                return MTMathAtom(type: .relation, value: negatedUnicode)
            } else {
                let errorMessage = "Unsupported \\not\\\(nextCommand) combination"
                self.setError(.invalidCommand, message: errorMessage)
                return nil
            }
        } else if let sizeMultiplier = Self.delimiterSizeCommands[command] {
            // Handle \big, \Big, \bigg, \Bigg and their variants
            let delim = self.readDelimiter()
            if delim == nil {
                let errorMessage = "Missing delimiter for \\\(command)"
                self.setError(.missingDelimiter, message: errorMessage)
                return nil
            }
            let boundary = tables.boundary(forDelimiter: delim!)
            if boundary == nil {
                let errorMessage = "Invalid delimiter for \\\(command): \(delim!)"
                self.setError(.invalidDelimiter, message: errorMessage)
                return nil
            }

            // Create MTInner with explicit delimiter height
            let inner = MTInner()

            // Determine if this is a left, right, or middle delimiter based on command suffix
            let isLeft = command.hasSuffix("l")
            let isRight = command.hasSuffix("r")
            // let isMiddle = command.hasSuffix("m")  // For future use

            if isLeft {
                inner.leftBoundary = boundary
                inner.rightBoundary = MTCommandTables.base.boundary(forDelimiter: ".")
            } else if isRight {
                inner.leftBoundary = MTCommandTables.base.boundary(forDelimiter: ".")
                inner.rightBoundary = boundary
            } else {
                // For \big, \Big, \bigg, \Bigg and \bigm variants, use the delimiter on both sides
                // but with empty inner content - it's just a sized delimiter
                inner.leftBoundary = boundary
                inner.rightBoundary = MTCommandTables.base.boundary(forDelimiter: ".")
            }

            inner.innerList = MTMathList()
            inner.delimiterHeight = sizeMultiplier  // Store multiplier, typesetter will compute actual height

            return inner
        } else {
            self.setInvalidCommand(command)
            return nil
        }
    }

    /// Reports a command that is unknown, or that failed without an error of its own.
    private mutating func setInvalidCommand(_ command: String) {
        self.setError(.invalidCommand, message: "Invalid command \\\(command)")
    }

    /// Reads a single `{...}` group as raw text, handling nested braces. Returns the
    /// content (which may be empty for `{}`), or nil if no opening brace is found.
    mutating func readBracedText() -> String? {
        if !self.expectCharacter("{") {
            self.setError(.characterNotFound, message: "Missing {")
            return nil
        }
        var result = ""
        var depth = 1
        while self.hasCharacters {
            let ch = self.getNextCharacter()
            if ch == "{" {
                depth += 1
            } else if ch == "}" {
                depth -= 1
                if depth == 0 { return result }
            }
            result.append(ch)
        }
        self.setError(.mismatchBraces, message: "Missing }")
        return nil
    }

    /// The commands for extensible arrows.
    static let extensibleArrows: [String: MTExtensibleArrow.ArrowDirection] = [
        "xrightarrow": .right,
        "xleftarrow": .left,
        "xleftrightarrow": .leftRight,
        "xrightleftarrows": .rightLeftArrows,
        "xrightleftharpoons": .equilibrium,
        "xrightequilibrium": .rightEquilibrium,
        "xleftequilibrium": .leftEquilibrium,
    ]

    /// Reads a length in math units, such as "3mu" or "-1.5mu". Returns nil if there is none.
    mutating func readMathUnits() -> CGFloat? {
        self.skipSpaces()
        var number = ""
        while self.hasCharacters, "+-.0123456789".contains(self.string[self.currentCharIndex]) {
            number.append(self.getNextCharacter())
        }
        guard let value = Double(number), self.expectCharacter("m"), self.expectCharacter("u") else { return nil }
        return CGFloat(value)
    }

    /// Reads what can follow `\\` without a space: an asterisk, which only matters for page breaks, and a distance in
    /// brackets. Brackets with something else are a part of the next row.
    private mutating func readRowGap() -> MTLength? {
        if self.hasCharacters && self.string[self.currentCharIndex] == "*" { _ = self.getNextCharacter() }
        let rest = self.string[self.currentCharIndex...]
        guard rest.first == "[", let end = rest.firstIndex(of: "]"),
              let gap = MTLength(String(rest[..<end].dropFirst())) else { return nil }
        self.currentCharIndex = self.string.index(after: end)
        return gap
    }

    /// Parses a TeX length such as "2pt", "0pt", "1.5pt" or a bare number into points.
    /// Only the `pt` unit (and unitless values) are supported, which suffices for \genfrac.
    func parseLength(_ string: String) -> CGFloat? {
        var s = string.trimmingCharacters(in: .whitespaces)
        if s.hasSuffix("pt") {
            s = String(s.dropLast(2)).trimmingCharacters(in: .whitespaces)
        }
        guard let value = Double(s) else { return nil }
        return CGFloat(value)
    }

    mutating func readColor() -> String? {
        if !self.expectCharacter("{") {
            // We didn't find an opening brace, so no env found.
            self.setError(.characterNotFound, message:"Missing {")
            return nil;
        }
        
        // Ignore spaces and nonascii.
        self.skipSpaces()
        
        // a string of all upper and lower case characters.
        var mutable = ""
        while self.hasCharacters {
            let ch = self.getNextCharacter()
            if ch == "#" || (ch >= "A" && ch <= "Z") || (ch >= "a" && ch <= "z") || (ch >= "0" && ch <= "9") {
                mutable.append(ch)  // appendString:[NSString stringWithCharacters:&ch length:1]];
            } else {
                // we went too far
                self.unlookCharacter()
                break;
            }
        }
        
        if !self.expectCharacter("}") {
            // We didn't find an closing brace, so invalid format.
            self.setError(.characterNotFound, message:"Missing }")
            return nil;
        }
        return mutable;
    }

    mutating func skipSpaces() {
        while self.hasCharacters {
            let ch = self.getNextCharacter().utf32Char
            if ch < 0x21 || ch > 0x7E {
                // skip non ascii characters and spaces
                continue;
            } else {
                self.unlookCharacter()
                return;
            }
        }
    }
    
    static var fractionCommands: [String:[Character]] {
        [
            "over": [],
            "atop" : [],
            "choose" : [ "(", ")"],
            "brack" : [ "[", "]"],
            "brace" : [ "{", "}"]
        ]
    }
    
    mutating func stopCommand(_ command: String, list:MTMathList, stopChar:Character?) -> MTMathList? {
        if command == "right" {
            if currentInnerAtom == nil {
                let errorMessage = "Missing \\left";
                self.setError(.missingLeft, message:errorMessage)
                return nil;
            }
            if openedExceptRows != .left {
                self.setMissingEnd(before: "\\right")
                return nil
            }
            // Rows without an environment end here as well.
            if opened == .rows { currentEnv!.ended = true }
            currentInnerAtom!.rightBoundary = self.getBoundaryAtom("right")
            if currentInnerAtom!.rightBoundary == nil {
                return nil;
            }
            // return the list read so far.
            return list
        } else if let delims = Self.fractionCommands[command] {
            var frac:MTFraction! = nil;
            if command == "over" {
                frac = MTFraction()
            } else {
                frac = MTFraction(hasRule: false)
            }
            if delims.count == 2 {
                frac.leftDelimiter = String(delims[0])
                frac.rightDelimiter = String(delims[1])
            }
            frac.numerator = list;
            frac.denominator = MTStackGuard.run { self.parseList(false, stopChar: stopChar, isDenominator: true) }
            if error != nil {
                return nil;
            }
            let fracList = MTMathList()
            fracList.add(frac)
            if isAtEndOfCell {
                // The fraction is the first cell of rows without an environment
                isAtEndOfCell = false
                if self.getNextCharacter() == "&" {
                    return self.buildTable(env: nil, firstList: fracList, isRow: false).map { MTMathList(atom: $0) }
                }
                return self.stopCommand(self.readCommand(), list: fracList, stopChar: stopChar)
            }
            return fracList
        } else if command == "\\" || command == "cr" {
            if stopChar == "]" { return self.missingBracket(before: "\\\(command)") }
            let gap = command == "cr" ? nil : self.readRowGap()
            if currentEnv != nil {
                // Stop the current list and increment the row count
                currentEnv!.rowGaps[currentEnv!.numRows] = gap
                currentEnv!.numRows+=1
                return list
            } else {
                // Create a new table with the current list and a default env
                if let table = self.buildTable(env: nil, firstList:list, isRow:true, firstGap: gap) {
                    return MTMathList(atom: table)
                }
            }
        } else if command == "end" {
            if case .until = openedExceptRows {
                self.setMissingEnd(before: "\\end")
                return nil
            }
            if currentEnv == nil {
                let errorMessage = "Missing \\begin";
                self.setError(.missingBegin, message:errorMessage)
                return nil
            }
            let env = self.readEnvironment()
            if env == nil {
                return nil
            }
            if env! != currentEnv!.envName {
                let errorMessage = "Begin environment name \(currentEnv!.envName ?? "(none)") does not match end name: \(env!)"
                self.setError(.invalidEnv, message:errorMessage)
                return nil
            }
            // Finish the current environment.
            currentEnv!.ended = true
            return list
        }
        return nil
    }

    /// The part opened last, or the one around it if that is rows without an environment.
    private var openedExceptRows: MTOpenedPart { opened == .rows ? currentEnv!.container : opened }

    /// Reports that the part opened last does not end before a command that ends a part around it.
    private mutating func setMissingEnd(before command: String) {
        if case .until(let character) = openedExceptRows {
            self.setError(.mismatchBraces, message: "Missing \(character) before \(command)")
        } else {
            self.setError(.missingEnd, message: "Missing \\end before \(command)")
        }
    }

    // Applies the modifier to the atom. Returns true if modifier applied.
    mutating func applyModifier(_ modifier:String, atom:MTMathAtom?) -> Bool {
        if modifier == "limits" {
            if atom?.type != .largeOperator {
                let errorMessage = "Limits can only be applied to an operator."
                self.setError(.invalidLimits, message:errorMessage)
            } else {
                let op = atom as! MTLargeOperator
                op.limits = true
            }
            return true
        } else if modifier == "nolimits" {
            if atom?.type != .largeOperator {
                let errorMessage = "No limits can only be applied to an operator."
                self.setError(.invalidLimits, message:errorMessage)
            } else {
                let op = atom as! MTLargeOperator
                op.limits = false
            }
            return true
        }
        return false
    }

    mutating func setError(_ code:MTParseErrors, message:String) {
        // Only record the first error.
        if error == nil {
            error = NSError(domain: MTParseError, code: code.rawValue, userInfo: [ NSLocalizedDescriptionKey : message ])
        }
    }
    
    mutating func atom(forCommand command: String) -> MTMathAtom? {
        if let atom = MTMathAtomFactory.atom(forLatexSymbol: command) {
            return atom
        }
        if let accent = MTMathAtomFactory.accent(withName: command) {
            accent.innerList = self.buildInternal(true)
            return accent
        } else if command == "frac" {
            let frac = MTFraction()
            frac.numerator = self.buildInternal(true)
            frac.denominator = self.buildInternal(true)
            return frac
        } else if command == "cfrac" {
            let frac = MTFraction()
            frac.isContinuedFraction = true

            // Parse optional alignment parameter [l], [r], [c]
            skipSpaces()
            if hasCharacters && string[currentCharIndex] == "[" {
                _ = getNextCharacter() // consume '['
                guard hasCharacters else {
                    self.setError(.characterNotFound, message: "Missing ] after \\cfrac")
                    return nil
                }
                let alignmentChar = getNextCharacter()
                if alignmentChar == "l" || alignmentChar == "r" || alignmentChar == "c" {
                    frac.alignment = String(alignmentChar)
                }
                // Consume closing ']'
                if hasCharacters && string[currentCharIndex] == "]" {
                    _ = getNextCharacter()
                }
            }

            frac.numerator = self.buildInternal(true)
            frac.denominator = self.buildInternal(true)
            return frac
        } else if command == "dfrac" {
            // Display-style fraction command has 2 arguments
            let frac = MTFraction()
            let numerator = self.buildInternal(true)
            let denominator = self.buildInternal(true)

            // Prepend \displaystyle to force display mode rendering
            let displayStyle = MTMathStyle(style: .display)
            displayStyle.isIgnoredByChoices = true
            numerator?.insert(displayStyle, at: 0)
            denominator?.insert(displayStyle, at: 0)

            frac.numerator = numerator
            frac.denominator = denominator
            return frac
        } else if command == "tfrac" {
            // Text-style fraction command has 2 arguments
            let frac = MTFraction()
            let numerator = self.buildInternal(true)
            let denominator = self.buildInternal(true)

            // Prepend \textstyle to force text mode rendering
            let textStyle = MTMathStyle(style: .text)
            numerator?.insert(textStyle, at: 0)
            denominator?.insert(textStyle, at: 0)

            frac.numerator = numerator
            frac.denominator = denominator
            return frac
        } else if command == "binom" {
            let frac = MTFraction(hasRule: false)
            frac.numerator = self.buildInternal(true)
            frac.denominator = self.buildInternal(true)
            frac.leftDelimiter = "("
            frac.rightDelimiter = ")"
            return frac
        } else if command == "bra" {
            // Dirac bra notation: \bra{psi} -> ⟨psi|
            let inner = MTInner()
            inner.leftBoundary = MTCommandTables.base.boundary(forDelimiter: "langle")
            inner.rightBoundary = MTCommandTables.base.boundary(forDelimiter: "|")
            inner.innerList = self.buildInternal(true)
            return inner
        } else if command == "ket" {
            // Dirac ket notation: \ket{psi} -> |psi⟩
            let inner = MTInner()
            inner.leftBoundary = MTCommandTables.base.boundary(forDelimiter: "|")
            inner.rightBoundary = MTCommandTables.base.boundary(forDelimiter: "rangle")
            inner.innerList = self.buildInternal(true)
            return inner
        } else if command == "braket" {
            // Dirac braket notation: \braket{phi}{psi} -> ⟨phi|psi⟩
            let inner = MTInner()
            inner.leftBoundary = MTCommandTables.base.boundary(forDelimiter: "langle")
            inner.rightBoundary = MTCommandTables.base.boundary(forDelimiter: "rangle")
            let phi = self.buildInternal(true)
            let psi = self.buildInternal(true)
            let content = MTMathList()
            if let phiList = phi {
                for atom in phiList.atoms {
                    content.add(atom)
                }
            }
            content.add(MTMathAtom(type: .ordinary, value: "|"))
            if let psiList = psi {
                for atom in psiList.atoms {
                    content.add(atom)
                }
            }
            inner.innerList = content
            return inner
        } else if command == "operatorname" || command == "operatorname*" {
            // \operatorname{name} creates a custom operator with proper spacing
            // \operatorname*{name} creates an operator with limits above/below
            let hasLimits = command.hasSuffix("*")

            let content = self.buildInternal(true)
            var operatorName = ""
            if let atoms = content?.atoms {
                for atom in atoms {
                    operatorName += atom.nucleus
                }
            }
            if operatorName.isEmpty {
                self.setError(.invalidCommand, message: "Missing operator name for \\operatorname")
                return nil
            }
            return MTLargeOperator(value: operatorName, limits: hasLimits)
        } else if command == "sqrt" {
            let rad = MTRadical()
            let char = self.getNextCharacter()
            if char == "[" {
                rad.degree = self.buildInternal(false, stopChar: "]")
                rad.radicand = self.buildInternal(true)
            } else {
                self.unlookCharacter()
                rad.radicand = self.buildInternal(true)
            }
            return rad
        } else if command == "left" {
            let oldInner = self.currentInnerAtom
            self.currentInnerAtom = MTInner()
            self.currentInnerAtom?.leftBoundary = self.getBoundaryAtom("left")
            if self.currentInnerAtom?.leftBoundary == nil {
                return nil
            }
            self.currentInnerAtom!.innerList = self.buildInternal(false)
            if self.currentInnerAtom?.rightBoundary == nil {
                self.setError(.missingRight, message: "Missing \\right")
                return nil
            }
            let newInner = self.currentInnerAtom
            currentInnerAtom = oldInner
            return newInner
        } else if command == "overline" {
            let over = MTOverLine()
            over.innerList = self.buildInternal(true)
            
            return over
        } else if command == "underline" {
            let under = MTUnderLine()
            under.innerList = self.buildInternal(true)
            
            return under
        } else if command == "begin" {
            if let env = self.readEnvironment() {
                // Check if this is a starred matrix environment and read optional alignment
                var alignment: MTColumnAlignment? = nil
                if env.hasSuffix("*") {
                    alignment = self.readOptionalAlignment()
                    if self.error != nil {
                        return nil
                    }
                }

                let table = self.buildTable(env: env, alignment: alignment, firstList: nil, isRow: false)
                return table
            } else {
                return nil
            }
        } else if command == "color" {
            // A color command has 2 arguments
            let mathColor = MTMathColor()
            mathColor.colorString = self.readColor()!
            mathColor.innerList = self.buildInternal(true)
            return mathColor
        } else if command == "colorbox" {
            // A color command has 2 arguments
            let mathColorbox = MTMathColorbox()
            mathColorbox.colorString = self.readColor()!
            mathColorbox.innerList = self.buildInternal(true)
            return mathColorbox
        } else {
            self.setError(.invalidCommand, message: "Invalid command \\\(command)")
            return nil
        }
    }
    
    mutating func readEnvironment() -> String? {
        if !self.expectCharacter("{") {
            // We didn't find an opening brace, so no env found.
            self.setError(.characterNotFound, message: "Missing {")
            return nil
        }

        self.skipSpaces()
        let env = self.readString()

        if !self.expectCharacter("}") {
            // We didn"t find an closing brace, so invalid format.
            self.setError(.characterNotFound, message: "Missing }")
            return nil;
        }
        return env
    }

    /// Reads optional alignment parameter for starred matrix environments: [r], [l], or [c]
    mutating func readOptionalAlignment() -> MTColumnAlignment? {
        self.skipSpaces()

        // Check if there's an opening bracket
        guard hasCharacters && string[currentCharIndex] == "[" else {
            return nil
        }

        _ = getNextCharacter()  // consume '['
        self.skipSpaces()

        guard hasCharacters else {
            self.setError(.characterNotFound, message: "Missing alignment specifier after [")
            return nil
        }

        let alignChar = getNextCharacter()
        let alignment: MTColumnAlignment?

        switch alignChar {
        case "l":
            alignment = .left
        case "c":
            alignment = .center
        case "r":
            alignment = .right
        default:
            self.setError(.invalidEnv, message: "Invalid alignment specifier: \(alignChar). Must be l, c, or r")
            return nil
        }

        self.skipSpaces()

        if !self.expectCharacter("]") {
            self.setError(.characterNotFound, message: "Missing ] after alignment specifier")
            return nil
        }

        return alignment
    }
    
    func MTAssertNotSpace(_ ch: Character) {
        assert(ch >= "\u{21}" && ch <= "\u{7E}", "Expected non-space character \(ch)")
    }
    
    mutating func buildTable(env: String?, alignment: MTColumnAlignment? = nil, firstList: MTMathList?, isRow: Bool, firstGap: MTLength? = nil) -> MTMathAtom? {
        // Save the current env till an new one gets built.
        let oldEnv = self.currentEnv
        let oldOpened = self.opened

        currentEnv = MTEnvProperties(name: env, alignment: alignment, container: opened)
        currentEnv!.rowGaps[0] = firstGap
        opened = env == nil ? .rows : .environment
        
        var currentRow = 0
        var currentCol = 0
        
        var rows = [[MTMathList]]()
        rows.append([MTMathList]())
        if firstList != nil {
            rows[currentRow].append(firstList!)
            if isRow {
                currentEnv!.numRows+=1
                currentRow+=1
                rows.append([MTMathList]())
            } else {
                currentCol+=1
            }
        }
        while !currentEnv!.ended && self.hasCharacters {
            let list = self.buildInternal(false)
            if list == nil {
                // If there is an error building the list, bail out early.
                return nil
            }
            rows[currentRow].append(list!)
            currentCol+=1
            if currentEnv!.numRows > currentRow {
                currentRow = currentEnv!.numRows
                while rows.count <= currentRow { rows.append([MTMathList]()) }
                currentCol = 0
            }
        }
        
        if !currentEnv!.ended && currentEnv!.envName != nil {
            self.setError(.missingEnd, message: "Missing \\end")
            return nil
        }
        if !currentEnv!.ended, case .until(let character) = currentEnv!.container {
            self.setError(.mismatchBraces, message: "Missing \(character) after the last row")
            return nil
        }
        
        var error:NSError? = self.error
        let table = MTMathAtomFactory.table(withEnvironment: currentEnv?.envName, alignment: currentEnv?.alignment, rows: rows, error: &error)
        if table == nil && self.error == nil {
            self.error = error
            return nil
        }
        // Some environments put delimiters around the table
        if let rows = table as? MTMathTable ?? (table as? MTInner)?.innerList?.atoms.last as? MTMathTable {
            rows.rowGaps = currentEnv!.rowGaps
        }
        self.currentEnv = oldEnv
        self.opened = oldOpened
        return table
    }
    
    mutating func getBoundaryAtom(_ delimiterType: String) -> MTMathAtom? {
        let delim = self.readDelimiter()
        if delim == nil {
            let errorMessage = "Missing delimiter for \\\(delimiterType)"
            self.setError(.missingDelimiter, message:errorMessage)
            return nil
        }
        let boundary = tables.boundary(forDelimiter: delim!)
        if boundary == nil {
            let errorMessage = "Invalid delimiter for \(delimiterType): \(delim!)"
            self.setError(.invalidDelimiter, message:errorMessage)
            return nil
        }
        return boundary
    }
    
    mutating func readDelimiter() -> String? {
        self.skipSpaces()
        while self.hasCharacters {
            let char = self.getNextCharacter()
            MTAssertNotSpace(char)
            if char == "\\" {
                let command = self.readCommand()
                if command == "|" {
                    return "||"
                }
                return command
            } else {
                return String(char)
            }
        }
        return nil
    }
    
    mutating func readCommand() -> String {
        let singleChars = "{}$#%_| ,:>;!\\"
        if self.hasCharacters {
            let char = self.getNextCharacter()
            if let _ = singleChars.firstIndex(of: char)  {
                return String(char)
            } else {
                self.unlookCharacter()
            }
        }
        return self.readString()
    }
    
    mutating func readString() -> String {
        // a string of all upper and lower case characters (and asterisks for starred environments)
        var output = ""
        while self.hasCharacters {
            let char = self.getNextCharacter()
            if char.isLowercase || char.isUppercase || char == "*" {
                output.append(char)
            } else {
                self.unlookCharacter()
                break
            }
        }
        return output
    }
}

private extension MTInner {
    /// The table, if this is what the environment `cases` gives: a brace, a space and the table.
    var casesTable: MTMathTable? {
        guard leftBoundary?.nucleus == "{", rightBoundary?.nucleus.isEmpty == true, middleDelimiters.isEmpty,
              let atoms = innerList?.atoms, atoms.count == 2, atoms[0] is MTMathSpace,
              let table = atoms[1] as? MTMathTable, table.environment == "cases" else { return nil }
        return table
    }
}
