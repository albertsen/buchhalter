import Foundation

/// `Buchhalter.mcpb`, the desktop extension Claude Desktop installs: a zip with a
/// manifest and the app's icon. Its command is the helper inside the running
/// copy of Buchhalter, which takes its texts and version from the app around it,
/// so the extension needs no copy of it and no update when the app changes.
public struct DesktopExtension: Sendable {
    public var helperPath: String
    public var appVersion: String
    /// PNG data.
    public var icon: Data?
    public var locale: Locale

    public init(helperPath: String, appVersion: String, icon: Data? = nil, locale: Locale = .current) {
        self.helperPath = helperPath
        self.appVersion = appVersion
        self.icon = icon
        self.locale = locale
    }

    public static let fileName = "Buchhalter.mcpb"

    var manifest: JSONValue {
        .fields([
            ("manifest_version", .string("0.3")),
            ("name", .string("buchhalter")),
            ("display_name", .string("Buchhalter")),
            ("version", .string(semanticVersion)),
            ("description", .string(AgentMessages(locale: locale).extensionDescription)),
            ("author", .fields([("name", .string("Buchhalter"))])),
            ("icon", icon == nil ? nil : .string("icon.png")),
            ("server", .fields([
                ("type", .string("binary")),
                ("entry_point", .string(helperPath)),
                ("mcp_config", .fields([("command", .string(helperPath)), ("args", .array([]))])),
            ])),
            ("compatibility", .fields([("platforms", .array([.string("darwin")]))])),
        ])
    }

    /// The bytes of the `.mcpb` file.
    public var data: Data {
        var files = [("manifest.json", Data(manifest.encodedString().utf8))]
        if let icon { files.append(("icon.png", icon)) }
        return ZipArchive.stored(files)
    }

    /// The manifest wants three parts; the app's version may have fewer.
    private var semanticVersion: String {
        var parts = appVersion.split(separator: ".").map(String.init)
        while parts.count < 3 { parts.append("0") }
        return parts.joined(separator: ".")
    }
}

/// The little of the zip format a desktop extension needs: files stored without
/// compression, with plain read permissions.
enum ZipArchive {
    static func stored(_ files: [(name: String, data: Data)]) -> Data {
        var archive = Data()
        var directory = Data()
        for (name, data) in files {
            let offset = archive.count
            let nameBytes = Data(name.utf8)
            // The part both headers share: version needed, flags (UTF-8 names),
            // method (stored), time and date (1980-01-01), checksum, both sizes
            // and the lengths of name and extra field.
            var common = Data()
            common.append(little: UInt16(20))
            common.append(little: UInt16(0x0800))
            common.append(little: UInt16(0))
            common.append(little: UInt16(0))
            common.append(little: UInt16(0x0021))
            common.append(little: checksum(data))
            common.append(little: UInt32(data.count))
            common.append(little: UInt32(data.count))
            common.append(little: UInt16(nameBytes.count))
            common.append(little: UInt16(0))

            archive.append(little: UInt32(0x0403_4B50))
            archive.append(common)
            archive.append(nameBytes)
            archive.append(data)

            directory.append(little: UInt32(0x0201_4B50))
            directory.append(little: UInt16(0x0314)) // made on Unix
            directory.append(common)
            directory.append(little: UInt16(0)) // comment length
            directory.append(little: UInt16(0)) // disk
            directory.append(little: UInt16(0)) // internal attributes
            directory.append(little: UInt32(0o100644) << 16)
            directory.append(little: UInt32(offset))
            directory.append(nameBytes)
        }
        let directoryOffset = archive.count
        archive.append(directory)
        archive.append(little: UInt32(0x0605_4B50))
        archive.append(little: UInt16(0)) // this disk
        archive.append(little: UInt16(0)) // the directory's disk
        archive.append(little: UInt16(files.count))
        archive.append(little: UInt16(files.count))
        archive.append(little: UInt32(directory.count))
        archive.append(little: UInt32(directoryOffset))
        archive.append(little: UInt16(0)) // comment length
        return archive
    }

    /// CRC-32 as zip uses it.
    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = (crc >> 1) ^ (0xEDB8_8320 & (0 &- (crc & 1))) }
        }
        return ~crc
    }
}

private extension Data {
    mutating func append<Value: FixedWidthInteger>(little value: Value) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
