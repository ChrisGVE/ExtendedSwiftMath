import XCTest
import ExtendedSwiftMath  // not @testable, because an app can use only what is public

/// The example of the README, "Packages".
final class PackageExampleTests: XCTestCase {

    func testPackageOfAnApp() throws {
        let sets = MTPackage(
            name: "sets",
            symbols: ["R": MTMathAtom(type: .ordinary, value: "ℝ")],
            aliases: ["Reals": "R"],
            commands: ["set": .atom { builder, command in
                guard let content = builder.requiredArgument(of: command) else { return nil }
                let set = MTInner()
                set.leftBoundary = MTMathAtomFactory.boundary(forDelimiter: "{")
                set.rightBoundary = MTMathAtomFactory.boundary(forDelimiter: "}")
                set.innerList = content
                return set
            }])
        defer { MTPackageRegistry.loadedPackages = MTPackageRegistry.defaultPackages }

        MTPackageRegistry.load(sets)
        let list = MTMathListBuilder.build(fromString: #"\set{x \in \Reals}"#)
        XCTAssertEqual(MTMathListBuilder.mathListToString(list), #"\left\{ x\in \R \right\} "#)

        MTPackageRegistry.loadedPackages = [.amssymb, sets]
        XCTAssertTrue(MTPackageRegistry.isLoaded(sets))
        XCTAssertFalse(MTPackageRegistry.isLoaded(.physics))
    }
}
