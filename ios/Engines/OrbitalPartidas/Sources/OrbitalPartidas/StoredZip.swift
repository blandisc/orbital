import Foundation
import zlib

/// Un zip sin comprimir («stored»): la TV manda y recibe así las partidas (orbital/saves.py), para no cargar librerías.
public enum StoredZip {
    public enum Failure: Error, Equatable { case damaged, compressed, unsafePath(String) }

    public static func make(_ files: [String: Data]) -> Data {
        var out = Data(), central = Data()
        for name in files.keys.sorted() {
            let body = files[name]!, nameData = Data(name.utf8), offset = UInt32(out.count)
            let crc = body.withUnsafeBytes { UInt32(crc32(0, $0.bindMemory(to: Bytef.self).baseAddress, uInt($0.count))) }
            var local = Data()
            local.le32(0x0403_4b50); local.le16(20); local.le16(0x0800); local.le16(0); local.le16(0); local.le16(0x21)
            local.le32(crc); local.le32(UInt32(body.count)); local.le32(UInt32(body.count))
            local.le16(UInt16(nameData.count)); local.le16(0)
            out.append(local); out.append(nameData); out.append(body)
            var entry = Data()
            entry.le32(0x0201_4b50); entry.le16(20); entry.le16(20); entry.le16(0x0800); entry.le16(0); entry.le16(0)
            entry.le16(0x21); entry.le32(crc); entry.le32(UInt32(body.count)); entry.le32(UInt32(body.count))
            entry.le16(UInt16(nameData.count)); entry.le16(0); entry.le16(0); entry.le16(0); entry.le16(0)
            entry.le32(0); entry.le32(offset)
            central.append(entry); central.append(nameData)
        }
        let start = UInt32(out.count)
        out.append(central)
        var end = Data()
        end.le32(0x0605_4b50); end.le16(0); end.le16(0); end.le16(UInt16(files.count)); end.le16(UInt16(files.count))
        end.le32(UInt32(central.count)); end.le32(start); end.le16(0)
        out.append(end)
        return out
    }

    /// Lee el directorio central (no confía en los encabezados locales) y devuelve cada archivo por su ruta.
    public static func read(_ data: Data) throws -> [String: Data] {
        let bytes = [UInt8](data)
        guard bytes.count >= 22 else { throw Failure.damaged }
        var eocd = -1
        for i in stride(from: bytes.count - 22, through: max(0, bytes.count - 22 - 65_535), by: -1)
        where bytes.u32(i) == 0x0605_4b50 { eocd = i; break }
        guard eocd >= 0 else { throw Failure.damaged }
        let count = Int(bytes.u16(eocd + 10)), size = Int(bytes.u32(eocd + 12)), start = Int(bytes.u32(eocd + 16))
        guard start + size <= eocd else { throw Failure.damaged }
        var files: [String: Data] = [:], p = start
        for _ in 0..<count {
            guard p + 46 <= bytes.count, bytes.u32(p) == 0x0201_4b50 else { throw Failure.damaged }
            let method = bytes.u16(p + 10), crc = bytes.u32(p + 16), csize = Int(bytes.u32(p + 20))
            let usize = Int(bytes.u32(p + 24)), nlen = Int(bytes.u16(p + 28)), elen = Int(bytes.u16(p + 30))
            let clen = Int(bytes.u16(p + 32)), local = Int(bytes.u32(p + 42))
            guard p + 46 + nlen <= bytes.count else { throw Failure.damaged }
            let name = String(decoding: bytes[(p + 46)..<(p + 46 + nlen)], as: UTF8.self)
            p += 46 + nlen + elen + clen
            if name.hasSuffix("/") { continue }
            guard method == 0, csize == usize else { throw Failure.compressed }
            let safe = try PartidaPath.safe(name)
            guard local + 30 <= bytes.count, bytes.u32(local) == 0x0403_4b50 else { throw Failure.damaged }
            let body = local + 30 + Int(bytes.u16(local + 26)) + Int(bytes.u16(local + 28))
            guard body + csize <= bytes.count else { throw Failure.damaged }
            let content = Data(bytes[body..<(body + csize)])
            let check = content.withUnsafeBytes { UInt32(crc32(0, $0.bindMemory(to: Bytef.self).baseAddress, uInt($0.count))) }
            guard check == crc else { throw Failure.damaged }
            files[safe] = content
        }
        return files
    }
}

enum PartidaPath {
    /// Relativa, sin «..» ni unidad: nada de una partida escribe fuera de su carpeta.
    static func safe(_ name: String) throws -> String {
        let parts = name.replacingOccurrences(of: "\\", with: "/").split(separator: "/", omittingEmptySubsequences: false)
        guard !name.isEmpty, !name.hasPrefix("/"), !name.contains(":"),
              parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { throw StoredZip.Failure.unsafePath(name) }
        return parts.joined(separator: "/")
    }
}

private extension Data {
    mutating func le16(_ v: UInt16) { append(UInt8(v & 0xff)); append(UInt8(v >> 8)) }
    mutating func le32(_ v: UInt32) { le16(UInt16(v & 0xffff)); le16(UInt16(v >> 16)) }
}

private extension Array where Element == UInt8 {
    func u16(_ i: Int) -> UInt16 { UInt16(self[i]) | UInt16(self[i + 1]) << 8 }
    func u32(_ i: Int) -> UInt32 { UInt32(u16(i)) | UInt32(u16(i + 2)) << 16 }
}
