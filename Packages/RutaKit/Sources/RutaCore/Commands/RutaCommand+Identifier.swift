import Foundation

/// The textual form of a ``RutaCommand``: a stable name, such as
/// `snap-left-half` or `tile-group`, plus the parameters a few commands need.
///
/// `ruta://` URLs, the logs and the debug dump all spell commands this way,
/// so scripts and people can name a command without knowing Swift. The names
/// are a public interface: don't change them once they ship.
///
/// | Command | Identifier | Parameters |
/// |---|---|---|
/// | ``RutaCommand/snap(_:)`` | `snap-<action>`, for example `snap-left-half` | |
/// | ``RutaCommand/restore`` | `restore` | |
/// | ``TileScope/frontmostApp`` | `tile-app` | |
/// | ``TileScope/allVisible`` | `tile-all` | |
/// | ``TileScope/marked`` | `tile-marked` | |
/// | ``TileScope/group(_:)`` | `tile-group` | `group=<UUID>` |
/// | ``TileScope/apps(bundleIDs:)`` | `tile-apps` | `apps=<bundle ID>,<bundle ID>,…` |
/// | ``RutaCommand/toggleMark`` | `toggle-mark` | |
/// | ``RutaCommand/clearMarks`` | `clear-marks` | |
/// | ``RutaCommand/undoLayout`` | `undo` | |
///
/// `<action>` is a ``SnapAction`` raw value, which is already stable.
extension RutaCommand {
    /// The command's stable name. Parameters, if the command has any, are in
    /// ``parameters``.
    public var identifier: String {
        switch self {
        case .snap(let action): CommandName.snapPrefix + action.rawValue
        case .restore: CommandName.restore
        case .tile(.frontmostApp): CommandName.tileApp
        case .tile(.allVisible): CommandName.tileAll
        case .tile(.marked): CommandName.tileMarked
        case .tile(.group): CommandName.tileGroup
        case .tile(.apps): CommandName.tileApps
        case .toggleMark: CommandName.toggleMark
        case .clearMarks: CommandName.clearMarks
        case .undoLayout: CommandName.undo
        }
    }

    /// The parameters that, with ``identifier``, describe the command
    /// completely: `group` for a saved group and `apps` for picked apps,
    /// nothing for the others.
    public var parameters: [URLQueryItem] {
        switch self {
        case .tile(.group(let id)):
            [URLQueryItem(name: CommandParameter.group, value: id.uuidString)]
        case .tile(.apps(let bundleIDs)):
            [URLQueryItem(name: CommandParameter.apps, value: bundleIDs.joined(separator: ","))]
        case .snap, .restore, .tile(.frontmostApp), .tile(.allVisible), .tile(.marked), .toggleMark, .clearMarks,
            .undoLayout:
            []
        }
    }

    /// The command named `identifier`, with `parameters`.
    ///
    /// The inverse of ``identifier`` and ``parameters``: for any command,
    /// `RutaCommand(identifier: c.identifier, parameters: c.parameters)` is
    /// `c` again, as long as a `tile-apps` command lists at least one app and
    /// its bundle identifiers are real ones (which never contain a comma).
    ///
    /// Parsing is strict. A parameter the command doesn't take is an error
    /// rather than ignored, so a typo such as `grup=` fails loudly instead of
    /// silently doing something else.
    ///
    /// - Throws: ``CommandParseError`` naming what's wrong.
    public init(identifier: String, parameters: [URLQueryItem] = []) throws(CommandParseError) {
        var reader = try ParameterReader(parameters)
        switch identifier {
        case CommandName.restore: self = .restore
        case CommandName.tileApp: self = .tile(.frontmostApp)
        case CommandName.tileAll: self = .tile(.allVisible)
        case CommandName.tileMarked: self = .tile(.marked)
        case CommandName.tileGroup: self = .tile(.group(try reader.groupID()))
        case CommandName.tileApps: self = .tile(.apps(bundleIDs: try reader.bundleIDs()))
        case CommandName.toggleMark: self = .toggleMark
        case CommandName.clearMarks: self = .clearMarks
        case CommandName.undo: self = .undoLayout
        default:
            guard identifier.hasPrefix(CommandName.snapPrefix),
                let action = SnapAction(rawValue: String(identifier.dropFirst(CommandName.snapPrefix.count)))
            else {
                throw .unknownCommand(identifier)
            }
            self = .snap(action)
        }
        try reader.requireAllRead()
    }
}

/// Why text couldn't be turned into a ``RutaCommand``.
public enum CommandParseError: Error, Hashable, Sendable {
    /// No command has this identifier.
    case unknownCommand(String)
    /// The command needs this parameter, and it's missing.
    case missingParameter(String)
    /// The parameter is there, but its value can't be used: not a UUID, or
    /// an app list with an empty entry.
    case invalidValue(parameter: String, value: String)
    /// The command doesn't take this parameter.
    case unexpectedParameter(String)
    /// The parameter appears more than once, so it's unclear which one counts.
    case repeatedParameter(String)
}

/// The command identifiers, written once so parsing and printing can't drift apart.
private enum CommandName {
    static let snapPrefix = "snap-"
    static let restore = "restore"
    static let tileApp = "tile-app"
    static let tileAll = "tile-all"
    static let tileMarked = "tile-marked"
    static let tileGroup = "tile-group"
    static let tileApps = "tile-apps"
    static let toggleMark = "toggle-mark"
    static let clearMarks = "clear-marks"
    static let undo = "undo"
}

/// The parameter names, written once for the same reason.
private enum CommandParameter {
    static let group = "group"
    static let apps = "apps"
}

/// Hands out a command's parameters by name and remembers which were used,
/// so anything left over can be reported as unexpected.
private struct ParameterReader {
    /// Parameter values by name. A parameter written without a value (`?group`)
    /// has an empty one, which the typed readers reject.
    private var unread: [String: String]

    /// - Throws: ``CommandParseError/repeatedParameter(_:)`` when a name
    ///   appears twice.
    init(_ items: [URLQueryItem]) throws(CommandParseError) {
        var values: [String: String] = [:]
        for item in items {
            guard values[item.name] == nil else { throw .repeatedParameter(item.name) }
            values[item.name] = item.value ?? ""
        }
        unread = values
    }

    /// The `group` parameter as a UUID.
    mutating func groupID() throws(CommandParseError) -> UUID {
        let value = try take(CommandParameter.group)
        guard let id = UUID(uuidString: value) else {
            throw .invalidValue(parameter: CommandParameter.group, value: value)
        }
        return id
    }

    /// The `apps` parameter as bundle identifiers, in the order given.
    ///
    /// Spaces around each one are ignored, since a hand-typed list easily
    /// picks some up. An empty entry (`a,,b`, or no apps at all) is an error:
    /// it's almost certainly a mistake, and tiling "no apps" means nothing.
    mutating func bundleIDs() throws(CommandParseError) -> [String] {
        let value = try take(CommandParameter.apps)
        let bundleIDs = value.split(separator: ",", omittingEmptySubsequences: false).map { entry in
            entry.trimmingCharacters(in: .whitespaces)
        }
        guard bundleIDs.allSatisfy({ !$0.isEmpty }) else {
            throw .invalidValue(parameter: CommandParameter.apps, value: value)
        }
        return bundleIDs
    }

    /// Throws if a parameter was never asked for.
    func requireAllRead() throws(CommandParseError) {
        // Sorted, so the error is the same whatever order the dictionary keeps.
        if let name = unread.keys.sorted().first {
            throw .unexpectedParameter(name)
        }
    }

    private mutating func take(_ name: String) throws(CommandParseError) -> String {
        guard let value = unread.removeValue(forKey: name) else { throw .missingParameter(name) }
        return value
    }
}
