import CryptoKit
import Foundation

/// Decides whether what the config file holds after a file event is news, so
/// each external edit is reported once and Ruta's own saves never are.
///
/// File events don't say who wrote or whether the content changed, and one
/// edit usually raises several (an in-place save truncates, then writes; an
/// atomic save touches the directory and the old file). So the store reads
/// the file after every event and asks this filter, which compares the
/// content with what the store itself last loaded, saved or reported.
///
/// It compares SHA-256 hashes rather than keeping the content around: the
/// hash is all a comparison needs.
struct ConfigChangeFilter: Sendable {
    /// What the store knows the file to hold.
    private enum Baseline: Equatable {
        /// The store hasn't loaded or saved the file yet.
        case unknown
        /// The store's last load found no file, or couldn't read it.
        case nothing
        /// The file held content with this hash.
        case content(SHA256.Digest)
    }

    private var baseline = Baseline.unknown

    /// Records content the store itself just loaded or saved, so file events
    /// it caused aren't reported back.
    ///
    /// - Parameter contents: The file's bytes, or nil when a load found no
    ///   file (or couldn't read it). Then anything that appears later is news,
    ///   because the caller isn't running on the file's content.
    mutating func remember(_ contents: Data?) {
        baseline = contents.map { .content(SHA256.hash(data: $0)) } ?? .nothing
    }

    /// Says whether `contents`, read after a file event, should be reported,
    /// and if so remembers them so the same content isn't reported twice.
    ///
    /// - Returns: False when:
    ///   - The content is what the store last loaded, saved or reported.
    ///   - The store hasn't loaded or saved yet. There's no config to be
    ///     newer than, and its first load will see this content anyway. The
    ///     content becomes the baseline instead.
    ///   - The file is empty. In-place writers truncate the file before
    ///     writing, so empty is almost always a write in progress; the write
    ///     raises another event when it lands. An empty file isn't
    ///     remembered, so the finished write is compared with the real
    ///     baseline.
    mutating func shouldReport(_ contents: Data) -> Bool {
        guard !contents.isEmpty else { return false }
        let hash = SHA256.hash(data: contents)
        switch baseline {
        case .unknown:
            baseline = .content(hash)
            return false
        case .content(hash):  // The same content as the baseline.
            return false
        case .nothing, .content:
            baseline = .content(hash)
            return true
        }
    }
}
