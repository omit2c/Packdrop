import Foundation

/// Reads and writes Finder's .DS_Store files.
/// The format was worked out by the ds_store project (MIT, see THIRD-PARTY.md).
///
/// A file is a "buddy" allocator (blocks whose sizes are powers of two) that holds a B-tree of records.
struct DSStore: Equatable {
    enum Value: Hashable {
        case bool(Bool), long(UInt32), short(UInt32), type(String), blob(Data), text(String), date(UInt64), number(UInt64)
    }
    struct Record: Hashable {
        var name: String      // "." is the folder itself
        var code: String      // "Iloc", "bwsp", "icvp", …
        var value: Value
    }
    enum Failure: Error { case notADSStore, tooManyRecords }

    var records: [Record] = []

    subscript(name: String, code: String) -> Value? {
        records.first { $0.name.precomposedStringWithCanonicalMapping == name.precomposedStringWithCanonicalMapping && $0.code == code }?.value
    }

    // MARK: Writing

    /// ponytail: one 4 KB leaf, which is room for our handful of records. Split into several nodes if it ever overflows.
    func data() throws -> Data {
        let sorted = records.sorted { ($0.name.lowercased(), $0.code) < ($1.name.lowercased(), $1.code) }
        var leaf = Data()
        leaf.append(be: UInt32(0))                       // no right-hand child: this is a leaf
        leaf.append(be: UInt32(sorted.count))
        for record in sorted { leaf.append(record.encoded) }
        guard leaf.count <= 4096 else { throw Failure.tooManyRecords }

        // Fixed blocks: header at 0 (32 bytes), tree info at 32 (32), directory at 2048 (2048), leaf at 4096 (4096).
        var info = Data()
        for n in [2, 0, UInt32(sorted.count), 1, 4096] { info.append(be: n) }   // root node, levels, records, nodes, page size

        var directory = Data()
        directory.append(be: UInt32(3)); directory.append(be: UInt32(0))
        let addresses: [UInt32] = [2048 | 11, 32 | 5, 4096 | 12]                // offset | log2(size)
        for i in 0..<256 { directory.append(be: i < 3 ? addresses[i] : 0) }
        directory.append(be: UInt32(1))
        directory.append(4); directory.append(Data("DSDB".utf8)); directory.append(be: UInt32(1))
        for power in 0..<32 {                                                   // what is still free, by block size
            let free: UInt32? = (6...10).contains(power) || (13...30).contains(power) ? 1 << UInt32(power) : nil
            directory.append(be: UInt32(free == nil ? 0 : 1))
            if let free { directory.append(be: free) }
        }

        var file = Data()
        file.append(be: UInt32(1))                                             // not counted in offsets
        file.append(Data("Bud1".utf8))
        for n: UInt32 in [2048, 2048, 2048] { file.append(be: n) }              // directory offset, size, offset
        file.append(Data(count: 16))
        file.append(info.padded(to: 32 + 2048 - 64))
        file.append(directory.padded(to: 2048))
        file.append(leaf.padded(to: 4096))
        return file
    }

    // MARK: Reading

    init(records: [Record] = []) { self.records = records }

    init(data: Data) throws {
        var header = Reader(data)
        guard try header.uint32() == 1, try header.code() == "Bud1" else { throw Failure.notADSStore }
        var directory = Reader(data, at: 4 + Int(try header.uint32()))
        let count = Int(try directory.uint32()); _ = try directory.uint32()
        guard count <= 65536 else { throw Failure.notADSStore }
        var addresses: [UInt32] = []
        for _ in 0..<((count + 255) / 256 * 256) { addresses.append(try directory.uint32()) }
        func block(_ number: UInt32) throws -> Reader {
            guard number < count else { throw Failure.notADSStore }
            return Reader(data, at: 4 + Int(addresses[Int(number)] & ~31))
        }
        var treeInfo: UInt32?
        for _ in 0..<(try directory.uint32()) {
            let name = try directory.bytes(Int(try directory.bytes(1).first!))
            let number = try directory.uint32()
            if name == Data("DSDB".utf8) { treeInfo = number }
        }
        guard let treeInfo else { throw Failure.notADSStore }
        var info = try block(treeInfo)
        var visited = Set<UInt32>(), found: [Record] = []
        func walk(_ number: UInt32, depth: Int = 0) throws {
            guard visited.insert(number).inserted, depth < 32 else { throw Failure.notADSStore }
            var node = try block(number)
            let last = try node.uint32()
            for _ in 0..<(try node.uint32()) {
                if last != 0 { try walk(try node.uint32(), depth: depth + 1) }
                found.append(try node.record())
            }
            if last != 0 { try walk(last, depth: depth + 1) }
        }
        try walk(try info.uint32())
        records = found
    }

    private struct Reader {
        let data: Data; var position: Int
        init(_ data: Data, at position: Int = 0) { self.data = Data(data); self.position = position }
        mutating func bytes(_ count: Int) throws -> Data {
            guard count >= 0, position >= 0, position + count <= data.count else { throw Failure.notADSStore }
            defer { position += count }
            return data.subdata(in: position..<position + count)
        }
        mutating func uint32() throws -> UInt32 { try bytes(4).reduce(0) { $0 << 8 | UInt32($1) } }
        mutating func uint64() throws -> UInt64 { try bytes(8).reduce(0) { $0 << 8 | UInt64($1) } }
        mutating func code() throws -> String { String(decoding: try bytes(4), as: UTF8.self) }
        mutating func text() throws -> String {
            let raw = try bytes(Int(try uint32()) * 2)
            return String(decoding: stride(from: 0, to: raw.count, by: 2).map { UInt16(raw[$0]) << 8 | UInt16(raw[$0 + 1]) }, as: UTF16.self)
        }
        mutating func record() throws -> Record {
            let name = try text(), code = try code()
            let value: Value = switch try self.code() {
            case "bool": .bool(try bytes(1).first != 0)
            case "long": .long(try uint32())
            case "shor": .short(try uint32())
            case "type": .type(try self.code())
            case "blob": .blob(try bytes(Int(try uint32())))
            case "ustr": .text(try text())
            case "dutc": .date(try uint64())
            case "comp": .number(try uint64())
            default: throw Failure.notADSStore
            }
            return Record(name: name, code: code, value: value)
        }
    }
}

private extension DSStore.Record {
    var encoded: Data {
        var out = Data()
        out.append(utf16: name); out.append(Data(code.utf8))
        switch value {
        case .bool(let b): out.append(Data("bool".utf8)); out.append(b ? 1 : 0)
        case .long(let n): out.append(Data("long".utf8)); out.append(be: n)
        case .short(let n): out.append(Data("shor".utf8)); out.append(be: n)
        case .type(let t): out.append(Data("type".utf8)); out.append(Data(t.utf8))
        case .blob(let d): out.append(Data("blob".utf8)); out.append(be: UInt32(d.count)); out.append(d)
        case .text(let s): out.append(Data("ustr".utf8)); out.append(utf16: s)
        case .date(let n): out.append(Data("dutc".utf8)); out.append(be: n)
        case .number(let n): out.append(Data("comp".utf8)); out.append(be: n)
        }
        return out
    }
}

extension Data {
    mutating func append<T: FixedWidthInteger>(be value: T) { Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) } }
    mutating func append(utf16 text: String) {
        append(be: UInt32(text.utf16.count))
        for unit in text.utf16 { append(be: unit) }
    }
    func padded(to size: Int) -> Data { self + Data(count: size - count) }
}
