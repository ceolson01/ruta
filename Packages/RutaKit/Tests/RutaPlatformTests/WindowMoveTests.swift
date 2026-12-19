import ApplicationServices
import CoreGraphics
import Testing

@testable import RutaCore
@testable import RutaPlatform

@Suite("Moving one window")
@AXActor
struct WindowMoveTests {
    let target = CGRect(x: 100, y: 50, width: 600, height: 400)

    @Test("A cooperative window gets size, position, size, then one read-back")
    func stepOrder() throws {
        let window = FakeElement()
        let landed = try WindowMove.move(window, to: target)
        #expect(landed == target)
        #expect(
            window.calls == [
                .setSize(target.size), .setPosition(target.origin), .setSize(target.size), .readFrame,
            ])
    }

    @Test("Moving to a larger display gets the full size, thanks to the second resize")
    func largerDisplay() throws {
        // A small display on the left and a large one on the right. The first
        // resize is clamped to the small display the window starts on.
        let small = CGRect(x: 0, y: 0, width: 1000, height: 600)
        let large = CGRect(x: 1000, y: 0, width: 2000, height: 1200)
        let window = FakeElement(frame: CGRect(x: 100, y: 100, width: 400, height: 300))
        window.displays = [small, large]
        let target = CGRect(x: 1100, y: 0, width: 1800, height: 1100)

        let landed = try WindowMove.move(window, to: target)

        #expect(landed == target)
    }

    @Test("A terminal that sizes in character cells is centered in its target")
    func characterCells() throws {
        let window = FakeElement()
        // 7×14-point cells: 600×400 becomes 595×392.
        window.acceptsSize = { size in
            CGSize(width: (size.width / 7).rounded(.down) * 7, height: (size.height / 14).rounded(.down) * 14)
        }

        let landed = try WindowMove.move(window, to: target)

        #expect(landed == CGRect(x: 102.5, y: 54, width: 595, height: 392))
        #expect(window.calls.suffix(3) == [.readFrame, .setPosition(CGPoint(x: 102.5, y: 54)), .readFrame])
    }

    @Test("A window that refuses any size still moves, centered in its target")
    func fixedSize() throws {
        let window = FakeElement(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        window.writeFailures[kAXSizeAttribute] = .illegalArgument

        let landed = try WindowMove.move(window, to: target)

        #expect(landed == CGRect(x: 250, y: 150, width: 300, height: 200))
    }

    @Test("A shortfall within the rounding tolerance doesn't trigger a re-center")
    func withinTolerance() throws {
        let window = FakeElement()
        window.acceptsSize = { CGSize(width: $0.width - 0.5, height: $0.height) }

        let landed = try WindowMove.move(window, to: target)

        #expect(landed.origin == target.origin)
        #expect(window.calls.last == .readFrame)
        #expect(window.calls.count == 4)
    }

    @Test(
        "Failures other than a size refusal stop the move",
        arguments: [
            (kAXPositionAttribute, AXFailure.illegalArgument),
            (kAXSizeAttribute, .appUnresponsive),
            (kAXSizeAttribute, .elementGone),
            (kAXSizeAttribute, .notTrusted),
        ]
    )
    func fatalFailures(attribute: String, failure: AXFailure) {
        let window = FakeElement()
        window.writeFailures[attribute] = failure
        #expect(throws: failure) { try WindowMove.move(window, to: target) }
    }

    @Test("A hung app stops the move at the first call, without waiting on more")
    func hungAppStopsImmediately() {
        let window = FakeElement()
        window.writeFailures[kAXSizeAttribute] = .appUnresponsive
        #expect(throws: AXFailure.appUnresponsive) { try WindowMove.move(window, to: target) }
        #expect(window.calls == [.setSize(target.size)])
    }

    @Test("A window that reports no frame can't be placed")
    func noFrame() {
        let window = FakeElement()
        window.reportsFrame = false
        #expect(throws: AXFailure.unsupported) { try WindowMove.move(window, to: target) }
    }
}

@Suite("Moving one app's windows")
@AXActor
struct WindowBatchMoveTests {
    let frameA = CGRect(x: 0, y: 0, width: 500, height: 500)
    let frameB = CGRect(x: 500, y: 0, width: 500, height: 500)
    let frameC = CGRect(x: 1000, y: 0, width: 500, height: 500)

    @Test("Each window is placed and reports the frame it took")
    func placesEach() {
        let windows = [WindowFixtures.id(1): FakeElement(), WindowFixtures.id(2): FakeElement()]
        let placements = [WindowFixtures.placement(1, frameA), WindowFixtures.placement(2, frameB)]

        let outcomes = WindowMove.move(placements, resolvedIn: windows)

        #expect(outcomes[WindowFixtures.id(1)] == .placed(actualFrame: frameA))
        #expect(outcomes[WindowFixtures.id(2)] == .placed(actualFrame: frameB))
    }

    @Test("A window the app no longer lists is reported gone; the others still move")
    func missingWindow() {
        let windows = [WindowFixtures.id(2): FakeElement()]
        let placements = [WindowFixtures.placement(1, frameA), WindowFixtures.placement(2, frameB)]

        let outcomes = WindowMove.move(placements, resolvedIn: windows)

        #expect(outcomes[WindowFixtures.id(1)] == .failed(.windowGone))
        #expect(outcomes[WindowFixtures.id(2)] == .placed(actualFrame: frameB))
    }

    @Test("A window that closes mid-move fails alone; the next window still moves")
    func elementGoneIsLocal() {
        let closing = FakeElement()
        closing.writeFailures[kAXSizeAttribute] = .elementGone
        let healthy = FakeElement()
        let windows = [WindowFixtures.id(1): closing, WindowFixtures.id(2): healthy]

        let outcomes = WindowMove.move(
            [WindowFixtures.placement(1, frameA), WindowFixtures.placement(2, frameB)], resolvedIn: windows)

        #expect(outcomes[WindowFixtures.id(1)] == .failed(.windowGone))
        #expect(outcomes[WindowFixtures.id(2)] == .placed(actualFrame: frameB))
    }

    @Test("Once the app stops answering, its remaining windows fail without being tried")
    func hungAppAbandonsRest() {
        let first = FakeElement()
        let hung = FakeElement()
        hung.writeFailures[kAXSizeAttribute] = .appUnresponsive
        let untouched = FakeElement()
        let windows = [WindowFixtures.id(1): first, WindowFixtures.id(2): hung, WindowFixtures.id(3): untouched]
        let placements = [
            WindowFixtures.placement(1, frameA), WindowFixtures.placement(2, frameB),
            WindowFixtures.placement(3, frameC),
        ]

        let outcomes = WindowMove.move(placements, resolvedIn: windows)

        #expect(outcomes[WindowFixtures.id(1)] == .placed(actualFrame: frameA))
        #expect(outcomes[WindowFixtures.id(2)] == .failed(.appUnresponsive))
        #expect(outcomes[WindowFixtures.id(3)] == .failed(.appUnresponsive))
        #expect(untouched.calls.isEmpty)
    }

    @Test("An app that refuses Ruta fails its windows as not permitted, each with its own outcome")
    func refusingApp() {
        // With Accessibility allowed for some apps only, an app that isn't
        // allowed answers every request with kAXErrorAPIDisabled.
        let refused = FakeElement()
        refused.writeFailures[kAXSizeAttribute] = .notTrusted
        let untouched = FakeElement()
        let windows = [WindowFixtures.id(1): refused, WindowFixtures.id(2): untouched]

        let outcomes = WindowMove.move(
            [WindowFixtures.placement(1, frameA), WindowFixtures.placement(2, frameB)], resolvedIn: windows)

        #expect(
            outcomes == [WindowFixtures.id(1): .failed(.notPermitted), WindowFixtures.id(2): .failed(.notPermitted)])
        #expect(untouched.calls.isEmpty)
    }

    @Test("A refused position is reported as not movable")
    func refusedPosition() {
        let pinned = FakeElement()
        pinned.writeFailures[kAXPositionAttribute] = .illegalArgument

        let outcomes = WindowMove.move(
            [WindowFixtures.placement(1, frameA)], resolvedIn: [WindowFixtures.id(1): pinned])

        #expect(outcomes[WindowFixtures.id(1)] == .failed(.notMovable))
    }
}

@Suite("Suspending AXEnhancedUserInterface")
@AXActor
struct EnhancedUserInterfaceTests {
    private struct BodyFailed: Error, Equatable {}

    @Test("When it's on, it's off during the move and back on afterwards")
    func suspendsAndRestores() {
        let app = FakeElement()
        app.enhancedUserInterface = true

        let stateDuringBody = app.withEnhancedUserInterfaceSuspended { app.enhancedUserInterface }

        #expect(stateDuringBody == false)
        #expect(app.enhancedUserInterface == true)
        #expect(
            app.calls == [
                .readEnhancedUserInterface, .setEnhancedUserInterface(false), .setEnhancedUserInterface(true),
            ])
    }

    @Test("It's restored even when the move fails")
    func restoresOnFailure() {
        let app = FakeElement()
        app.enhancedUserInterface = true

        #expect(throws: BodyFailed()) {
            try app.withEnhancedUserInterfaceSuspended { () throws(BodyFailed) in throw BodyFailed() }
        }
        #expect(app.enhancedUserInterface == true)
    }

    @Test("When it's off or unsupported, it's never written", arguments: [false, nil] as [Bool?])
    func leftAloneWhenOff(_ initialValue: Bool?) {
        let app = FakeElement()
        app.enhancedUserInterface = initialValue

        let result = app.withEnhancedUserInterfaceSuspended { 42 }

        #expect(result == 42)
        #expect(app.calls == [.readEnhancedUserInterface])
    }

    @Test("If it can't be read, the move goes ahead without touching it")
    func unreadable() {
        let app = FakeElement()
        app.enhancedUserInterface = true
        app.readFailures[AXAttribute<Bool>.enhancedUserInterface.name] = .appUnresponsive

        var ran = false
        app.withEnhancedUserInterfaceSuspended { ran = true }

        #expect(ran)
        #expect(app.calls == [.readEnhancedUserInterface])
    }

    @Test("If it can't be turned off, the move still goes ahead")
    func cannotTurnOff() {
        let app = FakeElement()
        app.enhancedUserInterface = true
        app.writeFailures[AXAttribute<Bool>.enhancedUserInterface.name] = .illegalArgument

        var ran = false
        app.withEnhancedUserInterfaceSuspended { ran = true }

        #expect(ran)
    }
}
