//
//  MTLineGroup.swift
//  ExtendedSwiftMath
//
//  Parts of a formula that a line break cannot split.
//

import Foundation

/// Marks neighboring atoms that stay on one line, such as those of a quantity.
///
/// Atoms belong together if they refer to the same object. It has no content, and unlike an `MTInner` around the atoms
/// it changes neither the space between them nor their scripts. `MTTypesetter` starts a new line in front of the atoms if
/// they do not fit on the current one.
final class MTLineGroup {}

extension Array where Element == MTMathAtom {

    /// Puts all atoms into the group.
    func setLineGroup(_ group: MTLineGroup?) {
        for atom in self { atom.lineGroup = group }
    }
}

extension MTMathAtom {

    /// Whether the atom only sets a space or a style, or is empty. None of them has to start a line.
    var isInvisible: Bool {
        type == .space || type == .style || type == .ordinary && nucleus.isEmpty && superScript == nil && subScript == nil
    }
}
