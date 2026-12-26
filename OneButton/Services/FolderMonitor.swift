import CoreServices
import Foundation

@MainActor
final class FolderMonitor {
    private var stream: FSEventStreamRef?
    private var source: DispatchSourceFileSystemObject?
    private var watchedPath = ""
    private var pending: Task<Void, Never>?
    private var changed: (() -> Void)?

    // A false result keeps one refresh pending while navigation or a file action finishes.
    func watch(_ folder: URL?, refresh: @escaping @MainActor () -> Bool) {
        stop()
        guard let folder else { return }
        changed = { [weak self] in
            guard let self, self.pending == nil else { return }
            self.pending = Task { [weak self] in
                repeat {
                    do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
                } while !refresh()
                self?.pending = nil
            }
        }

        // Directory-level FSEvents also cover in-place edits of existing files.
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        // FSEvents reports /private/var even when Foundation gives us /var.
        guard let resolved = realpath(folder.path, nil) else { return }
        watchedPath = String(cString: resolved)
        free(resolved)
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagWatchRoot)
        if let events = FSEventStreamCreate(nil, { stream, context, count, paths, flags, _ in
            guard let context else { return }
            MainActor.assumeIsolated {
                let owner = Unmanaged<FolderMonitor>.fromOpaque(context).takeUnretainedValue()
                guard owner.stream == stream else { return }
                let names = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
                for i in 0..<count {
                    if flags[i] & UInt32(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged) != 0
                        || URL(fileURLWithPath: String(cString: names[i]), isDirectory: true).path == owner.watchedPath {
                        owner.changed?()
                        break
                    }
                }
            }
        }, &context, [watchedPath] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.12, flags) {
            FSEventStreamSetDispatchQueue(events, .main)
            if FSEventStreamStart(events) {
                stream = events
                return
            }
            FSEventStreamInvalidate(events)
            FSEventStreamRelease(events)
        }

        // Volumes without event streams can still report changes to directory entries.
        let fd = open(folder.path, O_EVTONLY | O_CLOEXEC)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: [.write, .extend, .attrib, .rename, .delete, .revoke], queue: .main
        )
        source.setCancelHandler { close(fd) }
        source.setEventHandler(handler: changed)
        self.source = source
        source.resume()
    }

    func stop() {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            self.stream = nil
        }
        source?.cancel()
        source = nil
        changed = nil
        pending?.cancel()
        pending = nil
    }

    isolated deinit { stop() }
}
