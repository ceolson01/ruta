import ApplicationServices
import CoreFoundation
import Dispatch
import Foundation
import RutaCore
import os

/// The global actor every Accessibility call runs on.
///
/// Accessibility calls are synchronous IPC: each one sends a message to
/// another app and blocks until that app answers or the messaging timeout
/// passes. On the main thread that would freeze Ruta's menu. On Swift's
/// cooperative thread pool it would tie up threads that other async code needs.
///
/// So `AXActor` has a thread of its own. That thread also runs a `CFRunLoop`,
/// because `AXObserver` delivers notifications through a run loop source.
/// Observer callbacks therefore arrive on the actor's own thread: they use
/// ``assumeIsolated(_:file:line:)`` to reach actor-isolated state synchronously,
/// and no Accessibility state ever crosses threads.
///
/// The thread sets the process-wide messaging timeout before the actor runs
/// its first job, so no Accessibility call can ever wait the ~6 s system
/// default (see ``AXElement/messagingTimeout``).
@globalActor
public actor AXActor {
    /// The single instance; global-actor machinery uses it to find the executor.
    public static let shared = AXActor()

    private nonisolated let executor: RunLoopThreadExecutor

    private init() {
        executor = RunLoopThreadExecutor(name: "com.curtisolson.Ruta.ax", prepare: AXActor.setProcessMessagingTimeout)
    }

    /// Sets the messaging timeout for every Accessibility call in the process.
    ///
    /// Apple's header says a timeout covers the whole process only when it is
    /// set on the system-wide element; set on any other element, it covers
    /// that one element object and nothing read through it. Doing it here,
    /// on the AX thread before the actor accepts work, means no caller has to
    /// remember it. It doesn't need Accessibility permission.
    private nonisolated static func setProcessMessagingTimeout() {
        let error = AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), AXElement.messagingTimeout)
        if error != .success {
            Logger.ruta(.ax).error("Couldn't set the AX messaging timeout: \(AXFailure(error), privacy: .public)")
        }
    }

    /// Makes the actor run its jobs on the dedicated AX thread instead of the cooperative pool.
    public nonisolated var unownedExecutor: UnownedSerialExecutor {
        executor.asUnownedSerialExecutor()
    }

    /// Schedules an `AXObserver`'s run loop source on the AX thread, so its
    /// callbacks run isolated to this actor.
    @AXActor
    public static func addRunLoopSource(_ source: CFRunLoopSource) {
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .defaultMode)
    }

    /// Removes a source added with ``addRunLoopSource(_:)``.
    @AXActor
    public static func removeRunLoopSource(_ source: CFRunLoopSource) {
        CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .defaultMode)
    }

    /// Runs `operation` as `AXActor`-isolated code, synchronously, from code the
    /// AX thread's run loop calls directly, such as an `AXObserver` callback.
    ///
    /// Stops the app if it isn't actually running on the AX thread, so it can
    /// never break isolation. This is the same technique the standard library
    /// uses for `MainActor.assumeIsolated`: once the precondition proves we're
    /// on the right thread, a global-actor-isolated synchronous closure can be
    /// called as a plain one, because the two have the same representation.
    public static func assumeIsolated<T: Sendable>(
        _ operation: @AXActor () throws -> T,
        file: StaticString = #fileID,
        line: UInt = #line
    ) rethrows -> T {
        typealias Isolated = @AXActor () throws -> T
        typealias Plain = () throws -> T
        shared.preconditionIsolated("Expected to be on the AX thread", file: file, line: line)
        return try withoutActuallyEscaping(operation) { (isolated: @escaping Isolated) throws -> T in
            try unsafeBitCast(isolated, to: Plain.self)()
        }
    }
}

/// A serial executor that runs jobs on one dedicated thread's run loop.
///
/// Jobs are handed to the run loop with `CFRunLoopPerformBlock`, which runs
/// blocks in the order they were added. That order is what makes this a
/// *serial* executor.
///
/// `prepare` runs once on the new thread before the executor accepts its
/// first job, for per-thread or per-process setup that must come first.
final class RunLoopThreadExecutor: SerialExecutor, @unchecked Sendable {
    // @unchecked Sendable is safe here: `thread` and `runLoop` are set once in
    // `init`, before anything else can see the executor, and are only read
    // after that. CFRunLoopPerformBlock and CFRunLoopWakeUp are documented as
    // safe to call from any thread.
    private let thread: Thread
    private let runLoop: CFRunLoop

    init(name: String, prepare: @escaping @Sendable () -> Void = {}) {
        let handoff = RunLoopHandoff()
        let thread = Thread {
            prepare()
            handoff.runLoop = CFRunLoopGetCurrent()
            // A run loop with no sources returns immediately. This source never
            // fires; it only keeps the run loop (and so the thread) alive.
            var context = CFRunLoopSourceContext()
            let keepAlive = CFRunLoopSourceCreate(nil, 0, &context)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), keepAlive, .defaultMode)
            handoff.ready.signal()
            CFRunLoopRun()
        }
        thread.name = name
        thread.qualityOfService = .userInteractive
        thread.start()
        // A one-time wait at startup, until the thread has run `prepare` and
        // created its run loop.
        handoff.ready.wait()
        guard let runLoop = handoff.runLoop else {
            preconditionFailure("The AX thread didn't publish its run loop")
        }
        self.thread = thread
        self.runLoop = runLoop
    }

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        let executor = asUnownedSerialExecutor()
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue) {
            job.runSynchronously(on: executor)
        }
        CFRunLoopWakeUp(runLoop)
    }

    /// Lets `AXActor.assumeIsolated` work from code the run loop calls
    /// directly, such as `AXObserver` callbacks.
    func checkIsolated() {
        precondition(Thread.current === thread, "Not on the AX thread")
    }

    func isIsolatingCurrentContext() -> Bool? {
        Thread.current === thread
    }
}

/// Passes the new thread's run loop back to `RunLoopThreadExecutor.init`.
///
/// @unchecked Sendable is safe here: `runLoop` is written once on the new
/// thread *before* `ready.signal()`, and read once *after* `ready.wait()`.
/// The semaphore orders the two accesses.
private final class RunLoopHandoff: @unchecked Sendable {
    var runLoop: CFRunLoop?
    let ready = DispatchSemaphore(value: 0)
}
