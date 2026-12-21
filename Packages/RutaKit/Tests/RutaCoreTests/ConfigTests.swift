import Foundation
import Testing

@testable import RutaCore

@Suite("Config decoding")
struct ConfigDecodingTests {
    private let codec = ConfigCodec()

    private func decode(_ json: String) throws -> RutaConfig {
        try codec.decode(Data(json.utf8))
    }

    @Test("The default config survives an encode/decode round trip")
    func roundTrip() throws {
        let config = RutaConfig.default
        let decoded = try codec.decode(codec.encode(config))
        #expect(decoded == config)
    }

    @Test("A customized config survives a round trip")
    func customRoundTrip() throws {
        var config = RutaConfig.default
        config.grid.maxColumns = 6
        config.grid.unevenStrategy = .uniform
        config.gaps = GapOptions(inner: 12, screenEdge: EdgeInsets(top: 1, left: 2, bottom: 3, right: 4))
        config.snap.snapAreas.enabledZones = [.leftEdge, .topLeftCorner]
        config.groups = [AppGroup(name: "Dev", apps: [AppIdentity(bundleID: "com.apple.Terminal", name: "Terminal")])]
        config.ignoredBundleIDs = ["com.example.app"]
        #expect(try codec.decode(codec.encode(config)) == config)
    }

    @Test("Encoding writes the documented keys")
    func encodedKeys() throws {
        let data = try codec.encode(.default)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == ["schemaVersion", "general", "gaps", "grid", "snap", "groups", "ignoredBundleIDs"])
        let grid = try #require(object["grid"] as? [String: Any])
        #expect(grid["unevenStrategy"] as? String == "focused-larger")
    }

    @Test("An empty object decodes to the default config")
    func emptyObject() throws {
        #expect(try decode("{}") == .default)
    }

    @Test("By default there are no gaps: windows sit flush")
    func defaultGaps() {
        #expect(GapOptions() == GapOptions(inner: 0, screenEdge: EdgeInsets(all: 0)))
        #expect(RutaConfig.default.gaps == .none)
    }

    @Test("A config without gaps, or without one of its keys, gets no gaps")
    func missingGapsMeanNone() throws {
        #expect(try decode(#"{"grid": {"maxColumns": 5}}"#).gaps == .none)
        #expect(try decode(#"{"gaps": {}}"#).gaps == .none)
        #expect(try decode(#"{"gaps": {"inner": 8}}"#).gaps == GapOptions(inner: 8, screenEdge: .zero))
    }

    @Test("Gaps a file saved are kept, whatever the defaults")
    func savedGapsKept() throws {
        // What Ruta wrote when the defaults were 8 points: every key, spelled out.
        let saved = #"{"gaps": {"inner": 8, "screenEdge": {"top": 8, "left": 8, "bottom": 8, "right": 8}}}"#
        #expect(try decode(saved).gaps == GapOptions(inner: 8, screenEdge: EdgeInsets(all: 8)))
    }

    @Test("Missing nested keys fall back individually")
    func missingNestedKeys() throws {
        let config = try decode(#"{"grid": {"maxColumns": 5}, "gaps": {"inner": 20}, "snap": {}}"#)
        var expected = RutaConfig.default
        expected.grid.maxColumns = 5
        expected.gaps.inner = 20
        #expect(config == expected)
    }

    @Test("Unknown enum values fall back to the default")
    func unknownEnums() throws {
        let config = try decode(#"{"grid": {"unevenStrategy": "spiral", "ordering": "random", "maxRows": 2}}"#)
        #expect(config.grid.unevenStrategy == GridOptions().unevenStrategy)
        #expect(config.grid.ordering == GridOptions().ordering)
        #expect(config.grid.maxRows == 2)
    }

    @Test("Unknown snap zones are dropped, known ones kept")
    func unknownZones() throws {
        let config = try decode(#"{"snap": {"snapAreas": {"enabledZones": ["left-edge", "middle-of-nowhere"]}}}"#)
        #expect(config.snap.snapAreas.enabledZones == [.leftEdge])
    }

    @Test("A file from before the size-restore setting existed restores sizes")
    func restoresSizeByDefault() throws {
        // A config written before the setting existed: the other Snap Areas
        // keys are there, this one isn't.
        let config = try decode(#"{"snap": {"snapAreas": {"isEnabled": true, "enabledZones": ["left-edge"]}}}"#)
        #expect(config.snap.snapAreas.restoresSizeWhenDraggedAway)
        #expect(config.snap.snapAreas.enabledZones == [.leftEdge])
    }

    @Test("Turning the size restore off survives a round trip, and the file says so")
    func restoreSizeRoundTrip() throws {
        var config = RutaConfig.default
        config.snap.snapAreas.restoresSizeWhenDraggedAway = false
        let data = try codec.encode(config)
        #expect(try codec.decode(data) == config)

        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let snap = try #require(object["snap"] as? [String: Any])
        let snapAreas = try #require(snap["snapAreas"] as? [String: Any])
        #expect(snapAreas["restoresSizeWhenDraggedAway"] as? Bool == false)
    }

    @Test("An unusable size-restore value falls back to on, keeping its siblings")
    func restoreSizeWrongType() throws {
        let config = try decode(
            #"{"snap": {"snapAreas": {"isEnabled": false, "restoresSizeWhenDraggedAway": "nope"}}}"#)
        #expect(config.snap.snapAreas.restoresSizeWhenDraggedAway)
        #expect(!config.snap.snapAreas.isEnabled)
    }

    @Test("A value of the wrong type falls back without losing sibling keys")
    func wrongType() throws {
        let config = try decode(#"{"grid": {"maxColumns": "many", "maxRows": 2}}"#)
        #expect(config.grid.maxColumns == GridOptions().maxColumns)
        #expect(config.grid.maxRows == 2)
    }

    @Test("Groups and apps tolerate missing keys")
    func partialGroups() throws {
        let config = try decode(#"{"groups": [{"name": "A", "apps": [{"bundleID": "x.y"}]}]}"#)
        #expect(config.groups.count == 1)
        #expect(config.groups[0].apps == [AppIdentity(bundleID: "x.y", name: "")])
    }

    @Test("Data that is not a JSON object throws")
    func notAnObject() {
        #expect(throws: ConfigDecodingError.notAJSONObject) { try decode("[1, 2]") }
        #expect(throws: ConfigDecodingError.notAJSONObject) { try decode("not json") }
    }
}

@Suite("Config validation")
struct ConfigValidationTests {
    @Test(
        "Numbers are clamped into their ranges",
        arguments: [
            (0, 1), (-3, 1), (4, 4), (99, 8),
        ])
    func columns(input: Int, expected: Int) {
        var config = RutaConfig.default
        config.grid.maxColumns = input
        #expect(config.validated().grid.maxColumns == expected)
    }

    @Test("Every numeric setting is clamped on both sides")
    func clampsAll() {
        var low = RutaConfig.default
        low.grid = GridOptions(maxColumns: 0, maxRows: 0, preferredCellAspect: 0, emptyCellPenalty: -1)
        low.gaps = GapOptions(inner: -5, screenEdge: EdgeInsets(top: -1, left: -1, bottom: -1, right: -1))
        low.snap.resizeStep = 0
        let lowResult = low.validated()
        #expect(lowResult.grid.maxRows == 1)
        #expect(lowResult.grid.preferredCellAspect == 0.25)
        #expect(lowResult.grid.emptyCellPenalty == 0)
        #expect(lowResult.gaps == GapOptions.none)
        #expect(lowResult.snap.resizeStep == 1)

        var high = RutaConfig.default
        high.grid = GridOptions(maxColumns: 100, maxRows: 100, preferredCellAspect: 50, emptyCellPenalty: 50)
        high.gaps = GapOptions(inner: 999, screenEdge: EdgeInsets(top: 999, left: 201, bottom: 5, right: 0))
        high.snap.resizeStep = 9999
        let highResult = high.validated()
        #expect(highResult.grid.maxColumns == 8)
        #expect(highResult.grid.maxRows == 6)
        #expect(highResult.grid.preferredCellAspect == 4)
        #expect(highResult.grid.emptyCellPenalty == 5)
        #expect(highResult.gaps.inner == 200)
        #expect(highResult.gaps.screenEdge == EdgeInsets(top: 200, left: 200, bottom: 5, right: 0))
        #expect(highResult.snap.resizeStep == 500)
    }

    @Test("A valid config is unchanged")
    func validUnchanged() {
        #expect(RutaConfig.default.validated() == .default)
    }

    @Test("Groups with duplicate IDs keep the first")
    func duplicateGroups() {
        let id = UUID()
        var config = RutaConfig.default
        config.groups = [
            AppGroup(id: id, name: "First", apps: []),
            AppGroup(id: id, name: "Second", apps: []),
            AppGroup(name: "Other", apps: []),
        ]
        #expect(config.validated().groups.map(\.name) == ["First", "Other"])
    }

    @Test("Group names are trimmed and apps without bundle IDs dropped")
    func cleansGroups() {
        var config = RutaConfig.default
        config.groups = [
            AppGroup(
                name: "  Dev \n",
                apps: [AppIdentity(bundleID: "", name: "Ghost"), AppIdentity(bundleID: "a.b", name: "Real")]
            )
        ]
        let group = config.validated().groups[0]
        #expect(group.name == "Dev")
        #expect(group.apps == [AppIdentity(bundleID: "a.b", name: "Real")])
    }

    @Test("App bundle identifiers in groups are trimmed")
    func trimsGroupApps() {
        var config = RutaConfig.default
        config.groups = [
            AppGroup(name: "Dev", apps: [AppIdentity(bundleID: " com.apple.Terminal\n", name: "Terminal")])
        ]
        #expect(config.validated().groups[0].apps == [AppIdentity(bundleID: "com.apple.Terminal", name: "Terminal")])
    }

    @Test("A group keeps the first of any repeated app, after trimming, and other groups may share it")
    func dropsRepeatedGroupApps() {
        let terminal = AppIdentity(bundleID: "com.apple.Terminal", name: "Terminal")
        let xcode = AppIdentity(bundleID: "com.apple.dt.Xcode", name: "Xcode")
        var config = RutaConfig.default
        config.groups = [
            AppGroup(
                name: "Dev",
                apps: [
                    terminal, xcode, AppIdentity(bundleID: " com.apple.Terminal ", name: "Second Terminal"), terminal,
                ]),
            AppGroup(name: "Shell", apps: [terminal]),
        ]
        let groups = config.validated().groups
        #expect(groups[0].apps == [terminal, xcode])
        #expect(groups[1].apps == [terminal])
    }

    @Test("Ignored bundle identifiers are trimmed, empty ones dropped, and duplicates removed keeping the first")
    func cleansIgnoredBundleIDs() {
        var config = RutaConfig.default
        config.ignoredBundleIDs = [" com.b ", "", "com.a", "   ", "com.b", "com.a\n", "com.c"]
        #expect(config.validated().ignoredBundleIDs == ["com.b", "com.a", "com.c"])
    }

    @Test("Decoding validates, so a hand-edited zero never reaches the planner")
    func decodeValidates() throws {
        let config = try ConfigCodec().decode(Data(#"{"grid": {"maxColumns": 0}}"#.utf8))
        #expect(config.grid.maxColumns == 1)
    }
}

@Suite("Config migration")
struct ConfigMigrationTests {
    @Test("A missing schemaVersion means version 1 and is stamped current")
    func missingVersion() throws {
        let result = try ConfigMigration.standard.migrate([:])
        #expect(result["schemaVersion"] as? Int == RutaConfig.currentSchemaVersion)
    }

    @Test("Steps run in order from the file's version to the current one")
    func stepsRunInOrder() throws {
        let migration = ConfigMigration(
            currentVersion: 4,
            steps: [
                1: { json in json["trail"] = ((json["trail"] as? String) ?? "") + "1" },
                2: { json in json["trail"] = ((json["trail"] as? String) ?? "") + "2" },
                3: { json in json["trail"] = ((json["trail"] as? String) ?? "") + "3" },
            ]
        )
        let fromOne = try migration.migrate(["schemaVersion": 1])
        #expect(fromOne["trail"] as? String == "123")
        #expect(fromOne["schemaVersion"] as? Int == 4)

        let fromThree = try migration.migrate(["schemaVersion": 3])
        #expect(fromThree["trail"] as? String == "3")

        let current = try migration.migrate(["schemaVersion": 4, "keep": true])
        #expect(current["trail"] == nil)
        #expect(current["keep"] as? Bool == true)
    }

    @Test("A step can rename keys so the current decoder sees the new shape")
    func renameStep() throws {
        let migration = ConfigMigration(
            currentVersion: 2,
            steps: [1: { json in json["ignoredBundleIDs"] = json.removeValue(forKey: "ignored") }]
        )
        let result = try migration.migrate(["ignored": ["a.b"]])
        #expect(result["ignoredBundleIDs"] as? [String] == ["a.b"])
        #expect(result["ignored"] == nil)
    }

    @Test("A gap in the steps throws")
    func missingStep() {
        let migration = ConfigMigration(currentVersion: 3, steps: [2: { _ in }])
        #expect(throws: ConfigDecodingError.missingMigrationStep(fromVersion: 1)) {
            try migration.migrate([:])
        }
    }

    @Test("A newer file is left unmigrated and still decodes best-effort")
    func newerFile() throws {
        let json = #"{"schemaVersion": 99, "grid": {"maxColumns": 3, "hologram": true}, "futureKey": 1}"#
        let config = try ConfigCodec().decode(Data(json.utf8))
        #expect(config.grid.maxColumns == 3)
        #expect(config.schemaVersion == RutaConfig.currentSchemaVersion)
    }
}
