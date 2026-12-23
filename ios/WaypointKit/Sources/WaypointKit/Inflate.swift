import Foundation

/// Unpacks gzip data without ever growing past a limit, so a hostile file cannot fill the memory.
enum Inflate {
    private struct Bits {
        let bytes: [UInt8]
        var index: Int, held: UInt32 = 0, count = 0
        mutating func take(_ wanted: Int) -> Int? {
            while count < wanted {
                guard index < bytes.count else { return nil }
                held |= UInt32(bytes[index]) << UInt32(count)
                index += 1
                count += 8
            }
            let value = Int(held & ((1 << UInt32(wanted)) - 1))
            held >>= UInt32(wanted)
            count -= wanted
            return value
        }
    }

    /// Canonical Huffman codes: how many there are of each length, and their symbols in order.
    private struct Codes {
        var counts = [Int](repeating: 0, count: 16), symbols = [Int]()
        init?(_ lengths: ArraySlice<Int>) {
            for length in lengths { counts[length] += 1 }
            counts[0] = 0
            var left = 1
            for length in 1...15 {
                left = left * 2 - counts[length]
                if left < 0 { return nil }
            }
            for length in 1...15 { symbols += lengths.indices.filter { lengths[$0] == length }.map { $0 - lengths.startIndex } }
        }
        func next(_ bits: inout Bits) -> Int? {
            var code = 0, first = 0, index = 0
            for length in 1...15 {
                guard let bit = bits.take(1) else { return nil }
                code |= bit
                let count = counts[length]
                if code - count < first { return symbols[index + code - first] }
                index += count
                first = (first + count) << 1
                code <<= 1
            }
            return nil
        }
    }

    private static let lengthBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
    private static let lengthExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    private static let distanceBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577]
    private static let distanceExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
    private static let lengthOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]
    private static let fixed = (Codes(([Int](repeating: 8, count: 144) + [Int](repeating: 9, count: 112) + [Int](repeating: 7, count: 24) + [Int](repeating: 8, count: 8))[...])!,
                                Codes([Int](repeating: 5, count: 30)[...])!)

    static func gunzip(_ data: [UInt8], limit: Int) -> [UInt8]? {
        guard data.count >= 18, data[0] == 0x1F, data[1] == 0x8B, data[2] == 8, data[3] & 0xE0 == 0 else { return nil }
        let flags = data[3]
        var index = 10
        if flags & 4 != 0 { index += 2 + Int(data[10]) + Int(data[11]) << 8 }
        for flag in [UInt8(8), 16] where flags & flag != 0 {
            guard index < data.count, let end = data[index...].firstIndex(of: 0) else { return nil }
            index = end + 1
        }
        if flags & 2 != 0 { index += 2 }
        guard index < data.count, let output = inflate(data, from: index, limit: limit) else { return nil }
        // The last four bytes repeat the length, which catches a cut-off download.
        let expected = data.suffix(4).reversed().reduce(0) { $0 << 8 | Int($1) }
        return output.count & 0xFFFF_FFFF == expected ? output : nil
    }

    private static func inflate(_ data: [UInt8], from start: Int, limit: Int) -> [UInt8]? {
        var bits = Bits(bytes: data, index: start), output = [UInt8]()
        while true {
            guard let last = bits.take(1), let type = bits.take(2) else { return nil }
            switch type {
            case 0:
                bits.held = 0
                bits.count = 0
                guard bits.index + 4 <= data.count else { return nil }
                let length = Int(data[bits.index]) | Int(data[bits.index + 1]) << 8
                guard length == ~(Int(data[bits.index + 2]) | Int(data[bits.index + 3]) << 8) & 0xFFFF else { return nil }
                bits.index += 4
                guard bits.index + length <= data.count, output.count + length <= limit else { return nil }
                output += data[bits.index..<bits.index + length]
                bits.index += length
            case 1: guard block(&bits, &output, fixed.0, fixed.1, limit) else { return nil }
            case 2:
                guard let codes = dynamic(&bits), block(&bits, &output, codes.0, codes.1, limit) else { return nil }
            default: return nil
            }
            if last == 1 { return output }
        }
    }

    private static func dynamic(_ bits: inout Bits) -> (Codes, Codes)? {
        guard let a = bits.take(5), let b = bits.take(5), let c = bits.take(4), a <= 29, b <= 29 else { return nil }
        let literals = a + 257, distances = b + 1
        var lengths = [Int](repeating: 0, count: 19)
        for index in 0..<c + 4 {
            guard let length = bits.take(3) else { return nil }
            lengths[lengthOrder[index]] = length
        }
        guard let codes = Codes(lengths[...]) else { return nil }
        lengths = []
        while lengths.count < literals + distances {
            guard let symbol = codes.next(&bits) else { return nil }
            if symbol < 16 { lengths.append(symbol); continue }
            let (width, base) = symbol == 16 ? (2, 3) : symbol == 17 ? (3, 3) : (7, 11)
            guard let extra = bits.take(width), symbol != 16 || !lengths.isEmpty else { return nil }
            lengths += [Int](repeating: symbol == 16 ? lengths.last! : 0, count: base + extra)
        }
        guard lengths.count == literals + distances, lengths[256] != 0,
              let first = Codes(lengths[..<literals]), let second = Codes(lengths[literals...]) else { return nil }
        return (first, second)
    }

    private static func block(_ bits: inout Bits, _ output: inout [UInt8], _ literals: Codes, _ distances: Codes, _ limit: Int) -> Bool {
        while let symbol = literals.next(&bits) {
            if symbol == 256 { return true }
            if symbol < 256 {
                guard output.count < limit else { return false }
                output.append(UInt8(symbol))
                continue
            }
            guard symbol <= 285, let more = bits.take(lengthExtra[symbol - 257]),
                  let far = distances.next(&bits), far < 30, let further = bits.take(distanceExtra[far]) else { return false }
            let length = lengthBase[symbol - 257] + more, distance = distanceBase[far] + further
            guard distance <= output.count, output.count + length <= limit else { return false }
            for _ in 0..<length { output.append(output[output.count - distance]) }
        }
        return false
    }
}
