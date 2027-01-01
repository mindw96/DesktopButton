import Compression
import Foundation
import zlib

// NSFileCoordinator.forUploading omits empty folders. Stream each entry into a staged ZIP instead.
final class ZIPArchive {
    private let file: FileHandle
    private var directory = Data()
    private var count: UInt16 = 0
    private let tooLarge = FolderOperation.Problem.zipLimit

    init(_ file: FileHandle) { self.file = file }

    private func offset() throws -> UInt32 {
        let position = try file.offset()
        guard position < UInt32.max else { throw tooLarge }
        return UInt32(position)
    }

    func add(_ name: String, source: FileHandle, info: stat) throws {
        let folder = info.st_mode & S_IFMT == S_IFDIR
        let bytes = Data((name + (folder ? "/" : "")).utf8)
        guard !name.contains("\\"), !name.contains(":") else { throw CocoaError(.fileWriteInvalidFileName) }
        guard count < UInt16.max - 1, bytes.count <= UInt16.max,
              info.st_size >= 0, info.st_size < UInt32.max else { throw tooLarge }
        let start = try offset()
        var date = tm()
        var seconds = info.st_mtimespec.tv_sec
        localtime_r(&seconds, &date)
        let year = min(127, max(0, Int(date.tm_year) - 80))
        let day = year << 9 | Int(date.tm_mon + 1) << 5 | Int(date.tm_mday)
        let time = Int(date.tm_hour) << 11 | Int(date.tm_min) << 5 | Int(date.tm_sec / 2)
        let deflate = !folder && info.st_size > 0
        var header = Data()
        header.words(20, 0x800, deflate ? 8 : 0, UInt16(time), UInt16(day))
        var local = Data()
        local.dwords(0x04034b50)
        local.append(header)
        local.dwords(0, 0, 0)
        local.words(UInt16(bytes.count), 0)
        local.append(bytes)
        try file.write(contentsOf: local)
        let dataStart = try offset()
        var checksum: uLong = 0
        var length: UInt32 = 0
        if deflate {
            let filter = try OutputFilter(.compress, using: .zlib) { [file] data in
                if let data { try file.write(contentsOf: data) }
            }
            while let data = try source.read(upToCount: 128 * 1024), !data.isEmpty {
                try Task.checkCancellation()
                guard data.count < UInt32.max - length else { throw tooLarge }
                length += UInt32(data.count)
                checksum = data.withUnsafeBytes {
                    crc32(checksum, $0.bindMemory(to: UInt8.self).baseAddress, UInt32(data.count))
                }
                try filter.write(data)
            }
            try filter.finalize()
            guard length == info.st_size else { throw DesktopAccess.AccessError.changedItem }
        }
        let end = try offset()
        var sizes = Data()
        sizes.dwords(UInt32(checksum), end - dataStart, length)
        try file.seek(toOffset: UInt64(start) + 14)
        try file.write(contentsOf: sizes)
        try file.seek(toOffset: UInt64(end))

        directory.dwords(0x02014b50)
        directory.words(0x0314)
        directory.append(header)
        directory.append(sizes)
        directory.words(UInt16(bytes.count), 0, 0, 0, 0)
        let mode = info.st_mode & (S_IFMT | 0o777)
        directory.dwords(UInt32(mode) << 16 | (folder ? 16 : 0), start)
        directory.append(bytes)
        count += 1
    }

    func finish() throws {
        let position = try offset()
        guard UInt64(position) + UInt64(directory.count) + 22 < UInt32.max else { throw tooLarge }
        let size = UInt32(directory.count)
        directory.dwords(0x06054b50)
        directory.words(0, 0, count, count)
        directory.dwords(size, position)
        directory.words(0)
        try file.write(contentsOf: directory)
        try file.close()
    }
}

private extension Data {
    mutating func words(_ values: UInt16...) {
        for value in values { Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) } }
    }

    mutating func dwords(_ values: UInt32...) {
        for value in values { Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) } }
    }
}
