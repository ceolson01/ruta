#if DEBUG
    import Foundation
    import RutaCore
    import RutaFeatures
    import RutaPlatform
    import os

    /// Writes the debug dump (``DebugDump``) to `~/Library/Logs/Ruta/windows.json`.
    ///
    /// The dump runs in the command queue (``CommandDispatcher/submit(named:_:)``),
    /// so it describes the windows after every command before it has finished
    /// moving them. The end-to-end tests rely on that: they open a `run` URL,
    /// then a `debug/dump` URL, and read the file.
    ///
    /// The file is written atomically, so a reader never sees half a dump.
    /// Debug builds only, because the dump contains window titles.
    final class DebugDumpWriter {
        /// `~/Library/Logs/Ruta/windows.json`.
        static let fileURL: URL =
            (FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library"))
            .appending(path: "Logs/Ruta/windows.json", directoryHint: .notDirectory)

        /// The concrete service rather than the ``WindowProviding`` port: the
        /// dump also lists the windows Ruta skipped, and why, which only the
        /// Accessibility adapter knows and no use case needs
        /// (``AXWindowService/surveyWindows()``).
        private let windows: AXWindowService
        private let screens: any ScreenProviding
        private let permissions: any AccessibilityAuthorizing
        private let marks: MarkedWindows
        private let dispatcher: CommandDispatcher
        private let logger = Logger.ruta(.app)

        /// A writer that reads through `windows` and these ports, and queues
        /// its work on `dispatcher`.
        init(
            windows: AXWindowService, screens: any ScreenProviding, permissions: any AccessibilityAuthorizing,
            marks: MarkedWindows, dispatcher: CommandDispatcher
        ) {
            self.windows = windows
            self.screens = screens
            self.permissions = permissions
            self.marks = marks
            self.dispatcher = dispatcher
        }

        /// Queues a dump behind any commands already submitted.
        func requestDump() {
            dispatcher.submit(named: "Debug dump") { [weak self] in
                await self?.write()
            }
        }

        private func write() async {
            let dump = await DebugDump.capture(
                windows: windows, screens: screens, permissions: permissions, marks: marks,
                lastResult: dispatcher.lastResult, lastAppliedResult: dispatcher.lastAppliedResult)
            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
                encoder.dateEncodingStrategy = .iso8601
                let data = try encoder.encode(dump)
                try FileManager.default.createDirectory(
                    at: Self.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: Self.fileURL, options: .atomic)
                logger.info("Wrote the debug dump to \(Self.fileURL.path(percentEncoded: false), privacy: .public)")
            } catch {
                logger.error("Cannot write the debug dump: \(String(describing: error), privacy: .public)")
            }
        }
    }
#endif
