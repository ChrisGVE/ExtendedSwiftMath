//
//  MTPackage.swift
//  ExtendedSwiftMath
//
//  A set of LaTeX commands that can be loaded and unloaded.
//

import Foundation

/// A set of symbols and commands, like a LaTeX package.
///
/// The packages of the library are constants, such as `MTPackage.physics`, and are all loaded from the start.
/// An app can define its own and load it with `MTPackageRegistry.load(_:)`:
///
///     let sets = MTPackage(
///         name: "sets",
///         symbols: ["R": MTMathAtom(type: .ordinary, value: "ℝ")],
///         commands: ["set": .atom { builder, command in
///             guard let content = builder.requiredArgument(of: command) else { return nil }
///             let set = MTInner()
///             set.leftBoundary = MTMathAtomFactory.boundary(forDelimiter: "{")
///             set.rightBoundary = MTMathAtomFactory.boundary(forDelimiter: "}")
///             set.innerList = content
///             return set
///         }])
///
/// All names are without the backslash. A name consists of letters, and can have an asterisk at the end.
public struct MTPackage: @unchecked Sendable { // The atoms are only read: each use gets a copy.

    /// Parses a command of a package. It is called when the name of the command has been read, and reads the arguments
    /// from the builder. The second parameter is the name, so that one closure can serve several commands.
    /// To report an error, it calls `setError(_:)` of the builder and returns nil. It can run on any thread.
    public enum Command: Sendable {
        /// A command that gives one atom. The atom gets the current font style, unless it has one of its own.
        case atom(@Sendable (inout MTMathListBuilder, String) -> MTMathAtom?)
        /// A command that gives several atoms, so that a line can break between them. They keep their own font styles,
        /// and a script after the command belongs to the last one.
        case list(@Sendable (inout MTMathListBuilder, String) -> MTMathList?)

        /// The same command, but its closure can return the same atoms every time.
        fileprivate var copyingResult: Command {
            switch self {
            case .atom(let build): return .atom { build(&$0, $1)?.copy() }
            case .list(let build): return .list { MTMathList(build(&$0, $1)) }
            }
        }
    }

    /// The name identifies the package: there is only one loaded package of each name.
    public let name: String
    /// The packages that are loaded before this one.
    public let dependencies: [MTPackage]
    /// Commands without arguments that stand for one atom. Each use gets a copy of the atom, in the current font style
    /// unless the atom has one of its own.
    public let symbols: [String: MTMathAtom]
    /// Other names for symbols and commands. An alias that leads back to itself has no effect.
    public let aliases: [String: String]
    /// The combining character of each accent.
    public let accents: [String: String]
    /// The character of each delimiter that can follow `\left`, `\right`, `\middle` and `\big`. To use the name without
    /// one of them too, define it as a symbol as well.
    public let delimiters: [String: String]
    /// Commands that have arguments, or that give more than one atom.
    public let commands: [String: Command]

    public init(name: String, dependencies: [MTPackage] = [], symbols: [String: MTMathAtom] = [:],
                aliases: [String: String] = [:], accents: [String: String] = [:], delimiters: [String: String] = [:],
                commands: [String: Command] = [:]) {
        self.name = name
        self.dependencies = dependencies
        self.symbols = symbols
        self.aliases = aliases
        self.accents = accents
        self.delimiters = delimiters
        self.commands = commands.mapValues { $0.copyingResult }
    }

    /// A package of the library. Its commands always return new atoms. Copying those would make the time for nested
    /// commands quadratic.
    init(builtIn name: String, symbols: [String: MTMathAtom] = [:], aliases: [String: String] = [:],
         commands: [String: Command] = [:]) {
        self.name = name
        self.dependencies = []
        self.symbols = symbols
        self.aliases = aliases
        self.accents = [:]
        self.delimiters = [:]
        self.commands = commands
    }
}
