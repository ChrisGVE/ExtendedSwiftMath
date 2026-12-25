//
//  Created by Mike Griebling on 2022-12-31.
//  Translated from an Objective-C implementation by Kostub Deshmukh.
//
//  This software may be modified and distributed under the terms of the
//  MIT license. See the THIRD-PARTY-NOTICES.md file for details.
//

import Foundation

/**
 The type of atom in a `MTMathList`.
 
 The type of the atom determines how it is rendered, and spacing between the atoms.
 */
public enum MTMathAtomType: Int, CustomStringConvertible, Comparable {
    /// A number or text in ordinary format - Ord in TeX
    case ordinary = 1
    /// A number - Does not exist in TeX
    case number
    /// A variable (i.e. text in italic format) - Does not exist in TeX
    case variable
    /// A large operator such as (sin/cos, integral etc.) - Op in TeX
    case largeOperator
    /// A binary operator - Bin in TeX
    case binaryOperator
    /// A unary operator - Does not exist in TeX.
    case unaryOperator
    /// A relation, e.g. = > < etc. - Rel in TeX
    case relation
    /// Open brackets - Open in TeX
    case open
    /// Close brackets - Close in TeX
    case close
    /// A fraction e.g 1/2 - generalized fraction node in TeX
    case fraction
    /// A radical operator e.g. sqrt(2)
    case radical
    /// Punctuation such as , - Punct in TeX
    case punctuation
    /// A placeholder square for future input. Does not exist in TeX
    case placeholder
    /// An inner atom, i.e. an embedded math list - Inner in TeX
    case inner
    /// An underlined atom - Under in TeX
    case underline
    /// An overlined atom - Over in TeX
    case overline
    /// An accented atom - Accent in TeX
    case accent
    /// An atom with an annotation set above and/or below it, e.g. \overset, \underset, \stackrel.
    case overUnder
    /// An atom whose content is struck through, e.g. \cancel, \bcancel, \xcancel.
    case cancel
    /// A zero-width overlap box, e.g. \mathllap, \mathrlap, \mathclap.
    case overlap
    /// A horizontally extensible arrow with optional over/under labels,
    /// e.g. \xrightarrow, \xleftarrow.
    case extensibleArrow
    /// Content that takes up space but is not drawn, e.g. \phantom, \hphantom, \vphantom.
    case phantom
    /// A chemical bond, i.e. \bond of the mhchem package.
    case bond

    // Atoms after this point do not support subscripts or superscripts
    
    /// A left atom - Left & Right in TeX. We don't need two since we track boundaries separately.
    case boundary = 101
    
    // Atoms after this are non-math TeX nodes that are still useful in math mode. They do not have
    // the usual structure.
    
    /// Spacing between math atoms. This denotes both glue and kern for TeX. We do not
    /// distinguish between glue and kern.
    case space = 201
    
    /// Denotes style changes during rendering.
    case style
    case color
    case textcolor
    case colorBox
    
    // Atoms after this point are not part of TeX and do not have the usual structure.
    
    /// An table atom. This atom does not exist in TeX. It is equivalent to the TeX command
    /// halign which is handled outside of the TeX math rendering engine. We bring it into our
    /// math typesetting to handle matrices and other tables.
    case table = 1001
    
    func isNotBinaryOperator() -> Bool {
        switch self {
            case .binaryOperator, .relation, .open, .punctuation, .largeOperator: return true
            default: return false
        }
    }
    
    func isScriptAllowed() -> Bool { self < .boundary }
    
    // we want string representations to be capitalized
    public var description: String {
        switch self {
            case .ordinary:       return "Ordinary"
            case .number:         return "Number"
            case .variable:       return "Variable"
            case .largeOperator:  return "Large Operator"
            case .binaryOperator: return "Binary Operator"
            case .unaryOperator:  return "Unary Operator"
            case .relation:       return "Relation"
            case .open:           return "Open"
            case .close:          return "Close"
            case .fraction:       return "Fraction"
            case .radical:        return "Radical"
            case .punctuation:    return "Punctuation"
            case .placeholder:    return "Placeholder"
            case .inner:          return "Inner"
            case .underline:      return "Underline"
            case .overline:       return "Overline"
            case .accent:         return "Accent"
            case .overUnder:      return "OverUnder"
            case .cancel:         return "Cancel"
            case .overlap:        return "Overlap"
            case .extensibleArrow: return "ExtensibleArrow"
            case .phantom:        return "Phantom"
            case .bond:           return "Bond"
            case .boundary:       return "Boundary"
            case .space:          return "Space"
            case .style:          return "Style"
            case .color:          return "Color"
            case .textcolor:      return "TextColor"
            case .colorBox:       return "Colorbox"
            case .table:          return "Table"
        }
    }
    
    // comparable support
    public static func < (lhs: MTMathAtomType, rhs: MTMathAtomType) -> Bool { lhs.rawValue < rhs.rawValue }
}

/**
 The font style of a character.

 The fontstyle of the atom determines what style the character is rendered in. This only applies to atoms
 of type kMTMathAtomVariable and kMTMathAtomNumber. None of the other atom types change their font style.
 */
public enum MTFontStyle:Int {
    /// The default latex rendering style. i.e. variables are italic and numbers are roman.
    case defaultStyle = 0,
    /// Roman font style i.e. \mathrm
    roman,
    /// Bold font style i.e. \mathbf
    bold,
    /// Caligraphic font style i.e. \mathcal
    caligraphic,
    /// Typewriter (monospace) style i.e. \mathtt
    typewriter,
    /// Italic style i.e. \mathit
    italic,
    /// San-serif font i.e. \mathss
    sansSerif,
    /// Fractur font i.e \mathfrak
    fraktur,
    /// Blackboard font i.e. \mathbb
    blackboard,
    /// Bold italic
    boldItalic
}

// MARK: - MTMathAtom

/** A `MTMathAtom` is the basic unit of a math list. Each atom represents a single character
 or mathematical operator in a list. However certain atoms can represent more complex structures
 such as fractions and radicals. Each atom has a type which determines how the atom is rendered and
 a nucleus. The nucleus contains the character(s) that need to be rendered. However the nucleus may
 be empty for certain types of atoms. An atom has an optional subscript or superscript which represents
 the subscript or superscript that is to be rendered.
 
 Certain types of atoms inherit from `MTMathAtom` and may have additional fields.
 */
public class MTMathAtom: NSObject {
    /** The type of the atom. */
    public var type = MTMathAtomType.ordinary
    /** An optional subscript. */
    public var subScript: MTMathList? {
        didSet {
            if subScript != nil && !self.isScriptAllowed() {
                subScript = nil
                NSException(name: NSExceptionName(rawValue: "Error"), reason: "Subscripts not allowed for atom of type \(self.type)").raise()
            }
        }
    }
    /** An optional superscript. */
    public var superScript: MTMathList? {
        didSet {
            if superScript != nil && !self.isScriptAllowed() {
                superScript = nil
                NSException(name: NSExceptionName(rawValue: "Error"), reason: "Superscripts not allowed for atom of type \(self.type)").raise()
            }
        }
    }
    
    /** The nucleus of the atom. */
    public var nucleus: String = ""
    
    /// The index range in the MTMathList this MTMathAtom tracks. This is used by the finalizing and preprocessing steps
    /// which fuse MTMathAtoms to track the position of the current MTMathAtom in the original list.
    public var indexRange = NSRange(location: 0, length: 0) // indexRange in list that this atom tracks:
    
    /** The font style to be used for the atom. */
    public var fontStyle: MTFontStyle = .defaultStyle
    
    /// If this atom was formed by fusion of multiple atoms, then this stores the list of atoms that were fused to create this one.
    /// This is used in the finalizing and preprocessing steps.
    var fusedAtoms = [MTMathAtom]()
    
    /// The group of atoms around this one that a line break cannot split.
    var lineGroup: MTLineGroup?
    
    init(_ atom:MTMathAtom?) {
        guard let atom = atom else { return }
        self.type = atom.type
        self.nucleus = atom.nucleus
        self.subScript = MTMathList(atom.subScript)
        self.superScript = MTMathList(atom.superScript)
        self.indexRange = atom.indexRange
        self.fontStyle = atom.fontStyle
        self.fusedAtoms = atom.fusedAtoms
        self.lineGroup = atom.lineGroup
    }
    
    public override init() { }
    
    /// Factory function to create an atom with a given type and value.
    /// - parameter type: The type of the atom to instantiate. A type that has a class of its own, such as a fraction or
    /// a table, needs that class: an atom made here has nothing but the nucleus, and is treated as an empty one.
    /// - parameter value: The value of the atoms nucleus. The value is ignored for fractions and radicals.
    public init(type:MTMathAtomType, value:String) {
        self.type = type
        self.nucleus = type == .radical ? "" : value
    }
    
    /// Returns a copy of `self`.
    public func copy() -> MTMathAtom {
        switch self.type {
            case .largeOperator:
                return (self as? MTLargeOperator).map { MTLargeOperator($0) } ?? MTLargeOperator(value: self.nucleus, limits: false)
            case .fraction:
                return MTFraction(self as? MTFraction)
            case .radical:
                return MTRadical(self as? MTRadical)
            case .style:
                return MTMathStyle(self as? MTMathStyle)
            case .inner:
                return MTInner(self as? MTInner)
            case .underline:
                return MTUnderLine(self as? MTUnderLine)
            case .overline:
                return MTOverLine(self as? MTOverLine)
            case .accent:
                return MTAccent(self as? MTAccent)
            case .overUnder:
                return MTOverUnder(self as? MTOverUnder)
            case .cancel:
                return MTCancel(self as? MTCancel)
            case .overlap:
                return MTOverlap(self as? MTOverlap)
            case .extensibleArrow:
                return MTExtensibleArrow(self as? MTExtensibleArrow)
            case .phantom:
                return MTPhantom(self as? MTPhantom)
            case .bond:
                return MTBond(self as? MTBond)
            case .space:
                return MTMathSpace(self as? MTMathSpace)
            case .color:
                return MTMathColor(self as? MTMathColor)
            case .textcolor:
                return MTMathTextColor(self as? MTMathTextColor)
            case .colorBox:
                return MTMathColorbox(self as? MTMathColorbox)
            case .table:
                return (self as? MTMathTable).map { MTMathTable($0) } ?? MTMathTable()
            default:
                return MTMathAtom(self)
        }
    }
    
    public override var description: String {
        var string = ""
        string += self.nucleus
        if self.superScript != nil {
            string += "^{\(self.superScript!.description)}"
        }
        if self.subScript != nil {
            string += "_{\(self.subScript!.description)}"
        }
        return string
    }
    
    /// Returns a finalized copy of the atom
    public var finalized: MTMathAtom {
        let finalized : MTMathAtom = self.copy()
        finalized.finalizeInPlace()
        return finalized
    }

    /// Finalizes the lists nested in this atom. `copy()` already copies them, so finalizing that one copy
    /// in place keeps the cost linear, where copying again at each level would make it quadratic.
    func finalizeInPlace() {
        self.superScript?.finalizeInPlace()
        self.subScript?.finalizeInPlace()
    }
    
    public var string:String {
        var str = self.nucleus
        if let superScript = self.superScript {
            str.append("^{\(superScript.string)}")
        }
        if let subScript = self.subScript {
            str.append("_{\(subScript.string)}")
        }
        return str
    }
    
    // Fuse the given atom with this one by combining their nucleii.
    func fuse(with atom: MTMathAtom) {
        assert(self.subScript == nil, "Cannot fuse into an atom which has a subscript: \(self)");
        assert(self.superScript == nil, "Cannot fuse into an atom which has a superscript: \(self)");
        assert(atom.type == self.type, "Only atoms of the same type can be fused. \(self), \(atom)");
        guard self.subScript == nil, self.superScript == nil, self.type == atom.type
        else { return }
        
        // Update the fused atoms list
        if self.fusedAtoms.isEmpty {
            self.fusedAtoms.append(MTMathAtom(self))
        }
        if atom.fusedAtoms.count > 0 {
            self.fusedAtoms.append(contentsOf: atom.fusedAtoms)
        } else {
            self.fusedAtoms.append(atom)
        }
        
        // Update nucleus:
        self.nucleus += atom.nucleus
        
        // Update range:
        self.indexRange.length += atom.indexRange.length
        
        // Update super/subscript:
        self.superScript = atom.superScript
        self.subScript = atom.subScript
    }
    
    /** Returns true if this atom allows scripts (sub or super). */
    func isScriptAllowed() -> Bool { self.type.isScriptAllowed() }
    
    func isNotBinaryOperator() -> Bool { self.type.isNotBinaryOperator() }

    /// The type that determines the space around the atom. Arrows with labels and `\stackrel` are relations.
    var spacingType: MTMathAtomType {
        if self.type == .extensibleArrow || (self as? MTOverUnder)?.isStackrel == true { return .relation }
        return self.type
    }
    
}

func isNotBinaryOperator(_ prevNode:MTMathAtom?) -> Bool {
    guard let prevNode = prevNode else { return true }
    return prevNode.type.isNotBinaryOperator()
}

// MARK: - MTFraction

public class MTFraction: MTMathAtom {
    public var hasRule: Bool = true
    public var leftDelimiter = ""
    public var rightDelimiter = ""
    public var numerator: MTMathList?
    public var denominator: MTMathList?

    // Continued fraction properties
    public var isContinuedFraction: Bool = false
    public var alignment: String = "c"  // "l", "r", "c" for left, right, center

    // Generalized fraction (\genfrac) properties
    /// Explicit rule thickness in points. When nil the font default is used.
    /// A value of 0 (with hasRule == false) renders with no bar.
    public var ruleThickness: CGFloat?
    /// Forced rendering style for the numerator/denominator. When nil the style
    /// is inherited from the surrounding context.
    public var forcedStyle: MTLineStyle?

    init(_ frac: MTFraction?) {
        super.init(frac)
        self.type = .fraction
        if let frac = frac {
            self.numerator = MTMathList(frac.numerator)
            self.denominator = MTMathList(frac.denominator)
            self.hasRule = frac.hasRule
            self.leftDelimiter = frac.leftDelimiter
            self.rightDelimiter = frac.rightDelimiter
            self.isContinuedFraction = frac.isContinuedFraction
            self.alignment = frac.alignment
            self.ruleThickness = frac.ruleThickness
            self.forcedStyle = frac.forcedStyle
        }
    }
    
    public init(hasRule rule:Bool = true) {
        super.init()
        self.type = .fraction
        self.hasRule = rule
    }
    
    override public var description: String {
        var string = self.hasRule ? "\\frac" : "\\atop"
        if !self.leftDelimiter.isEmpty {
            string += "[\(self.leftDelimiter)]"
        }
        if !self.rightDelimiter.isEmpty {
            string += "[\(self.rightDelimiter)]"
        }
        string += "{\(self.numerator?.description ?? "placeholder")}{\(self.denominator?.description ?? "placeholder")}"
        if self.superScript != nil {
            string += "^{\(self.superScript!.description)}"
        }
        if self.subScript != nil {
            string += "_{\(self.subScript!.description)}"
        }
        return string
    }
    
    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.numerator?.finalizeInPlace()
        self.denominator?.finalizeInPlace()
    }
    
}

// MARK: - MTRadical
/** An atom of type radical (square root). */
public class MTRadical: MTMathAtom {
    /// Denotes the term under the square root sign
    public var radicand:  MTMathList?
    
    /// Denotes the degree of the radical, i.e. the value to the top left of the radical sign
    /// This can be null if there is no degree.
    public var degree:  MTMathList?
    
    init(_ rad:MTRadical?) {
        super.init(rad)
        self.type = .radical
        self.radicand = MTMathList(rad?.radicand)
        self.degree = MTMathList(rad?.degree)
        self.nucleus = ""
    }
    
    public override init() {
        super.init()
        self.type = .radical
        self.nucleus = ""
    }
    
    override public var description: String {
        var string = "\\sqrt"
        if self.degree != nil {
            string += "[\(self.degree!.description)]"
        }
        if self.radicand != nil {
            string += "{\(self.radicand?.description ?? "placeholder")}"
        }
        if self.superScript != nil {
            string += "^{\(self.superScript!.description)}"
        }
        if self.subScript != nil {
            string += "_{\(self.subScript!.description)}"
        }
        return string
    }
    
    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.radicand?.finalizeInPlace()
        self.degree?.finalizeInPlace()
    }
}

// MARK: - MTLargeOperator
/** A `MTMathAtom` of type `kMTMathAtom.largeOperator`. */
public class MTLargeOperator: MTMathAtom {
    
    /** Indicates whether the limits (if present) should be displayed
     above and below the operator in display mode.  If limits is false
     then the limits (if present) are displayed like a regular subscript/superscript.
     */
    public var limits: Bool = false
    
    init(_ op:MTLargeOperator?) {
        super.init(op)
        self.type = .largeOperator
        self.limits = op?.limits ?? false
    }
    
    public init(value: String, limits: Bool) {
        super.init(type: .largeOperator, value: value)
        self.limits = limits
    }
}

// MARK: - MTInner
/** An inner atom. This denotes an atom which contains a math list inside it. An inner atom
 has optional boundaries. Note: Only one boundary may be present, it is not required to have
 both. */
public class MTInner: MTMathAtom {
    /// The inner math list
    public var innerList: MTMathList?
    /// The left boundary atom. This must be a node of type kMTMathAtomBoundary
    public var leftBoundary: MTMathAtom? {
        didSet {
            if let left = leftBoundary, left.type != .boundary {
                leftBoundary = nil
                NSException(name: NSExceptionName(rawValue: "Error"), reason: "Left boundary must be of type .boundary").raise()
            }
        }
    }
    /// The right boundary atom. This must be a node of type kMTMathAtomBoundary
    public var rightBoundary: MTMathAtom? {
        didSet {
            if let right = rightBoundary, right.type != .boundary {
                rightBoundary = nil
                NSException(name: NSExceptionName(rawValue: "Error"), reason: "Right boundary must be of type .boundary").raise()
            }
        }
    }

    /// Optional explicit delimiter height (in points). When set, this overrides the automatic
    /// delimiter sizing based on inner content. Used by \big, \Big, \bigg, \Bigg commands.
    public var delimiterHeight: CGFloat?

    /// Middle delimiters produced by `\middle`. Each entry records the index into
    /// `innerList.atoms` at which the delimiter appears, together with the boundary atom
    /// to render. The delimiter is stretched to the same height as the surrounding
    /// `\left`/`\right` delimiters by the typesetter.
    public var middleDelimiters: [(index: Int, delimiter: MTMathAtom)] = []

    init(_ inner:MTInner?) {
        super.init(inner)
        self.type = .inner
        self.innerList = MTMathList(inner?.innerList)
        self.leftBoundary = inner?.leftBoundary.map { MTMathAtom($0) }
        self.rightBoundary = inner?.rightBoundary.map { MTMathAtom($0) }
        self.delimiterHeight = inner?.delimiterHeight
        self.middleDelimiters = (inner?.middleDelimiters ?? []).map { ($0.index, MTMathAtom($0.delimiter)) }
    }
    
    public override init() {
        super.init()
        self.type = .inner
    }
    
    override public var description: String {
        var string = "\\inner"
        if self.leftBoundary != nil {
            string += "[\(self.leftBoundary!.nucleus)]"
        }
        string += "{\(self.innerList?.description ?? "")}"
        if self.rightBoundary != nil {
            string += "[\(self.rightBoundary!.nucleus)]"
        }
        if self.superScript != nil {
            string += "^{\(self.superScript!.description)}"
        }
        if self.subScript != nil {
            string += "_{\(self.subScript!.description)}"
        }
        return string
    }
    
    override func finalizeInPlace() {
        super.finalizeInPlace()
        guard let innerList = self.innerList else { return }
        // Finalizing joins the digits of a number, so the atoms after them change index.
        let indices = innerList.finalizeInPlace(dividedAt: self.middleDelimiters.map { $0.index })
        self.middleDelimiters = zip(indices, self.middleDelimiters).map { ($0, $1.delimiter) }
    }
}

// MARK: - MTOverLIne
/** An atom with a line over the contained math list. */
public class MTOverLine: MTMathAtom {
    public var innerList:  MTMathList?
    
    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.innerList?.finalizeInPlace()
    }
    
    init(_ over: MTOverLine?) {
        super.init(over)
        self.type = .overline
        self.innerList = MTMathList(over?.innerList)
    }
    
    public override init() {
        super.init()
        self.type = .overline
    }
}

// MARK: - MTUnderLine
/** An atom with a line under the contained math list. */
public class MTUnderLine: MTMathAtom {
    public var innerList:  MTMathList?
    
    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.innerList?.finalizeInPlace()
    }
    
    init(_ under: MTUnderLine?) {
        super.init(under)
        self.type = .underline
        self.innerList = MTMathList(under?.innerList)
    }
    
    public override init() {
        super.init()
        self.type = .underline
    }
}

// MARK: - MTAccent

public class MTAccent: MTMathAtom {
    public var innerList:  MTMathList?
    /// Indicates if this accent should use stretchy arrow behavior (for \overrightarrow, etc.)
    /// vs short accent behavior (for \vec). Only applies to arrow accents.
    public var isStretchy: Bool = false
    /// Indicates if this accent should use wide stretching behavior (for \widehat, \widetilde)
    /// vs regular fixed-size accent behavior (for \hat, \tilde).
    public var isWide: Bool = false

    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.innerList?.finalizeInPlace()
    }

    init(_ accent: MTAccent?) {
        super.init(accent)
        self.type = .accent
        self.innerList = MTMathList(accent?.innerList)
        self.isStretchy = accent?.isStretchy ?? false
        self.isWide = accent?.isWide ?? false
    }

    public init(value: String) {
        super.init()
        self.type = .accent
        self.nucleus = value
    }
}

// MARK: - MTOverUnder

/** An atom that places an annotation centered above and/or below a base expression.
 This backs the `\overset`, `\underset` and `\stackrel` commands. The annotations are
 rendered one style smaller than the base (script style). */
public class MTOverUnder: MTMathAtom {
    /// The base expression being annotated.
    public var base: MTMathList?
    /// The annotation placed above the base (nil if none).
    public var over: MTMathList?
    /// The annotation placed below the base (nil if none).
    public var under: MTMathList?
    /// When true the resulting atom is treated as a relation for inter-element spacing
    /// (used by `\stackrel`). Otherwise it is treated as ordinary.
    public var isStackrel: Bool = false

    init(_ overUnder: MTOverUnder?) {
        super.init(overUnder)
        self.type = .overUnder
        self.base = MTMathList(overUnder?.base)
        self.over = MTMathList(overUnder?.over)
        self.under = MTMathList(overUnder?.under)
        self.isStackrel = overUnder?.isStackrel ?? false
    }

    public override init() {
        super.init()
        self.type = .overUnder
    }

    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.base?.finalizeInPlace()
        self.over?.finalizeInPlace()
        self.under?.finalizeInPlace()
    }
}

// MARK: - MTCancel

/** An atom whose inner content is struck through with one or two diagonal lines.
 This backs the `\cancel` (forward diagonal), `\bcancel` (backward diagonal) and
 `\xcancel` (cross) commands. */
public class MTCancel: MTMathAtom {
    /// The direction(s) of the cancellation strike.
    public enum CancelType: Int {
        /// Bottom-left to top-right (\cancel).
        case forward
        /// Top-left to bottom-right (\bcancel).
        case backward
        /// Both diagonals forming an X (\xcancel).
        case cross
    }

    /// The content being cancelled.
    public var innerList: MTMathList?
    /// Which diagonal(s) to draw.
    public var cancelType: CancelType = .forward

    init(_ cancel: MTCancel?) {
        super.init(cancel)
        self.type = .cancel
        self.innerList = MTMathList(cancel?.innerList)
        self.cancelType = cancel?.cancelType ?? .forward
    }

    public override init() {
        super.init()
        self.type = .cancel
    }

    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.innerList?.finalizeInPlace()
    }
}

// MARK: - MTOverlap

/** An atom that renders its inner content with zero advance width, overlapping the
 surrounding material. This backs the `\mathllap` (overlap left), `\mathrlap`
 (overlap right) and `\mathclap` (overlap centered) commands. */
public class MTOverlap: MTMathAtom {
    /// How the zero-width content is positioned relative to the insertion point.
    public enum OverlapType: Int {
        /// Content extends to the left of the insertion point (\mathllap).
        case left
        /// Content extends to the right of the insertion point (\mathrlap).
        case right
        /// Content is centered on the insertion point (\mathclap).
        case center
    }

    /// The content rendered with zero advance width.
    public var innerList: MTMathList?
    /// The overlap direction.
    public var overlapType: OverlapType = .right

    init(_ overlap: MTOverlap?) {
        super.init(overlap)
        self.type = .overlap
        self.innerList = MTMathList(overlap?.innerList)
        self.overlapType = overlap?.overlapType ?? .right
    }

    public override init() {
        super.init()
        self.type = .overlap
    }

    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.innerList?.finalizeInPlace()
    }
}

// MARK: - MTPhantom

/** An atom that takes up the space of its content without drawing it. This backs the
 `\phantom`, `\hphantom` (width only) and `\vphantom` (height and depth only) commands. */
public class MTPhantom: MTMathAtom {
    /// Which dimensions of the content are kept.
    public enum PhantomType: Int {
        /// Width, height and depth (\phantom).
        case full
        /// Width only (\hphantom).
        case horizontal
        /// Height and depth only (\vphantom).
        case vertical
    }

    /// The content that is measured.
    public var innerList: MTMathList?
    /// The dimensions that are kept.
    public var phantomType: PhantomType = .full

    init(_ phantom: MTPhantom?) {
        super.init(phantom)
        self.type = .phantom
        self.innerList = MTMathList(phantom?.innerList)
        self.phantomType = phantom?.phantomType ?? .full
    }

    public override init() {
        super.init()
        self.type = .phantom
    }

    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.innerList?.finalizeInPlace()
    }
}

// MARK: - MTBond

/// A chemical bond between two elements of a formula, `\bond{...}` of the mhchem package.
/// It is spaced as an ordinary atom, unlike the operators that look the same.
public class MTBond: MTMathAtom {
    /// The kinds of bonds. The raw value is the argument of `\bond`.
    public enum BondType: String, CaseIterable {
        case single = "-"
        case double = "="
        case triple = "#"
        case dashed = "~"
        /// A dashed line above a solid one.
        case dashedSingle = "~-"
        /// A dashed line above two solid ones.
        case dashedDouble = "~--"
        /// A dashed line between two solid ones.
        case dashedMiddle = "-~-"
        case threeDots = "..."
        case fourDots = "...."
        case right = "->"
        case left = "<-"
        case less = "<"
        case greater = ">"

        /// Finds the kind for an argument of `\bond`, which has several notations for some of them.
        init?(notation: String) {
            switch notation {
            case "1":  self = .single
            case "2":  self = .double
            case "3":  self = .triple
            case "~=": self = .dashedDouble
            default:   self.init(rawValue: notation)
            }
        }
    }

    /// The kind of bond.
    public var bondType: BondType = .single

    init(_ bond: MTBond?) {
        super.init(bond)
        self.type = .bond
        self.bondType = bond?.bondType ?? .single
    }

    public init(_ bondType: BondType) {
        super.init()
        self.type = .bond
        self.bondType = bondType
    }
}

// MARK: - MTExtensibleArrow

/** A horizontally extensible arrow with optional labels above and below it.
 This backs the `\xrightarrow[under]{over}`, `\xleftarrow[under]{over}` and
 `\xleftrightarrow[under]{over}` commands. The arrow is sized to fit the wider
 of the two labels, which are rendered in script style. */
public class MTExtensibleArrow: MTMathAtom {
    /// The arrow direction.
    public enum ArrowDirection: Int {
        case right
        case left
        case leftRight
        /// An arrow to the right above an arrow to the left (\xrightleftarrows).
        case rightLeftArrows
        /// The arrow of a chemical equilibrium (\xrightleftharpoons).
        case equilibrium
        /// An equilibrium on the right side: the lower harpoon is shorter (\xrightequilibrium).
        case rightEquilibrium
        /// An equilibrium on the left side: the upper harpoon is shorter (\xleftequilibrium).
        case leftEquilibrium
    }

    /// The label placed above the arrow (nil if none).
    public var overScript: MTMathList?
    /// The label placed below the arrow (the optional `[...]` argument; nil if none).
    public var underScript: MTMathList?
    /// The arrow direction.
    public var direction: ArrowDirection = .right
    /// The arrow is at least this long, in mu units, however short its labels are.
    /// It is not part of the LaTeX that is written for the arrow.
    public var minimumLength: CGFloat = 0

    /// The Unicode arrow character for this direction.
    public var arrowCharacter: String {
        switch direction {
        case .right:     return "\u{2192}" // →
        case .left:      return "\u{2190}" // ←
        case .leftRight: return "\u{2194}" // ↔
        case .rightLeftArrows: return "\u{21C4}" // ⇄
        case .equilibrium, .rightEquilibrium, .leftEquilibrium: return "\u{21CC}" // ⇌
        }
    }

    /// The upper and lower arrow of the directions that consist of two, with their relative lengths.
    var arrowPair: (upper: String, upperLength: CGFloat, lower: String, lowerLength: CGFloat)? {
        switch direction {
        case .right, .left, .leftRight: return nil
        case .rightLeftArrows:  return ("\u{2192}", 1, "\u{2190}", 1)
        case .equilibrium:      return ("\u{21C0}", 1, "\u{21BD}", 1)
        case .rightEquilibrium: return ("\u{21C0}", 1, "\u{21BD}", 0.5)
        case .leftEquilibrium:  return ("\u{21C0}", 0.5, "\u{21BD}", 1)
        }
    }

    init(_ arrow: MTExtensibleArrow?) {
        super.init(arrow)
        self.type = .extensibleArrow
        self.overScript = MTMathList(arrow?.overScript)
        self.underScript = MTMathList(arrow?.underScript)
        self.direction = arrow?.direction ?? .right
        self.minimumLength = arrow?.minimumLength ?? 0
    }

    public override init() {
        super.init()
        self.type = .extensibleArrow
    }

    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.overScript?.finalizeInPlace()
        self.underScript?.finalizeInPlace()
    }
}

// MARK: - MTMathSpace
/** An atom representing space.
 Note: None of the usual fields of the `MTMathAtom` apply even though this
 class inherits from `MTMathAtom`. i.e. it is meaningless to have a value
 in the nucleus, subscript or superscript fields. */
public class MTMathSpace: MTMathAtom {
    /** The amount of space represented by this object in mu units. */
    public var space: CGFloat = 0
    
    /// Creates a new `MTMathSpace` with the given spacing.
    /// - parameter space: The amount of space in mu units.
    init(_ space: MTMathSpace?) {
        super.init(space)
        self.type = .space
        self.space = space?.space ?? 0
    }
    
    public init(space:CGFloat) {
        super.init()
        self.type = .space
        self.space = space
    }
}

/**
 Styling of a line of math
 */
public enum MTLineStyle:Int, Comparable {
    /// Display style
    case display
    /// Text style (inline)
    case text
    /// Script style (for sub/super scripts)
    case script
    /// Script script style (for scripts of scripts)
    case scriptOfScript
    
    public func inc() -> MTLineStyle {
        let raw = self.rawValue + 1
        if let style = MTLineStyle(rawValue: raw) { return style }
        return .display
    }
    
    public var isNotScript:Bool { self < .script }
    public static func < (lhs: MTLineStyle, rhs: MTLineStyle) -> Bool { lhs.rawValue < rhs.rawValue }
}

// MARK: - MTMathStyle
/** An atom representing a style change.
 Note: None of the usual fields of the `MTMathAtom` apply even though this
 class inherits from `MTMathAtom`. i.e. it is meaningless to have a value
 in the nucleus, subscript or superscript fields. */
public class MTMathStyle: MTMathAtom {
    public var style: MTLineStyle = .display
    /// Whether the style has no effect on an `MTStyleChoice` after it, because TeX would not use the style there.
    var isIgnoredByChoices = false
    
    init(_ style:MTMathStyle?) {
        super.init(style)
        self.type = .style
        self.style = style?.style ?? .display
        self.isIgnoredByChoices = style?.isIgnoredByChoices ?? false
    }
    
    public init(style:MTLineStyle) {
        super.init()
        self.type = .style
        self.style = style
    }
}

// MARK: - MTMathColor
/** An atom representing an color element.
 Note: None of the usual fields of the `MTMathAtom` apply even though this
 class inherits from `MTMathAtom`. i.e. it is meaningless to have a value
 in the nucleus, subscript or superscript fields. */
public class MTMathColor: MTMathAtom {
    public var colorString:String=""
    public var innerList:MTMathList?
    
    init(_ color: MTMathColor?) {
        super.init(color)
        self.type = .color
        self.colorString = color?.colorString ?? ""
        self.innerList = MTMathList(color?.innerList)
    }
    
    public override init() {
        super.init()
        self.type = .color
    }
    
    public override var string: String {
        "\\color{\(self.colorString)}{\(self.innerList?.string ?? "")}"
    }
    
    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.innerList?.finalizeInPlace()
    }
}

// MARK: - MTMathTextColor
/** An atom representing an textcolor element.
 Note: None of the usual fields of the `MTMathAtom` apply even though this
 class inherits from `MTMathAtom`. i.e. it is meaningless to have a value
 in the nucleus, subscript or superscript fields. */
public class MTMathTextColor: MTMathAtom {
    public var colorString:String=""
    public var innerList:MTMathList?

    init(_ color: MTMathTextColor?) {
        super.init(color)
        self.type = .textcolor
        self.colorString = color?.colorString ?? ""
        self.innerList = MTMathList(color?.innerList)
    }

    public override init() {
        super.init()
        self.type = .textcolor
    }

    public override var string: String {
        "\\textcolor{\(self.colorString)}{\(self.innerList?.string ?? "")}"
    }

    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.innerList?.finalizeInPlace()
    }
}

// MARK: - MTMathColorbox
/** An atom representing an colorbox element.
 Note: None of the usual fields of the `MTMathAtom` apply even though this
 class inherits from `MTMathAtom`. i.e. it is meaningless to have a value
 in the nucleus, subscript or superscript fields. */
public class MTMathColorbox: MTMathAtom {
    public var colorString=""
    public var innerList:MTMathList?
    
    init(_ cbox: MTMathColorbox?) {
        super.init(cbox)
        self.type = .colorBox
        self.colorString = cbox?.colorString ?? ""
        self.innerList = MTMathList(cbox?.innerList)
    }
    
    public override init() {
        super.init()
        self.type = .colorBox
    }
    
    public override var string: String {
        "\\colorbox{\(self.colorString)}{\(self.innerList?.string ?? "")}"
    }
    
    override func finalizeInPlace() {
        super.finalizeInPlace()
        self.innerList?.finalizeInPlace()
    }
}

/**
    Alignment for a column of MTMathTable
 */
public enum MTColumnAlignment {
    case left
    case center
    case right
}

// MARK: - MTMathTable
/** An atom representing an table element. This atom is not like other
 atoms and is not present in TeX. We use it to represent the `\halign` command
 in TeX with some simplifications. This is used for matrices, equation
 alignments and other uses of multiline environments.
 
 The cells in the table are represented as a two dimensional array of
 `MTMathList` objects. The `MTMathList`s could be empty to denote a missing
 value in the cell. Additionally an array of alignments indicates how each
 column will be aligned.
 */
public class MTMathTable: MTMathAtom {
    /// The alignment for each column (left, right, center). The default alignment
    /// for a column (if not set) is center.
    public var alignments = [MTColumnAlignment]()
    /// The cells in the table as a two dimensional array.
    public var cells = [[MTMathList]]()
    /// The name of the environment that this table denotes.
    public var environment = ""
    /// Spacing between each column in mu units.
    public var interColumnSpacing: CGFloat = 0
    /// Additional spacing between rows in jots (one jot is 0.3 times font size).
    /// If the additional spacing is 0, then normal row spacing is used are used.
    public var interRowAdditionalSpacing: CGFloat = 0
    /// The distances that are added below single rows, by the index of the row, as in `\\[2pt]`.
    public var rowGaps = [Int: MTLength]()
    
    // The cells are left as they are when a table is finalized: the typesetter finalizes each cell itself.

    public init(environment: String?) {
        super.init()
        self.type = .table
        self.environment = environment ?? ""
    }
    
    init(_ table:MTMathTable) {
        super.init(table)
        self.type = .table
        self.alignments = table.alignments
        self.interRowAdditionalSpacing = table.interRowAdditionalSpacing
        self.interColumnSpacing = table.interColumnSpacing
        self.rowGaps = table.rowGaps
        self.environment = table.environment
        var cellCopy = [[MTMathList]]()
        for row in table.cells {
            var newRow = [MTMathList]()
            for col in row {
                newRow.append(MTMathList(col)!)
            }
            cellCopy.append(newRow)
        }
        self.cells = cellCopy
    }
    
    public override init() {
        super.init()
        self.type = .table
    }
    
    /// Set the value of a given cell. The table is automatically resized to contain this cell.
    public func set(cell list: MTMathList, forRow row:Int, column:Int) {
        if self.cells.count <= row {
            for _ in self.cells.count...row {
                self.cells.append([])
            }
        }
        let rows = self.cells[row].count
        if rows <= column {
            for _ in rows...column {
                self.cells[row].append(MTMathList())
            }
        }
        self.cells[row][column] = list
    }
    
    /// Set the alignment of a particular column. The table is automatically resized to
    /// contain this column and any new columns added have their alignment set to center.
    public func set(alignment: MTColumnAlignment, forColumn col: Int) {
        if self.alignments.count <= col {
            for _ in self.alignments.count...col {
                self.alignments.append(MTColumnAlignment.center)
            }
        }
        
        self.alignments[col] = alignment
    }
    
    /// Gets the alignment for a given column. If the alignment is not specified it defaults
    /// to center.
    public func get(alignmentForColumn col: Int) -> MTColumnAlignment {
        if self.alignments.count <= col {
            return MTColumnAlignment.center
        } else {
            return self.alignments[col]
        }
    }
    
    public var numColumns: Int {
        var numberOfCols = 0
        for row in self.cells {
            numberOfCols = max(numberOfCols, row.count)
        }
        return numberOfCols
    }
    
    public var numRows: Int { self.cells.count }
}

// MARK: - MTMathList

extension MTMathList {
    public override var description: String { MTStackGuard.run { self.atoms.description } }
    /// converts the MTMathList to a string form. Note: This is not the LaTeX form.
    public var string: String { self.description }
}

/** A representation of a list of math objects.

    This list can be constructed directly or built with
    the help of the MTMathListBuilder. It is not required that the mathematics represented make sense
    (i.e. this can represent something like "x 2 = +". This list can be used for display using MTLine
    or can be a list of tokens to be used by a parser after finalizedMathList is called.
 
    Note: This class is for **advanced** usage only.
 */
public class MTMathList : NSObject {
    
    public init?(_ list:MTMathList?) {
        guard let list = list else { return nil }
        self.atoms = MTStackGuard.run { list.atoms.map { $0.copy() } }
    }

    deinit {
        // Releasing nested lists recurses as well, on whichever thread drops the last reference.
        guard !self.atoms.isEmpty, MTStackGuard.isStackLow else { return }
        var released = self.atoms
        self.atoms = []
        MTStackGuard.run { released.removeAll() }
    }

    /// A list of MathAtoms
    public var atoms = [MTMathAtom]()
    
    /// Create a new math list as a final expression and update atoms
    /// by combining like atoms that occur together and converting unary operators to binary operators.
    /// This function does not modify the current MTMathList
    public var finalized: MTMathList {
        let finalizedList = MTMathList(self)!
        finalizedList.finalizeInPlace()
        return finalizedList
    }

    /// Finalizes this list and everything nested in it. Only for a list that nothing else refers to.
    func finalizeInPlace() { _ = self.finalizeInPlace(dividedAt: []) }

    /// The same for a list which `\middle` delimiters divide at the given atom indices. Atoms on
    /// either side of a delimiter are not neighbours. Returns the indices in the finalized list.
    func finalizeInPlace(dividedAt indices: [Int]) -> [Int] {
        MTStackGuard.run { self.finalizeAtoms(dividedAt: indices) }
    }

    private func finalizeAtoms(dividedAt indices: [Int]) -> [Int] {
        let finalizedList = MTMathList()
        let zeroRange = NSMakeRange(0, 0)

        var newIndices = indices
        var prevNode: MTMathAtom? = nil
        // The last atom that has a spacing. A space or a style between two atoms does not change what they are.
        var prevSpaced: MTMathAtom? = nil
        for (position, newNode) in self.atoms.enumerated() {
            newNode.finalizeInPlace()
            let isDivided = indices.contains(position)
            if isDivided {
                for i in indices.indices where indices[i] == position {
                    newIndices[i] = finalizedList.atoms.count
                }
                if prevSpaced?.type == .binaryOperator {
                    prevSpaced!.type = .unaryOperator
                }
            }

            if NSEqualRanges(zeroRange, newNode.indexRange) {
                let index = prevNode == nil ? 0 : prevNode!.indexRange.location + prevNode!.indexRange.length
                newNode.indexRange = NSMakeRange(index, 1)
            }
            
            switch newNode.spacingType {
            case .binaryOperator:
                if isDivided || prevSpaced?.spacingType.isNotBinaryOperator() ?? true {
                    newNode.type = .unaryOperator
                }
            case .relation, .punctuation, .close:
                if prevSpaced?.type == .binaryOperator {
                    prevSpaced!.type = .unaryOperator
                }
            case .number:
                if !isDivided && prevNode != nil && prevNode!.type == .number && prevNode!.subScript == nil && prevNode!.superScript == nil
                    && prevNode!.lineGroup === newNode.lineGroup && prevNode!.fontStyle == newNode.fontStyle {
                    prevNode!.fuse(with: newNode)
                    continue // skip the current node, we are done here.
                }
            default: break
            }
            finalizedList.add(newNode)
            prevNode = newNode
            if newNode.type != .space && newNode.type != .style { prevSpaced = newNode }
        }
        if prevSpaced?.type == .binaryOperator {
            prevSpaced!.type = .unaryOperator
        }
        for i in indices.indices where indices[i] >= self.atoms.count {
            newIndices[i] = finalizedList.atoms.count
        }
        self.atoms = finalizedList.atoms
        return newIndices
    }
    
    public init(atoms: [MTMathAtom]) {
        self.atoms.append(contentsOf: atoms)
    }
    
    public init(atom: MTMathAtom) {
        self.atoms.append(atom)
    }
    
    public override init() { super.init() }
    
    func NSParamException(_ param:Any?) {
        if param == nil {
            NSException(name: NSExceptionName(rawValue: "Error"), reason: "Parameter cannot be nil").raise()
        }
    }
    
    func NSIndexException(_ array:[Any], index: Int) {
        guard !array.indices.contains(index) else { return }
        NSException(name: NSExceptionName(rawValue: "Error"), reason: "Index \(index) out of bounds").raise()
    }
    
    /// Add an atom to the end of the list.
    /// - parameter atom: The atom to be inserted. This cannot be `nil` and cannot have the type `kMTMathAtomBoundary`.
    /// - throws NSException if the atom is of type `kMTMathAtomBoundary`
    public func add(_ atom: MTMathAtom?) {
        guard let atom = atom else { return }
        if self.isAtomAllowed(atom) {
            self.atoms.append(atom)
        } else {
            NSException(name: NSExceptionName(rawValue: "Error"), reason: "Cannot add atom of type \(atom.type.rawValue) into mathlist").raise()
        }
    }
    
    /// Inserts an atom at the given index. If index is already occupied, the objects at index and beyond are
    /// shifted by adding 1 to their indices to make room. An insert to an `index` greater than the number of atoms
    /// is ignored.  Insertions of nil atoms is ignored.
    /// - parameter atom: The atom to be inserted. This cannot be `nil` and cannot have the type `kMTMathAtom.boundary`.
    /// - parameter index: The index where the atom is to be inserted. The index should be less than or equal to the
    ///  number of elements in the math list.
    /// - throws NSException if the atom is of type kMTMathAtomBoundary
    public func insert(_ atom: MTMathAtom?, at index: Int) {
        // NSParamException(atom)
        guard let atom = atom else { return }
        guard self.atoms.indices.contains(index) || index == self.atoms.endIndex else { return }
        // guard self.atoms.endIndex >= index else { NSIndexException(); return }
        if self.isAtomAllowed(atom) {
            // NSIndexException(self.atoms, index: index)
            self.atoms.insert(atom, at: index)
        } else {
            NSException(name: NSExceptionName(rawValue: "Error"), reason: "Cannot add atom of type \(atom.type.rawValue) into mathlist").raise()
        }
    }
    
    /// Append the given list to the end of the current list.
    /// - parameter list: The list to append.
    public func append(_ list: MTMathList?) {
        guard let list = list else { return }
        self.atoms += list.atoms
    }
    
    /** Removes the last atom from the math list. If there are no atoms in the list this does nothing. */
    public func removeLastAtom() {
        if !self.atoms.isEmpty {
            self.atoms.removeLast()
        }
    }
    
    /// Removes the atom at the given index.
    /// - parameter index: The index at which to remove the atom. Must be less than the number of atoms
    /// in the list.
    public func removeAtom(at index: Int) {
        NSIndexException(self.atoms, index:index)
        self.atoms.remove(at: index)
    }
    
    /** Removes all the atoms within the given range. */
    public func removeAtoms(in range: ClosedRange<Int>) {
        NSIndexException(self.atoms, index: range.lowerBound)
        NSIndexException(self.atoms, index: range.upperBound)
        self.atoms.removeSubrange(range)
    }
    
    func isAtomAllowed(_ atom: MTMathAtom?) -> Bool { atom?.type != .boundary }
}
