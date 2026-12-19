import ApplicationServices
import CoreFoundation
import CoreGraphics
import Foundation
import Synchronization
import Testing

@testable import RutaCore
@testable import RutaPlatform

@AXActor
private func currentThreadName() -> String? {
    Thread.current.name
}

@AXActor
private func isOnMainThread() -> Bool {
    Thread.isMainThread
}

/// Appends on the AX thread. Isolation makes concurrent appends serial.
@AXActor
private final class Recorder {
    var values: [Int] = []
    func append(_ value: Int) { values.append(value) }
}

@Suite("AXActor")
struct AXActorTests {
    @Test("Isolated code runs on the dedicated AX thread, not the main thread")
    func runsOnDedicatedThread() async {
        #expect(await currentThreadName() == "com.curtisolson.Ruta.ax")
        #expect(await isOnMainThread() == false)
    }

    @Test("Jobs run one at a time, in the order they were submitted")
    func serialOrder() async {
        let recorder = Recorder()
        for value in 0..<100 {
            await recorder.append(value)
        }
        #expect(await recorder.values == Array(0..<100))
    }

    @Test("The executor runs its prepare step on its own thread before any job")
    func prepareRunsFirstOnTheThread() async {
        let log = PrepareLog()
        let executor = RunLoopThreadExecutor(name: "prepare-test") {
            log.record("prepare on \(Thread.current.name ?? "?")")
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let job = PrepareTestActor(executor: executor)
            Task {
                await job.run { log.record("job") }
                continuation.resume()
            }
        }
        #expect(log.entries == ["prepare on prepare-test", "job"])
    }

    @Test("Code the AX run loop calls directly can assume AXActor isolation")
    func assumeIsolatedFromRunLoopCallback() async {
        // Simulates an AXObserver callback: a block the run loop runs directly,
        // outside any Swift task.
        let assumed = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            Task {
                await performOnAXRunLoop {
                    let name = AXActor.assumeIsolated { currentThreadName() }
                    continuation.resume(returning: name == "com.curtisolson.Ruta.ax")
                }
            }
        }
        #expect(assumed)
    }
}

/// Hands `block` to the AX thread's run loop to run directly, the way the run
/// loop calls an AXObserver callback.
@AXActor
private func performOnAXRunLoop(_ block: @escaping @Sendable () -> Void) {
    CFRunLoopPerformBlock(CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue, block)
    CFRunLoopWakeUp(CFRunLoopGetCurrent())
}

@Suite("AXFailure")
struct AXFailureTests {
    @Test(
        "AXError codes map to the cases Ruta handles",
        arguments: [
            (AXError.apiDisabled, AXFailure.notTrusted),
            (.invalidUIElement, .elementGone),
            (.cannotComplete, .appUnresponsive),
            (.attributeUnsupported, .unsupported),
            (.illegalArgument, .illegalArgument),
            (.failure, .other(code: AXError.failure.rawValue)),
        ]
    )
    func mapping(error: AXError, expected: AXFailure) {
        #expect(AXFailure(error) == expected)
    }

    @Test("Failures translate to window-move failures")
    func moveFailures() {
        #expect(AXFailure.notTrusted.moveFailure == .notPermitted)
        #expect(AXFailure.elementGone.moveFailure == .windowGone)
        #expect(AXFailure.illegalArgument.moveFailure == .notMovable)
    }
}

@Suite("AXValue conversion")
struct AXValueConversionTests {
    @Test("Points and sizes survive a round trip through AXValue")
    func roundTrip() throws {
        let point = CGPoint(x: -1920, y: 42.5)
        let encodedPoint = try #require(AXValueConversion.encode(point, as: .cgPoint))
        #expect(AXValueConversion.decode(encodedPoint, as: .cgPoint, default: CGPoint.zero) == point)

        let size = CGSize(width: 1280, height: 720)
        let encodedSize = try #require(AXValueConversion.encode(size, as: .cgSize))
        #expect(AXValueConversion.decode(encodedSize, as: .cgSize, default: CGSize.zero) == size)
    }

    @Test("Decoding the wrong kind of value returns nil")
    func wrongType() throws {
        let encodedPoint = try #require(AXValueConversion.encode(CGPoint(x: 1, y: 2), as: .cgPoint))
        #expect(AXValueConversion.decode(encodedPoint, as: .cgSize, default: CGSize.zero) == nil)
        #expect(AXValueConversion.decode("not an AXValue" as CFString, as: .cgPoint, default: CGPoint.zero) == nil)
    }
}

/// Records strings from any thread, in order.
private final class PrepareLog: Sendable {
    private let storage = Mutex<[String]>([])
    var entries: [String] { storage.withLock { $0 } }
    func record(_ entry: String) { storage.withLock { $0.append(entry) } }
}

/// An actor that runs on a given `RunLoopThreadExecutor`, to test it alone.
private actor PrepareTestActor {
    private let executor: RunLoopThreadExecutor
    init(executor: RunLoopThreadExecutor) { self.executor = executor }
    nonisolated var unownedExecutor: UnownedSerialExecutor { executor.asUnownedSerialExecutor() }
    func run(_ body: @Sendable () -> Void) { body() }
}
