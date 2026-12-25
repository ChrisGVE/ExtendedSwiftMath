//
//  MTStyleChoice.swift
//  ExtendedSwiftMath
//
//  Parts of a formula that depend on the style around them.
//

import Foundation

/// Atoms with one form for display style and another one for the smaller styles, as with `\mathchoice` in TeX.
///
/// The style is only known at the end, because something like `\over` can follow. Until then this atom stands in the list,
/// and `MTMathListBuilder.build()` replaces it.
final class MTStyleChoice: MTMathAtom {

    private let display: [MTMathAtom]
    private let inline: [MTMathAtom]

    init(display: [MTMathAtom], inline: [MTMathAtom]) {
        self.display = display
        self.inline = inline
        super.init(type: .ordinary, value: "")
    }

    /// The group is a property of the atoms in both forms, because it can end inside them.
    override var lineGroup: MTLineGroup? {
        get { display.last?.lineGroup }
        set {
            display.setLineGroup(newValue)
            inline.setLineGroup(newValue)
        }
    }

    override func copy() -> MTMathAtom {
        let copy = MTStyleChoice(display: display.map { $0.copy() }, inline: inline.map { $0.copy() })
        copy.fontStyle = fontStyle
        copy.superScript = MTMathList(superScript)
        copy.subScript = MTMathList(subScript)
        return copy
    }

    /// New atoms in the form for display style.
    var displayForm: [MTMathAtom] {
        let copy: MTMathAtom = self.copy()
        return (copy as! MTStyleChoice).atoms(isDisplay: true)
    }

    /// The atoms for a style. The scripts that followed go to the last one, as if it had been there from the start.
    fileprivate func atoms(isDisplay: Bool) -> [MTMathAtom] {
        var atoms = isDisplay ? display : inline
        for script in [\MTMathAtom.superScript, \MTMathAtom.subScript] {
            guard let content = self[keyPath: script] else { continue }
            if atoms.last?.isScriptAllowed() != true || atoms.last?[keyPath: script] != nil {
                let empty = MTMathAtom(type: .ordinary, value: "")
                empty.lineGroup = atoms.last?.lineGroup
                atoms.append(empty)
            }
            atoms.last![keyPath: script] = content
        }
        return atoms
    }
}

/// Whether a formula contains choices. The builders of its parts share this object with that of the whole formula.
final class MTStyleChoices {
    var exist = false
}

extension MTMathList {

    /// Replaces the choices whose style is known, following the rules of TeX. `isDisplay` is nil if the style at the
    /// start of the list is not known yet. Returns the new index of each atom, and at the end that of the list.
    @discardableResult
    func resolveChoices(isDisplay: Bool?) -> [Int] {
        MTStackGuard.run {
            var isDisplay = isDisplay
            var resolved = [MTMathAtom](), indices = [Int]()
            for atom in atoms {
                indices.append(resolved.count)
                if let style = atom as? MTMathStyle, !style.isIgnoredByChoices { isDisplay = style.style == .display }
                atom.resolveNestedChoices(isDisplay: isDisplay)
                if let choice = atom as? MTStyleChoice, let isDisplay = isDisplay {
                    resolved += choice.atoms(isDisplay: isDisplay)
                } else {
                    resolved.append(atom)
                }
            }
            indices.append(resolved.count)
            atoms = resolved
            return indices
        }
    }

    /// Ends the group of braces that this list was. Its styles do not apply to what follows, although its atoms become a
    /// part of the list around it.
    func endStyles(resolvingChoices: Bool) {
        let styles = atoms.compactMap { $0 as? MTMathStyle }.filter { !$0.isIgnoredByChoices }
        if styles.isEmpty { return }
        if resolvingChoices { self.resolveChoices(isDisplay: nil) }
        for style in styles { style.isIgnoredByChoices = true }
    }
}

extension MTMathAtom {

    /// Resolves the choices in the lists of this atom, which has the given style.
    fileprivate func resolveNestedChoices(isDisplay: Bool?) {
        var same = [MTMathList?](), smaller = [superScript, subScript]
        switch self {
        case let atom as MTFraction: smaller += [atom.numerator, atom.denominator]
        case let atom as MTExtensibleArrow: smaller += [atom.overScript, atom.underScript]
        case let atom as MTRadical:
            same = [atom.radicand]
            smaller.append(atom.degree)
        case let atom as MTOverUnder:
            same = [atom.base]
            smaller += [atom.over, atom.under]
        case let atom as MTInner:
            guard let indices = atom.innerList?.resolveChoices(isDisplay: isDisplay) else { break }
            atom.middleDelimiters = atom.middleDelimiters.map { (indices[min($0.index, indices.count - 1)], $0.delimiter) }
        case let atom as MTMathTable:
            // The cells of an environment start in display style, and those of a matrix contain their own style
            for cell in atom.cells.joined() { cell.resolveChoices(isDisplay: atom.environment.isEmpty ? isDisplay : true) }
        case let atom as MTOverLine: same = [atom.innerList]
        case let atom as MTUnderLine: same = [atom.innerList]
        case let atom as MTAccent: same = [atom.innerList]
        case let atom as MTCancel: same = [atom.innerList]
        case let atom as MTOverlap: same = [atom.innerList]
        case let atom as MTPhantom: same = [atom.innerList]
        case let atom as MTMathColor: same = [atom.innerList]
        case let atom as MTMathTextColor: same = [atom.innerList]
        case let atom as MTMathColorbox: same = [atom.innerList]
        default: break
        }
        for list in same { list?.resolveChoices(isDisplay: isDisplay) }
        for list in smaller { list?.resolveChoices(isDisplay: false) }
    }
}
