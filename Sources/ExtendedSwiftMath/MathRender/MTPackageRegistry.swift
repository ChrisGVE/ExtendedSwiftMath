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
public enum MTPackageRegistry {

    /// The packages that are loaded from the start.
    public static let defaultPackages: [MTPackage] = [.amssymb, .physics, .braket, .bropd, .mhchem]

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

    private(set) var symbols = MTMathAtomFactory.baseLatexSymbols
    private(set) var aliases = MTMathAtomFactory.aliases
    private(set) var accents = MTMathAtomFactory.accents
    private(set) var delimiters = MTMathAtomFactory.delimiters
    private(set) var commands = [String: MTPackage.Command]()

    // The names for writing LaTeX, by the character
    private(set) var symbolNames = [String: String]()
    private(set) var accentNames = [String: String]()
    private(set) var delimiterNames = [String: String]()

    init(packages: [MTPackage], added: AddedSymbols) {
        for package in packages {
            define(package.symbols, in: \.symbols)
            define(package.aliases, in: \.aliases)
            define(package.accents, in: \.accents)
            define(package.commands, in: \.commands)
            delimiters.merge(package.delimiters) { $1 }
        }
        define(added.atoms, in: \.symbols)

        symbolNames = Self.shortestNames(symbols.lazy.map { (name: $0.key, value: $0.value.nucleus) })
        symbolNames.merge(added.names) { $1 }
        accentNames = Self.shortestNames(accents.lazy.map { (name: $0.key, value: $0.value) })
        delimiterNames = Self.shortestNames(delimiters.lazy.map { (name: $0.key, value: $0.value) })
    }

    /// Whether the command is a symbol or an accent.
    func definesAtom(_ name: String) -> Bool { symbols[name] != nil || accents[name] != nil }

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
