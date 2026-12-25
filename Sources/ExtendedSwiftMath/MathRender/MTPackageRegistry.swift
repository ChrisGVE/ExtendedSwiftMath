//
//  MTPackageRegistry.swift
//  ExtendedSwiftMath
//
//  The loaded packages, and what each command means with them.
//

import Foundation

/// The packages whose commands can be used in formulas.
///
/// When several packages define a command, the one loaded last wins. It also wins over the commands of the library, but
/// not over a symbol that was added with `MTMathAtomFactory.add(latexSymbol:value:)`. Commands that belong to the
/// structure of a formula cannot be replaced: `\left`, `\middle`, `\right`, `\over` and its relatives, `\\`, `\cr`,
/// `\end`, `\limits` and `\nolimits`.
///
/// A change applies to the formulas parsed after it, on all threads. Load packages before showing the first formula.
/// Formulas that are parsed already keep their atoms. `mathListToString(_:)` writes them with the commands that are
/// known at that moment, and leaves out the accents and delimiters of packages that are no longer loaded.
public enum MTPackageRegistry {

    /// The packages that are loaded from the start.
    public static let defaultPackages: [MTPackage] = [.amssymb, .physics, .braket, .bropd, .mhchem, .siunitx]

    /// The loaded packages, in the order in which they were loaded. If it is set, dependencies are added.
    public static var loadedPackages: [MTPackage] {
        get { locked { packages } }
        set { change { packages = newValue.reduce(into: []) { insert($1, into: &$0) } } }
    }

    /// Loads packages and those they depend on. Loading one again makes it the last one, so that it wins over the others.
    public static func load(_ newPackages: MTPackage...) {
        change { newPackages.forEach { insert($0, into: &packages) } }
    }

    /// Unloads a package and those that depend on it. Definitions that it had replaced apply again.
    public static func unload(_ package: MTPackage) {
        change {
            var removed = [package.name]
            while let name = removed.popLast() {
                packages.removeAll { $0.name == name }
                removed += packages.filter { $0.dependencies.contains { $0.name == name } }.map { $0.name }
            }
        }
    }

    public static func isLoaded(_ package: MTPackage) -> Bool {
        loadedPackages.contains { $0.name == package.name }
    }

    // MARK: - State

    /// Guards the variables below.
    private static let lock = NSLock()
    private static var packages = defaultPackages
    private static var addedSymbols = MTCommandTables.AddedSymbols()
    /// Built when they are needed after a change.
    private static var currentTables: MTCommandTables?

    /// What each command means at the moment.
    static var tables: MTCommandTables {
        locked {
            if let tables = currentTables { return tables }
            let tables = MTCommandTables(packages: packages, added: addedSymbols)
            currentTables = tables
            return tables
        }
    }

    static func add(symbol name: String, value: MTMathAtom) {
        change {
            addedSymbols.atoms[name] = value
            addedSymbols.names[value.nucleus] = name
        }
    }

    private static func locked<Result>(_ body: () -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private static func change(_ body: () -> Void) {
        locked {
            body()
            currentTables = nil
        }
    }

    private static func insert(_ package: MTPackage, into packages: inout [MTPackage]) {
        for dependency in package.dependencies where !packages.contains(where: { $0.name == dependency.name }) {
            insert(dependency, into: &packages)
        }
        packages.removeAll { $0.name == package.name }
        packages.append(package)
    }
}

/// The definitions of the library, the loaded packages and the app, merged. A name that a package or the app defines is
/// in only one of `symbols`, `aliases`, `accents` and `commands`.
struct MTCommandTables {

    /// The symbols added by the app.
    struct AddedSymbols {
        var atoms = [String: MTMathAtom]()
        /// The name added last for each nucleus.
        var names = [String: String]()
    }

    /// What the library knows without packages. Its own code looks up atoms here, so that it does not depend on what
    /// a package or the app has made of their names.
    static let base = MTCommandTables(packages: [], added: AddedSymbols())

    private(set) var symbols = MTMathAtomFactory.baseLatexSymbols
    /// The symbol or command that each alias stands for, which is never another alias.
    private(set) var aliases = MTMathAtomFactory.aliases
    private(set) var accents = MTMathAtomFactory.accents
    private(set) var delimiters = MTMathAtomFactory.delimiters
    private(set) var commands = [String: MTPackage.Command]()

    // The names for writing LaTeX, by the character
    private(set) var symbolNames = [String: String]()
    private(set) var accentNames = [String: String]()
    private(set) var delimiterNames = [String: String]()

    init(packages: [MTPackage], added: AddedSymbols) {
        let library = self
        // The usable aliases of each package. Those that close a circle are left out below.
        var packageAliases = packages.map { package in
            package.aliases.filter { package.accents[$0.key] == nil && package.commands[$0.key] == nil }
        }
        while true {
            // An accent or delimiter that a package has replaced is still written with its name in the library.
            nameAccentsAndDelimiters()
            for (package, aliases) in zip(packages, packageAliases) {
                define(package.symbols, in: \.symbols)
                define(package.accents, in: \.accents)
                define(package.commands, in: \.commands)
                define(aliases, in: \.aliases)
                delimiters.merge(package.delimiters) { $1 }
            }
            define(added.atoms, in: \.symbols)

            // Now it is known what each name means. An alias of the package loaded last gives way first. That brings
            // back what the name meant before, so start again. Sorted, to get the same result always.
            let circle = aliases.keys.filter { Self.isInCircle($0, of: aliases) }.sorted()
            guard let index = packageAliases.lastIndex(where: { aliases in circle.contains { aliases[$0] != nil } }),
                  let name = circle.first(where: { packageAliases[index][$0] != nil }) else { break }
            packageAliases[index][name] = nil
            self = library
        }
        aliases = aliases.mapValues { resolved($0) }

        symbolNames = Self.shortestNames(symbols.lazy.map { (name: $0.key, value: $0.value.nucleus) })
        symbolNames.merge(added.names) { $1 }
        nameAccentsAndDelimiters()
    }

    // MARK: Lookups

    /// Whether the command is a symbol or an accent.
    func definesAtom(_ name: String) -> Bool { symbols[name] != nil || accents[name] != nil }

    /// A new atom for a symbol or an alias of one.
    func atom(forSymbol name: String) -> MTMathAtom? { symbols[aliases[name] ?? name]?.copy() }

    /// A new accent without content.
    func accent(withName name: String) -> MTAccent? {
        guard let value = accents[name] else { return nil }
        let accent = MTAccent(value: value)
        // Mark stretchy arrow accents (\overleftarrow, \overrightarrow, \overleftrightarrow)
        // These should stretch to match content width
        // \vec is NOT stretchy - it should use a small fixed-size arrow
        let stretchyAccents: Set<String> = ["overleftarrow", "overrightarrow", "overleftrightarrow"]
        accent.isStretchy = stretchyAccents.contains(name)

        // Mark wide accents (\widehat, \widetilde, \widecheck)
        // These should stretch horizontally to cover content width
        // \hat, \tilde, \check are NOT wide - they use fixed-size accents
        let wideAccents: Set<String> = ["widehat", "widetilde", "widecheck"]
        accent.isWide = wideAccents.contains(name)

        return accent
    }

    /// The shortest name of an accent with this character that is as wide as the given one.
    func name(of accent: MTAccent) -> String? {
        let names = accents.keys.filter { accents[$0] == accent.nucleus && self.accent(withName: $0)?.isWide == accent.isWide }
        return names.min { ($0.count, $0) < ($1.count, $1) }
    }

    /// A new boundary atom.
    func boundary(forDelimiter name: String) -> MTMathAtom? {
        delimiters[name].map { MTMathAtom(type: .boundary, value: $0) }
    }

    // MARK: Building

    /// The end of a chain of aliases. `init` leaves out aliases that would close a circle, so there is one.
    private func resolved(_ name: String) -> String {
        var name = name
        while let target = aliases[name] { name = target }
        return name
    }

    /// Whether following the aliases from a name leads back to it.
    private static func isInCircle(_ name: String, of aliases: [String: String]) -> Bool {
        var visited = Set<String>()
        var current = aliases[name]
        while let step = current, step != name, visited.insert(step).inserted { current = aliases[step] }
        return current == name
    }

    private mutating func nameAccentsAndDelimiters() {
        accentNames.merge(Self.shortestNames(accents.lazy.map { (name: $0.key, value: $0.value) })) { $1 }
        delimiterNames.merge(Self.shortestNames(delimiters.lazy.map { (name: $0.key, value: $0.value) })) { $1 }
    }

    /// Adds definitions to a table and removes what their names meant before.
    private mutating func define<Value>(_ definitions: [String: Value], in table: WritableKeyPath<Self, [String: Value]>) {
        for (name, value) in definitions {
            symbols[name] = nil
            aliases[name] = nil
            accents[name] = nil
            commands[name] = nil
            self[keyPath: table][name] = value
        }
    }

    /// The shortest name of each value, and the alphabetically first of those with the same length.
    private static func shortestNames<Pairs: Sequence>(_ pairs: Pairs) -> [String: String]
    where Pairs.Element == (name: String, value: String) {
        var names = [String: String]()
        for (name, value) in pairs {
            if let other = names[value], (other.count, other) < (name.count, name) { continue }
            names[value] = name
        }
        return names
    }
}
