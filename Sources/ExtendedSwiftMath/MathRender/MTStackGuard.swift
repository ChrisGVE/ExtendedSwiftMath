import Foundation

#if os(iOS) || os(visionOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Lets the recursive steps of the pipeline (parsing, copying, typesetting, drawing, releasing) nest deeper
/// than the calling thread's stack allows.
///
/// A secondary thread has only 512 KB of stack by default, and overflowing it kills the process. Each
/// recursive step therefore runs its body through `run(_:)`. While there is enough stack left the body is
/// simply called; when the stack runs low it continues on a new thread with a stack of its own, and the
/// calling thread waits for the result.
enum MTStackGuard {
    /// Stack that must remain for the body to run in place. It has to cover everything that happens between
    /// two guarded steps, including calls into CoreText and CoreGraphics.
    static let minimumRemainingStack = 128 * 1024

    /// Stack size of each continuation thread. Only the pages that are touched use memory.
    static let continuationStackSize = 16 * 1024 * 1024

    /// Whether the current thread has less than `minimumRemainingStack` left.
    static var isStackLow: Bool {
        let thread = pthread_self()
        let top = UInt(bitPattern: pthread_get_stackaddr_np(thread))
        let size = UInt(pthread_get_stacksize_np(thread))
        var marker: UInt8 = 0
        let current = withUnsafeMutablePointer(to: &marker) { UInt(bitPattern: $0) }
        // Outside the thread's own stack (e.g. a custom fiber) there is nothing to measure.
        guard current <= top, top - current <= size else { return false }
        return size - (top - current) < UInt(minimumRemainingStack)
    }

    /// Calls `body`, on a new stack if the current one is nearly used up.
    static func run<T>(_ body: () -> T) -> T {
        isStackLow ? runOnNewStack(body) : body()
    }

    /// The same for a body that can throw an error.
    static func run<T>(throwing body: () throws -> T) throws -> T {
        try self.run { Result { try body() } }.get()
    }

    private final class Job {
        let work: () -> Void
        init(_ work: @escaping () -> Void) { self.work = work }
    }

    @inline(never)
    private static func runOnNewStack<T>(_ body: () -> T) -> T {
        var result: T?
        let started = withoutActuallyEscaping({ result = body() }) { work -> Bool in
            let job = Job(inheritingDrawingState(work))
            var attributes = pthread_attr_t()
            pthread_attr_init(&attributes)
            defer { pthread_attr_destroy(&attributes) }
            pthread_attr_setstacksize(&attributes, continuationStackSize)
            pthread_attr_set_qos_class_np(&attributes, qos_class_self(), 0)

            var thread: pthread_t?
            let status = pthread_create(&thread, &attributes, { argument in
                autoreleasepool {
                    Unmanaged<Job>.fromOpaque(argument).takeUnretainedValue().work()
                }
                return nil
            }, Unmanaged.passUnretained(job).toOpaque())
            guard status == 0, let thread = thread else { return false }
            withExtendedLifetime(job) { _ = pthread_join(thread, nil) }
            return true
        }
        // Without a new thread, the rest of the current stack is all there is.
        return started ? result! : body()
    }

    /// The current graphics context and appearance belong to a thread, so drawing that continues on another
    /// thread has to take them along.
    private static func inheritingDrawingState(_ work: @escaping () -> Void) -> () -> Void {
        #if os(iOS) || os(visionOS)
        let context = UIGraphicsGetCurrentContext()
        let withContext = {
            if let context = context { UIGraphicsPushContext(context) }
            work()
            if context != nil { UIGraphicsPopContext() }
        }
        guard #available(iOS 13.0, *) else { return withContext }
        let traits = UITraitCollection.current
        return {
            UITraitCollection.current = traits
            withContext()
        }
        #elseif os(macOS)
        let context = NSGraphicsContext.current
        let appearance = NSAppearance.currentDrawing()
        return {
            NSGraphicsContext.current = context
            appearance.performAsCurrentDrawingAppearance(work)
        }
        #else
        return work
        #endif
    }
}
