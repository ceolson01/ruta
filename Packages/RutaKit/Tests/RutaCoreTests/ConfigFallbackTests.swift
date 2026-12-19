import Foundation
import Synchronization
import Testing

@testable import RutaCore

/// Every value tolerant decoding ignores is reported, naming its key, so a
/// hand edit that had no effect shows up in the log.
@Suite("Config decoding: reporting ignored values")
struct ConfigFallbackTests {
    /// Collects the fallbacks of one decode. A class, so the reporting closure
    /// can append to it; `Mutex` makes that safe to share (`Sendable`).
    final class Collector: Sendable {
        private let fallbacks = Mutex<[ConfigFallback]>([])

        func append(_ fallback: ConfigFallback) {
            fallbacks.withLock { $0.append(fallback) }
        }

        var all: [ConfigFallback] {
            fallbacks.withLock { $0 }
        }
    }

    /// The fallbacks reported while decoding `json`, in the order they happened.
    ///
    /// The reporter is swapped only for this task, so tests decoding in
    /// parallel keep logging as usual.
    func fallbacks(decoding json: String) throws -> [ConfigFallback] {
        let collector = Collector()
        _ = try ConfigFallback.$report.withValue({ collector.append($0) }) {
            try ConfigCodec().decode(Data(json.utf8))
        }
        return collector.all
    }

    @Test(
        "A value of the wrong type is reported with its key path and expected type",
        arguments: [
            (#"{"grid": {"maxColumns": "many", "maxRows": 2}}"#, "grid.maxColumns", "Int"),
            (#"{"grid": {"unevenStrategy": "spiral"}}"#, "grid.unevenStrategy", "UnevenStrategy"),
            (#"{"gaps": 5}"#, "gaps", "GapOptions"),
            (#"{"gaps": {"screenEdge": {"top": 1}}}"#, "gaps.screenEdge", "EdgeInsets"),
            (#"{"snap": {"resizeStep": true}}"#, "snap.resizeStep", "CGFloat"),
            (#"{"groups": [{"name": 5, "apps": []}]}"#, "groups[0].name", "String"),
            (#"{"ignoredBundleIDs": "com.apple.Terminal"}"#, "ignoredBundleIDs", "Array<String>"),
        ])
    func reportsWrongType(json: String, keyPath: String, expectedType: String) throws {
        #expect(try fallbacks(decoding: json) == [ConfigFallback(keyPath: keyPath, expectedType: expectedType)])
    }

    @Test("An unknown snap zone is reported by its position in the list")
    func reportsUnknownZone() throws {
        let json = #"{"snap": {"snapAreas": {"enabledZones": ["left-edge", "middle-of-nowhere"]}}}"#
        #expect(
            try fallbacks(decoding: json) == [
                ConfigFallback(keyPath: "snap.snapAreas.enabledZones[1]", expectedType: "SnapZone")
            ])
    }

    @Test(
        "Missing keys, nulls and valid values aren't reported",
        arguments: [
            "{}",
            #"{"grid": {"maxColumns": 5}, "snap": {}}"#,
            #"{"grid": null, "gaps": {"inner": null}}"#,
            // Out of range but the right type: validation clamps it silently.
            #"{"grid": {"maxColumns": 99}}"#,
        ])
    func quietWhenUsable(json: String) throws {
        #expect(try fallbacks(decoding: json).isEmpty)
    }

    @Test("Each unusable value is reported once, and the rest of the file still applies")
    func reportsEach() throws {
        let json =
            #"{"grid": {"maxColumns": "many", "maxRows": 2, "ordering": 7}, "general": {"showMenuBarIcon": "no"}}"#
        #expect(
            try fallbacks(decoding: json) == [
                ConfigFallback(keyPath: "general.showMenuBarIcon", expectedType: "Bool"),
                ConfigFallback(keyPath: "grid.maxColumns", expectedType: "Int"),
                ConfigFallback(keyPath: "grid.ordering", expectedType: "WindowOrderingPolicy"),
            ])
        #expect(try ConfigCodec().decode(Data(json.utf8)).grid.maxRows == 2)
    }
}
