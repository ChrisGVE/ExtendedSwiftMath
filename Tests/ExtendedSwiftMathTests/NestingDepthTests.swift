import XCTest
@testable import ExtendedSwiftMath

/// Deeply nested formulas must not overflow the stack, whichever thread they are processed on.
/// Before `MTStackGuard`, about 35 levels crashed a debug build on a thread with the default 512 KB stack.
final class NestingDepthTests: XCTestCase {

    private static let constructs: [(name: String, open: String, close: String)] = [
        ("fraction", "\\frac{1}{", "}"),
        ("radical", "\\sqrt{", "}"),
        ("left/right", "\\left(", "\\right)"),
        ("superscript", "x^{", "}"),
        ("subscript", "x_{", "}"),
        ("accent", "\\hat{", "}"),
        ("overline", "\\overline{", "}"),
        ("overset", "\\overset{a}{", "}"),
        ("cancel", "\\cancel{", "}"),
        ("color", "\\color{#ff0000}{", "}"),
        ("matrix", "\\begin{matrix}", "\\end{matrix}"),
        ("braces", "{", "}"),
    ]

    private func nested(_ construct: (name: String, open: String, close: String), depth: Int) -> String {
        String(repeating: construct.open, count: depth) + "x" + String(repeating: construct.close, count: depth)
    }

    /// Runs `body` on a thread with the given stack size and waits for it. Everything `body` creates is
    /// also released on that thread.
    private func onThread(stackSize: Int, _ body: @escaping () -> Void) {
        let done = DispatchSemaphore(value: 0)
        let thread = Thread {
            autoreleasepool { body() }
            done.signal()
        }
        thread.stackSize = stackSize
        thread.start()
        done.wait()
    }

    private let defaultSecondaryStack = 512 * 1024

    func testEveryConstructNestsDeeplyOnASecondaryThread() {
        for construct in Self.constructs {
            let latex = nested(construct, depth: 150)
            onThread(stackSize: defaultSecondaryStack) {
                var error: NSError?
                let list = MTMathListBuilder.build(fromString: latex, error: &error)
                XCTAssertNil(error, construct.name)
                XCTAssertNotNil(list, construct.name)
                let font = MTFontManager.fontManager.defaultFont
                let display = MTTypesetter.createLineForMathList(list, font: font, style: .display)
                XCTAssertGreaterThan(display?.width ?? 0, 0, construct.name)
            }
        }
    }

    func testParsingSerializingAndReleasingNestThousandsOfLevels() {
        let latex = nested(Self.constructs[0], depth: 3000)
        onThread(stackSize: defaultSecondaryStack) {
            let list = MTMathListBuilder.build(fromString: latex)
            XCTAssertNotNil(list)
            XCTAssertEqual(MTMathListBuilder.mathListToString(list?.finalized), latex)
        }
    }

    /// Continuing on another thread must not change the result: same size and same pixels as on a stack
    /// large enough to never need it.
    func testSmallAndLargeStacksRenderTheSameImage() {
        let latex = nested(Self.constructs[0], depth: 60) + "+" + nested(Self.constructs[2], depth: 60)
        var images = [Data?]()
        for stackSize in [defaultSecondaryStack, 64 * 1024 * 1024] {
            onThread(stackSize: stackSize) { images.append(self.renderedPixels(latex)) }
        }
        XCTAssertNotNil(images[0])
        XCTAssertTrue(images[0]!.contains { $0 != 0 }, "nothing was drawn")
        XCTAssertEqual(images[0], images[1])
    }

    private func renderedPixels(_ latex: String) -> Data? {
        let list = MTMathListBuilder.build(fromString: latex)
        let font = MTFontManager.fontManager.defaultFont
        guard let display = MTTypesetter.createLineForMathList(list, font: font, style: .display) else { return nil }
        display.textColor = MTColor.red
        display.position = CGPoint(x: 0, y: display.descent)
        guard let context = CGContext(data: nil, width: Int(display.width.rounded(.up)),
                                      height: Int((display.ascent + display.descent).rounded(.up)),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        #if os(macOS)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        defer { NSGraphicsContext.current = nil }
        #else
        UIGraphicsPushContext(context)
        defer { UIGraphicsPopContext() }
        #endif
        display.draw(context)
        return context.data.map { Data(bytes: $0, count: context.bytesPerRow * context.height) }
    }

    func testMalformedDeepInputStillReportsAnError() {
        onThread(stackSize: defaultSecondaryStack) {
            var error: NSError?
            let list = MTMathListBuilder.build(fromString: String(repeating: "\\left(", count: 2000), error: &error)
            XCTAssertNil(list)
            XCTAssertNotNil(error)
        }
    }

    /// A list must finalize to the same result as before finalizing worked in place, and stay unchanged.
    func testFinalizedLeavesTheOriginalUntouched() {
        let list = MTMathListBuilder.build(fromString: "\\frac{-12}{\\sqrt{-3}}")!
        let numerator = (list.atoms[0] as! MTFraction).numerator!
        let finalized = (list.finalized.atoms[0] as! MTFraction).numerator!
        XCTAssertEqual(numerator.atoms.map(\.nucleus), ["\u{2212}", "1", "2"])
        XCTAssertEqual(numerator.atoms[0].type, .binaryOperator)
        XCTAssertEqual(finalized.atoms.map(\.nucleus), ["\u{2212}", "12"])
        XCTAssertEqual(finalized.atoms[0].type, .unaryOperator)
    }
}
