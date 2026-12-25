import Foundation

/// Just enough of the zip and gzip formats to open recipe exports. iOS has no public reader for either.
enum ZipArchive {
    /// Stops a damaged or hostile file from filling the phone's memory.
    static let maxFileSize = 100 * 1024 * 1024

    static func isZip(_ data: Data) -> Bool { data.starts(with: [0x50, 0x4B, 0x03, 0x04]) || data.starts(with: [0x50, 0x4B, 0x05, 0x06]) }

    static func files(in data: Data) throws -> [Data] {
        let bytes = ByteReader(data)
        // The list of files is at the end, after an optional comment of up to 65,535 bytes.
        let earliest = max(0, data.count - 22 - 65_535)
        guard data.count >= 22,
              let end = stride(from: data.count - 22, through: earliest, by: -1).first(where: { bytes.uint32(at: $0) == 0x0605_4B50 }),
              let count = bytes.uint16(at: end + 10), var entry = bytes.uint32(at: end + 16)
        else { throw RecipeFiles.Failure.unreadable }

        var files: [Data] = []
        for _ in 0..<count {
            guard bytes.uint32(at: entry) == 0x0201_4B50, let method = bytes.uint16(at: entry + 10),
                  let packedSize = bytes.uint32(at: entry + 20), let size = bytes.uint32(at: entry + 24),
                  let nameLength = bytes.uint16(at: entry + 28), let extraLength = bytes.uint16(at: entry + 30),
                  let commentLength = bytes.uint16(at: entry + 32), let header = bytes.uint32(at: entry + 42),
                  let localNameLength = bytes.uint16(at: header + 26), let localExtraLength = bytes.uint16(at: header + 28),
                  size <= maxFileSize,
                  let packed = bytes.slice(at: header + 30 + localNameLength + localExtraLength, count: packedSize)
            else { throw RecipeFiles.Failure.unreadable }
            if size > 0 {
                switch method {
                case 0: files.append(packed)
                case 8: files.append(try Deflate.unpack(packed))
                default: throw RecipeFiles.Failure.unreadable
                }
            }
            entry += 46 + nameLength + extraLength + commentLength
        }
        return files
    }
}

enum Gzip {
    static func isGzip(_ data: Data) -> Bool { data.starts(with: [0x1F, 0x8B]) }

    static func unpack(_ data: Data) throws -> Data {
        let bytes = ByteReader(data)
        guard data.count > 18, let flags = bytes.uint8(at: 3) else { throw RecipeFiles.Failure.unreadable }
        var start = 10
        if flags & 4 != 0 { start += 2 + (bytes.uint16(at: start) ?? 0) }
        for flag in [8, 16] where flags & flag != 0 {
            while let byte = bytes.uint8(at: start), byte != 0 { start += 1 }
            start += 1
        }
        if flags & 2 != 0 { start += 2 }
        guard let packed = bytes.slice(at: start, count: data.count - start - 8) else { throw RecipeFiles.Failure.unreadable }
        return try Deflate.unpack(packed)
    }
}

private enum Deflate {
    static func unpack(_ data: Data) throws -> Data {
        #if canImport(Compression)
        do {
            return try (data as NSData).decompressed(using: .zlib) as Data
        } catch {
            throw RecipeFiles.Failure.unreadable
        }
        #else
        throw RecipeFiles.Failure.unreadable
        #endif
    }
}

/// Little-endian reads that return nil past the end instead of crashing.
private struct ByteReader {
    private let data: Data

    init(_ data: Data) { self.data = data }

    func uint8(at offset: Int) -> Int? { slice(at: offset, count: 1)?.first.map(Int.init) }
    func uint16(at offset: Int) -> Int? { number(at: offset, count: 2) }
    func uint32(at offset: Int) -> Int? { number(at: offset, count: 4) }

    func slice(at offset: Int, count: Int) -> Data? {
        guard offset >= 0, count >= 0, offset <= data.count, count <= data.count - offset else { return nil }
        let start = data.startIndex + offset
        return data[start..<start + count]
    }

    private func number(at offset: Int, count: Int) -> Int? {
        slice(at: offset, count: count)?.reversed().reduce(0) { $0 << 8 | Int($1) }
    }
}
