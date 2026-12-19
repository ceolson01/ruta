import Dispatch
import Foundation
import RutaCore
import System
import os

/// Stores ``RutaConfig`` as JSON on disk and reports edits made from outside
/// Ruta, however the editor writes the file.
///
/// ## How edits are noticed
/// Editors save in one of two ways, and each needs its own kernel watch:
/// - **Atomic save** (Ruta itself, most editors): write a new file, then
///   rename it over the old one. Only the *directory* changes: an entry is
///   replaced. A watch on the directory sees it.
/// - **In-place save** (nano, shell redirection, editors with atomic saving
///   turned off): truncate the file, then write to it. No directory entry
///   changes, so only a watch on the *file* sees it.
///
/// So the store watches both. A watch follows the file it opened, not the
/// path, and an atomic save leaves the file watch on the old, replaced file.
/// After every event the store therefore checks which file the path names now
/// and moves the file watch to it (``FileIdentity``). That works whatever order
/// the directory and file events arrive in, and also covers the file being
/// deleted and created again.
///
/// Every event, from either watch, takes the same path: re-read the file and
/// ask ``ConfigChangeFilter`` whether the content is news. One edit raises
/// several events, and events don't say who wrote, so the filter compares
/// content with what the store last loaded, saved or reported. Each external
/// edit is reported once, and Ruta's own saves never echo back.
///
/// ## Lifecycle
/// Create one store per config file. Watching starts lazily, the first time
/// ``externalChanges()`` is called, and holds a descriptor on the directory
/// and one on the file. ``stop()`` shuts down at a moment you choose (when the
/// app quits or replaces the store): it cancels both watches, which closes
/// their descriptors, and ends every change stream. A stopped store still
/// loads and saves but never emits. A store that's simply released does the
/// same cleanup when it's deallocated; the change streams don't keep it alive.
///
/// ## Threading
/// The actor runs on its own serial dispatch queue (a custom executor, like
/// `AXActor`'s thread), and the watches deliver their events to that same
/// queue. So an event handler is already isolated to the store and steps in
/// with `assumeIsolated`, synchronously, in the order the kernel reported. No
/// task hop sits between an event and the store reacting to it, and the
/// blocking file I/O stays off Swift's cooperative thread pool.
public actor FileConfigStore: ConfigStoring {
    /// What the file watch listens for. `.attrib` catches a truncate, which an
    /// in-place writer may do last, after writing shorter content. Reading the
    /// file doesn't raise `.attrib`, so a refresh can't trigger itself.
    ///
    /// Computed rather than stored: `FileSystemEvent` isn't `Sendable`, so a
    /// stored static would be shared mutable state as far as Swift can tell.
    private static var fileEvents: DispatchSource.FileSystemEvent {
        [.write, .extend, .attrib, .delete, .rename]
    }

    private let fileURL: URL
    private let codec: ConfigCodec
    private let broadcaster = AsyncBroadcaster<RutaConfig>()
    private let logger = Logger.ruta(.config)
    /// The serial queue the actor runs on and the watches deliver to. See
    /// "Threading" above.
    private let queue = DispatchSerialQueue(label: "com.curtisolson.Ruta.config", qos: .utility)

    /// Decides whether a read after a file event is an external change.
    private var filter = ConfigChangeFilter()
    /// Watches the file's directory while watching; nil before and after.
    private var directoryWatch: FileSystemWatch?
    /// Watches the file the path names now, if any.
    private var fileWatch: FileSystemWatch?
    private var isStopped = false

    /// Creates a store for the config at `fileURL`. Nothing is read, written
    /// or watched until it's asked for.
    ///
    /// - Parameters:
    ///   - fileURL: The config file. Its directory is created on first save.
    ///   - codec: Injectable so tests can exercise migrations.
    public init(fileURL: URL, codec: ConfigCodec = ConfigCodec()) {
        self.fileURL = fileURL
        self.codec = codec
    }

    /// Ends every change stream. Releasing the store also releases its
    /// watches, and each watch cancels itself, which closes its descriptor.
    deinit {
        broadcaster.finish()
    }

    /// Runs the actor on its own serial queue, the one the file watches
    /// deliver to. See "Threading" above.
    public nonisolated var unownedExecutor: UnownedSerialExecutor {
        queue.asUnownedSerialExecutor()
    }

    /// `~/Library/Application Support/<appName>/config.json`.
    ///
    /// The app passes its bundle name, so a development build ("Ruta Dev") and
    /// the release build ("Ruta") keep separate files.
    public static func defaultFileURL(appName: String) -> URL {
        let supportDirectory =
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support")
        return
            supportDirectory
            .appending(path: appName, directoryHint: .isDirectory)
            .appending(path: "config.json", directoryHint: .notDirectory)
    }

    // MARK: ConfigStoring

    /// Loads, migrates and validates the file. A missing file gives
    /// ``RutaConfig/default``.
    ///
    /// What it read becomes the baseline that file events are compared with,
    /// so call it before relying on ``externalChanges()``.
    ///
    /// - Throws: ``ConfigStoreError/corrupt(reason:)`` when the file isn't a
    ///   usable config, or the underlying error when it can't be read.
    public func load() async throws -> RutaConfig {
        let data: Data?
        do {
            data = try readFile()
        } catch {
            // The caller gets no config from the file, so whatever the file
            // holds once it's readable again is news to it.
            filter.remember(nil)
            throw error
        }
        filter.remember(data)
        guard let data else { return .default }
        return try decode(data)
    }

    /// Writes `config` atomically and remembers it, so the events the save
    /// raises aren't reported as an external change.
    public func save(_ config: RutaConfig) async throws {
        let data = try codec.encode(config)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Events are handled on this actor, and nothing suspends between the
        // write and `remember`, so no event can read the new file before the
        // filter knows it's Ruta's own.
        try data.write(to: fileURL, options: .atomic)
        filter.remember(data)
    }

    /// A new stream of configs written from outside this store. Starts
    /// watching if the store isn't watching yet.
    ///
    /// Each change is relative to what the store last loaded, saved or
    /// reported. A change made after this call returns is never missed, even
    /// though watching starts a moment later: the stream is registered first,
    /// and once the watches are live the store reads the file once to catch
    /// up (see ``FileSystemWatch``).
    public nonisolated func externalChanges() -> AsyncStream<RutaConfig> {
        let stream = broadcaster.stream()
        Task { await startWatching() }
        return stream
    }

    // MARK: Lifecycle

    /// Stops watching, closes both descriptors and ends all streams. Safe to
    /// call more than once. Releasing the store does the same.
    public func stop() {
        isStopped = true
        directoryWatch = nil
        fileWatch = nil
        broadcaster.finish()
    }

    // MARK: Watching

    /// Starts watching the config directory if the store isn't watching yet.
    ///
    /// The file watch isn't made here: the directory watch's first callback,
    /// once it's live, runs ``refresh()``, which makes it.
    func startWatching() {
        guard directoryWatch == nil, !isStopped else { return }
        let directory = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            logger.error("Cannot create config directory: \(error.localizedDescription, privacy: .public)")
            return
        }
        do {
            directoryWatch = try watch(directory, for: .write)
        } catch {
            logger.error("Cannot watch config directory: \(String(describing: error), privacy: .public)")
        }
    }

    /// A watch on `url` whose callbacks run ``refresh()``.
    ///
    /// The callback holds the store weakly: the store owns its watches, so a
    /// strong reference back would keep both alive forever.
    private func watch(_ url: URL, for events: DispatchSource.FileSystemEvent) throws(Errno) -> FileSystemWatch {
        try FileSystemWatch(url: url, events: events, queue: queue) { [weak self] in
            // Watches deliver on `queue`, this actor's executor, so the
            // callback is already isolated to the store.
            self?.assumeIsolated { store in store.refresh() }
        }
    }

    /// Re-reads the file after any watch callback and reports it if it's news.
    ///
    /// Unreadable, missing or corrupt files are logged (corrupt ones once per
    /// distinct content) and skipped, so a half-finished hand edit never
    /// replaces the running config.
    private func refresh() {
        guard !isStopped else { return }
        // Follow first, then read: a write that lands after the read is then
        // always caught by a watch on the right file.
        followFile()
        let contents: Data?
        do {
            contents = try readFile()
        } catch {
            logger.error("Cannot read changed config: \(error.localizedDescription, privacy: .public)")
            return
        }
        guard let contents, filter.shouldReport(contents) else { return }
        do {
            broadcaster.yield(try decode(contents))
        } catch {
            logger.error("Ignoring corrupt external config edit: \(String(describing: error), privacy: .public)")
        }
    }

    /// Moves the file watch to the file the path names now, or drops it when
    /// there's no file. Does nothing when the watch is already on that file.
    private func followFile() {
        let current = FileIdentity(path: fileURL.path(percentEncoded: false))
        guard fileWatch?.identity != current else { return }
        fileWatch = nil  // Cancels the old watch, which closes its descriptor.
        guard current != nil else { return }
        do {
            fileWatch = try watch(fileURL, for: Self.fileEvents)
        } catch .noSuchFileOrDirectory {
            // Deleted again since the check. The directory watch reports it
            // when it comes back.
        } catch {
            logger.error("Cannot watch config file: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: Helpers

    /// The file's contents, or nil when it doesn't exist.
    private func readFile() throws -> Data? {
        do {
            return try Data(contentsOf: fileURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
    }

    /// Runs `data` through the codec, wrapping its error as
    /// ``ConfigStoreError/corrupt(reason:)``.
    private func decode(_ data: Data) throws -> RutaConfig {
        do {
            return try codec.decode(data)
        } catch {
            throw ConfigStoreError.corrupt(reason: String(describing: error))
        }
    }
}
