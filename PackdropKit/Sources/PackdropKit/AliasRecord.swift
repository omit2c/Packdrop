import Foundation

/// A classic alias to a file on an HFS+ disk image, as Finder expects it in `backgroundImageAlias`.
/// The layout follows the mac_alias project (MIT, see THIRD-PARTY.md).
enum AliasRecord {
    /// - Parameters:
    ///   - path: where the file is below the volume, e.g. `.background/background.tiff`
    ///   - mountPoint: where the volume is mounted now. The alias always says `/Volumes/<volumeName>`.
    static func data(path: String, mountPoint: URL, volumeName: String) throws -> Data {
        let file = mountPoint.appending(path: path), folder = file.deletingLastPathComponent()
        let fileInfo = try FileManager.default.attributesOfItem(atPath: file.path)
        let folderInfo = try FileManager.default.attributesOfItem(atPath: folder.path)
        let volumeInfo = try FileManager.default.attributesOfItem(atPath: mountPoint.path)
        func id(_ info: [FileAttributeKey: Any]) -> UInt32 { (info[.systemFileNumber] as! NSNumber).uint32Value }
        // Seconds since 1904, the HFS epoch.
        func seconds(_ info: [FileAttributeKey: Any]) -> Double { (info[.creationDate] as! Date).timeIntervalSince1970 + 2_082_844_800 }
        let name = file.lastPathComponent, folderName = folder.lastPathComponent
        let volumeDate = seconds(volumeInfo), fileDate = seconds(fileInfo)

        var body = Data()
        body.append(be: UInt16(0))                               // a file
        body.append(pascal: volumeName, size: 28)
        body.append(be: UInt32(volumeDate))
        body.append(Data("H+".utf8))
        body.append(be: UInt16(0))                               // fixed disk
        body.append(be: id(folderInfo))
        body.append(pascal: name, size: 64)
        body.append(be: id(fileInfo))
        body.append(be: UInt32(fileDate))
        body.append(Data(count: 8))                              // creator and type
        body.append(be: Int16(-1)); body.append(be: Int16(-1))   // not relative
        body.append(be: UInt32(0)); body.append(Data(count: 12))

        func tag(_ number: Int16, _ content: Data) {
            body.append(be: number); body.append(be: UInt16(content.count)); body.append(content)
            if content.count % 2 == 1 { body.append(0) }
        }
        func unicode(_ text: String) -> Data {
            var data = Data(); data.append(be: UInt16(text.utf16.count))
            for unit in text.utf16 { data.append(be: unit) }
            return data
        }
        func bigEndian<T: FixedWidthInteger>(_ value: T) -> Data { var data = Data(); data.append(be: value); return data }
        tag(0, Data(folderName.utf8))
        tag(16, bigEndian(UInt64(volumeDate * 65536)))
        tag(17, bigEndian(UInt64(fileDate * 65536)))
        tag(1, bigEndian(id(folderInfo)))
        tag(2, Data("\(volumeName):\(folderName):\0\(name)".utf8))
        tag(14, unicode(name))
        tag(15, unicode(volumeName))
        tag(18, Data("/\(path)".utf8))
        tag(19, Data("/Volumes/\(volumeName)".utf8))
        body.append(be: Int16(-1)); body.append(be: UInt16(0))

        var record = Data(count: 4)
        record.append(be: UInt16(body.count + 8)); record.append(be: UInt16(2))
        return record + body
    }
}

private extension Data {
    /// A length byte and text in a field of fixed size, cut at a character boundary.
    mutating func append(pascal text: String, size: Int) {
        var cut = text
        while cut.utf8.count > size - 1 { cut.removeLast() }
        append(UInt8(cut.utf8.count)); append(Data(cut.utf8)); append(Data(count: size - 1 - cut.utf8.count))
    }
}
