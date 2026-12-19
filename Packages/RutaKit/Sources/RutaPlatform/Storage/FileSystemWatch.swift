import Dispatch
import Foundation
import System

/// A kernel watch on one file or directory, held open exactly as long as this
/// object lives.
///
/// It wraps a Dispatch file-system source (kqueue's `EVFILT_VNODE`) and the
/// descriptor the source needs. Tying both to one object's lifetime, the way
/// ``NotificationObservation`` does for notification registrations, means an
/// owner stops watching simply by dropping the watch, and can't forget a step:
/// `deinit` cancels the source, and the source's cancel handler closes the
/// descriptor. Dispatch requires that order, because the source may still be
/// using the descriptor until it has been cancelled.
///
/// A watch follows the file it opened (an inode), not the path it was given.
/// See ``identity``.
final class FileSystemWatch {
    /// The file this watch follows. Compare it with the identity of the file
    /// now at the path to learn whether the path still names it.
    let identity: FileIdentity

    private let source: any DispatchSourceFileSystemObject

    /// Opens `url` for event notification only, and starts watching it.
    ///
    /// `onChange` runs on `queue` once as soon as the kernel is watching, then
    /// again after every event in `events`. The first call closes the gap
    /// between asking for a watch and the watch going live, which Dispatch
    /// finishes asynchronously, after `resume()` returns. A caller that reads
    /// the file in `onChange` therefore can't miss a write: a write made
    /// before the watch went live shows up in that first read, and any later
    /// write raises an event.
    ///
    /// - Throws: Why `url` couldn't be opened, for example
    ///   `Errno.noSuchFileOrDirectory`.
    init(
        url: URL,
        events: DispatchSource.FileSystemEvent,
        queue: DispatchQueue,
        onChange: @escaping @Sendable () -> Void
    ) throws(Errno) {
        // O_EVTONLY opens the item only to be told about it, so the watch
        // never stops its volume from being unmounted.
        let descriptor = open(url.path(percentEncoded: false), O_EVTONLY)
        guard descriptor >= 0 else { throw Errno(rawValue: errno) }
        guard let identity = FileIdentity(descriptor: descriptor) else {
            let error = Errno(rawValue: errno)
            close(descriptor)
            throw error
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: events, queue: queue)
        source.setRegistrationHandler(handler: onChange)
        source.setEventHandler(handler: onChange)
        source.setCancelHandler { close(descriptor) }
        self.identity = identity
        self.source = source
        source.resume()
    }

    /// Cancels the source. No new callback starts after this, and Dispatch
    /// then runs the cancel handler, which closes the descriptor.
    deinit {
        source.cancel()
    }
}
