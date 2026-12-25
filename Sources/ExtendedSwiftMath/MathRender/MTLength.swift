//
//  MTLength.swift
//  ExtendedSwiftMath
//
//  A length with its unit.
//

import Foundation

/// A length as it is written in LaTeX, such as `2pt` or `-0.5em`.
public struct MTLength: Equatable, CustomStringConvertible {
    public let value: CGFloat
    /// One of the units of TeX: pt, bp, pc, in, cm, mm, em, ex or mu.
    public let unit: String

    /// The size of the units that do not depend on the font.
    private static let sizes: [String: CGFloat] = [
        "pt": 1, "bp": 72.27 / 72, "pc": 12, "in": 72.27, "cm": 72.27 / 2.54, "mm": 72.27 / 25.4,
    ]

    /// Returns nil if the string is not a number with a unit.
    public init?(_ string: String) {
        let string = string.filter { $0 != " " }
        let unit = String(string.suffix(2)), number = string.dropLast(2)
        guard Self.sizes[unit] != nil || ["em", "ex", "mu"].contains(unit),
              number.allSatisfy({ "+-.0123456789".contains($0) }), let value = Double(number) else { return nil }
        self.value = CGFloat(value)
        self.unit = unit
    }

    /// The length in points for a font with these sizes.
    public func points(em: CGFloat, ex: CGFloat) -> CGFloat {
        switch unit {
        case "em": return value * em
        case "mu": return value * em / 18
        case "ex": return value * ex
        default: return value * Self.sizes[unit]!
        }
    }

    public var description: String {
        let number = Double(value)
        return (number == number.rounded() && abs(number) < 1e9 ? String(format: "%.0f", number) : "\(number)") + unit
    }
}
