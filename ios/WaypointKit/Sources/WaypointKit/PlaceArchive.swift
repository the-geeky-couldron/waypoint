// Follows Android's PmtilesReader and VelaNearbyPlaces, which are adapted from PimpinPumpkin/Vela.
// Copyright (C) 2026 Vela contributors. GNU General Public License, version 3 or later; see LICENSE.
// The place data has separate source licences; see docs/wiki/Sources-and-Licensing.md.
import Foundation

public struct TileAddress: Hashable, Sendable {
    public let x: Int, y: Int
    public init(x: Int, y: Int) { self.x = x; self.y = y }

    /// The web map tile holding a coordinate.
    public init(_ point: Coordinate, zoom: Int) {
        let size = Double(1 << zoom), latitude = min(max(point.latitude, -85.05112878), 85.05112878) * .pi / 180
        x = min(max(Int((point.longitude + 180) / 360 * size), 0), (1 << zoom) - 1)
        y = min(max(Int((1 - log(tan(latitude) + 1 / cos(latitude)) / .pi) / 2 * size), 0), (1 << zoom) - 1)
    }

    /// The tiles this many steps away, with everything closer too when `filled`.
    func ring(_ radius: Int, filled: Bool, size: Int) -> [TileAddress] {
        var tiles = [TileAddress]()
        for x in max(0, self.x - radius)...min(size - 1, self.x + radius) {
            for y in max(0, self.y - radius)...min(size - 1, self.y + radius) where filled || max(abs(x - self.x), abs(y - self.y)) == radius {
                tiles.append(TileAddress(x: x, y: y))
            }
        }
        return tiles
    }

    /// The number PMTiles sorts tiles by, along a Hilbert curve.
    func id(zoom: Int) -> UInt64 {
        var total = (0..<zoom).reduce(UInt64(0)) { $0 + (1 << (2 * UInt64($1))) }
        var x = Int64(self.x), y = Int64(self.y), side = (Int64(1) << Int64(zoom)) / 2
        while side > 0 {
            let right: Int64 = x & side > 0 ? 1 : 0, down: Int64 = y & side > 0 ? 1 : 0
            total += UInt64(side * side * ((3 * right) ^ down))
            if down == 0 {
                if right == 1 { x = side - 1 - x; y = side - 1 - y }
                swap(&x, &y)
            }
            side /= 2
        }
        return total
    }
}

/// Protocol buffer and PMTiles numbers, read without ever leaving the data.
struct Varints {
    let bytes: [UInt8]
    var index: Int, end: Int
    private(set) var valid = true

    init(_ bytes: [UInt8], _ range: Range<Int>? = nil) {
        self.bytes = bytes
        index = range?.lowerBound ?? 0
        end = range?.upperBound ?? bytes.count
    }
    var hasMore: Bool { valid && index < end }
    mutating func next() -> UInt64 {
        var value: UInt64 = 0, shift: UInt64 = 0
        while index < end, shift < 64 {
            let byte = bytes[index]
            index += 1
            if shift == 63, byte & 0x7E != 0 { break }
            value |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return value }
            shift += 7
        }
        valid = false
        return 0
    }
    mutating func skip(_ count: Int) { if count <= end - index { index += count } else { valid = false } }
    /// The bytes of a length-delimited field.
    mutating func field() -> Range<Int>? {
        let length = next()
        guard valid, length <= UInt64(end - index) else { valid = false; return nil }
        defer { index += Int(length) }
        return index..<index + Int(length)
    }
    /// The next field's number and kind of value; anything unknown makes the data invalid.
    mutating func tag() -> (field: Int, wire: Int)? {
        let key = next()
        guard valid, key >> 3 < 1 << 29, [0, 1, 2, 5].contains(key & 7) else { valid = false; return nil }
        return (Int(key >> 3), Int(key & 7))
    }
    mutating func skip(wire: Int) {
        switch wire {
        case 0: _ = next()
        case 1: skip(8)
        case 2: _ = field()
        default: skip(4)
        }
    }
}

public enum PlaceArchiveError: Error, Equatable { case unreadable, tooMuchData, noRegion, areaTooLarge, tooManyPlaces }

/// One PMTiles file read in ranges, so only the directory and the tiles needed are downloaded.
actor PlaceArchive {
    typealias Reader = @Sendable (_ offset: UInt64, _ length: Int) async throws -> [UInt8]
    struct Header: Equatable {
        let root: UInt64, rootLength: Int, leaves: UInt64, tiles: UInt64
        let directoryCompression: UInt8, tileCompression: UInt8, minZoom: Int, maxZoom: Int

        init?(_ bytes: [UInt8]) {
            func long(_ at: Int) -> UInt64 { bytes[at..<at + 8].reversed().reduce(0) { $0 << 8 | UInt64($1) } }
            guard bytes.count >= PlaceArchive.headerLength, bytes.starts(with: Array("PMTiles".utf8)), bytes[7] == 3 else { return nil }
            guard long(16) >= 1, long(16) <= UInt64(PlaceArchive.maxDirectory) else { return nil }
            root = long(8); rootLength = Int(long(16)); leaves = long(40); tiles = long(56)
            directoryCompression = bytes[97]; tileCompression = bytes[98]
            minZoom = Int(bytes[100]); maxZoom = Int(bytes[101])
            guard minZoom <= maxZoom, maxZoom <= 22, max(root, leaves, tiles) < 1 << 62 else { return nil }
        }
    }
    struct Entry: Equatable { let id: UInt64, offset: UInt64, length: Int, run: UInt64 }

    static let headerLength = 127
    static let maxDirectory = 16 << 20
    private static let maxTile = 4 << 20, maxUnpacked = 8 << 20, maxEntries = 65_536, maxTiles = 4096, maxBatch = 32 << 20
    /// Tiles this close together are fetched in one request, up to `span` bytes.
    private static let gap: UInt64 = 16 << 10, span: UInt64 = 1 << 20

    private let read: Reader
    private let budget: Int
    private var used = 0
    private var cached: Header?
    private var directories = [UInt64: [Entry]]()

    init(budget: Int = 64 << 20, read: @escaping Reader) { self.budget = budget; self.read = read }

    private func range(_ offset: UInt64, _ length: Int) async throws -> [UInt8] {
        guard length >= 1, length <= budget - used else { throw PlaceArchiveError.tooMuchData }
        used += length
        let bytes = try await read(offset, length)
        guard bytes.count == length else { throw PlaceArchiveError.unreadable }
        return bytes
    }
    func renewBudget() { used = 0 }
    func header() async throws -> Header {
        if let cached { return cached }
        guard let header = Header(try await range(0, Self.headerLength)) else { throw PlaceArchiveError.unreadable }
        cached = header
        return header
    }

    private static func unpack(_ bytes: [UInt8], _ compression: UInt8) throws -> [UInt8] {
        switch compression {
        case 1 where bytes.count <= maxUnpacked: return bytes
        case 2: if let unpacked = Inflate.gunzip(bytes, limit: maxUnpacked) { return unpacked }
        default: break
        }
        throw PlaceArchiveError.unreadable
    }

    private func directory(_ offset: UInt64, _ length: Int, _ compression: UInt8) async throws -> [Entry] {
        if let known = directories[offset] { return known }
        guard length <= Self.maxDirectory else { throw PlaceArchiveError.unreadable }
        let entries = try Self.entries(Self.unpack(try await range(offset, length), compression))
        if directories.count >= 8 { directories.removeAll() }
        directories[offset] = entries
        return entries
    }

    static func entries(_ bytes: [UInt8]) throws -> [Entry] {
        var reader = Varints(bytes)
        let count = reader.next()
        guard reader.valid, count >= 1, count <= UInt64(maxEntries) else { throw PlaceArchiveError.unreadable }
        var id: UInt64 = 0
        let ids = try (0..<count).map { _ in
            let (sum, overflow) = id.addingReportingOverflow(reader.next())
            guard !overflow else { throw PlaceArchiveError.unreadable }
            id = sum
            return id
        }
        let runs = ids.map { _ in reader.next() }, lengths = ids.map { _ in reader.next() }
        var offsets = [UInt64]()
        for index in ids.indices {
            let value = reader.next()
            guard lengths[index] >= 1, lengths[index] <= UInt64(maxDirectory), value > 0 || index > 0, value < 1 << 62 else { throw PlaceArchiveError.unreadable }
            // Zero means straight after the entry before it.
            offsets.append(value > 0 ? value - 1 : offsets[index - 1] + lengths[index - 1])
        }
        guard reader.valid, !reader.hasMore else { throw PlaceArchiveError.unreadable }
        return ids.indices.map { Entry(id: ids[$0], offset: offsets[$0], length: Int(lengths[$0]), run: runs[$0]) }
    }

    private func entry(_ header: Header, _ wanted: UInt64) async throws -> Entry? {
        var offset = header.root, length = header.rootLength
        for _ in 0..<4 {
            let entries = try await directory(offset, length, header.directoryCompression)
            var low = 0, high = entries.count
            while low < high {
                let middle = (low + high) / 2
                if entries[middle].id <= wanted { low = middle + 1 } else { high = middle }
            }
            guard low > 0 else { return nil }
            let found = entries[low - 1]
            if found.run > 0 { return wanted - found.id < found.run ? found : nil }
            offset = header.leaves + found.offset
            length = found.length
        }
        return nil
    }

    /// The tiles this file has among those wanted, unpacked.
    func tiles(_ wanted: [TileAddress], zoom: Int) async throws -> [TileAddress: [UInt8]] {
        let header = try await header()
        guard zoom >= header.minZoom, zoom <= header.maxZoom, wanted.count <= Self.maxTiles else { throw PlaceArchiveError.unreadable }
        var entries = [(TileAddress, Entry)]()
        for tile in wanted {
            try Task.checkCancellation()
            guard let entry = try await entry(header, tile.id(zoom: zoom)) else { continue }
            guard entry.length <= Self.maxTile else { throw PlaceArchiveError.unreadable }
            entries.append((tile, entry))
        }
        entries.sort { $0.1.offset < $1.1.offset }
        var result = [TileAddress: [UInt8]](), total = 0, index = 0
        while index < entries.count {
            let start = entries[index].1.offset
            var end = start + UInt64(entries[index].1.length), next = index + 1
            while next < entries.count, entries[next].1.offset <= end + Self.gap, entries[next].1.offset + UInt64(entries[next].1.length) - start <= Self.span {
                end = max(end, entries[next].1.offset + UInt64(entries[next].1.length))
                next += 1
            }
            let bytes = try await range(header.tiles + start, Int(end - start))
            for (tile, entry) in entries[index..<next] {
                let from = Int(entry.offset - start)
                let unpacked = try Self.unpack(Array(bytes[from..<from + entry.length]), header.tileCompression)
                total += unpacked.count
                guard total <= Self.maxBatch else { throw PlaceArchiveError.tooMuchData }
                result[tile] = unpacked
            }
            index = next
        }
        return result
    }
}
