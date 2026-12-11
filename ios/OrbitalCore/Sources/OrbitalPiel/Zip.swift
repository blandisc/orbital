import Compression
import Foundation

/// Lo justo de zip para las pieles (`.deltaskin`): leer las entradas guardadas o comprimidas (deflate) y escribir sin
/// comprimir. En el iPhone no hay `zip` ni `unzip`, y Delta las lee con cualquiera de los dos métodos.
enum Zip {
    enum Falla: Error { case daniado }

    private static func u16(_ d: Data, _ i: Int) -> Int { Int(d[d.startIndex + i]) | Int(d[d.startIndex + i + 1]) << 8 }
    private static func u32(_ d: Data, _ i: Int) -> Int { u16(d, i) | u16(d, i + 2) << 16 }

    static func leer(_ d: Data) throws -> [String: Data] {
        // El final del directorio central: la firma 0x06054b50, buscada desde el final.
        guard d.count >= 22, let fin = stride(from: d.count - 22, through: max(0, d.count - 65_557), by: -1)
            .first(where: { u32(d, $0) == 0x0605_4b50 }) else { throw Falla.daniado }
        let total = u16(d, fin + 10)
        var p = u32(d, fin + 16)
        var salida: [String: Data] = [:]
        for _ in 0..<total {
            guard p + 46 <= d.count, u32(d, p) == 0x0201_4b50 else { throw Falla.daniado }
            let metodo = u16(d, p + 10), comprimido = u32(d, p + 20), completo = u32(d, p + 24)
            let largoNombre = u16(d, p + 28), extra = u16(d, p + 30), comentario = u16(d, p + 32), local = u32(d, p + 42)
            let nombre = String(decoding: d.subdata(in: d.startIndex + p + 46 ..< d.startIndex + p + 46 + largoNombre), as: UTF8.self)
            p += 46 + largoNombre + extra + comentario
            guard local + 30 <= d.count, u32(d, local) == 0x0403_4b50 else { throw Falla.daniado }
            let inicio = local + 30 + u16(d, local + 26) + u16(d, local + 28)
            guard inicio + comprimido <= d.count else { throw Falla.daniado }
            if nombre.hasSuffix("/") { continue }
            let crudo = d.subdata(in: d.startIndex + inicio ..< d.startIndex + inicio + comprimido)
            switch metodo {
            case 0: salida[nombre] = crudo
            case 8:
                var destino = Data(count: completo)
                let n = destino.withUnsafeMutableBytes { out in
                    crudo.withUnsafeBytes { inp in
                        compression_decode_buffer(out.bindMemory(to: UInt8.self).baseAddress!, completo,
                                                  inp.bindMemory(to: UInt8.self).baseAddress!, comprimido, nil, COMPRESSION_ZLIB)
                    }
                }
                guard n == completo else { throw Falla.daniado }
                salida[nombre] = destino
            default: throw Falla.daniado
            }
        }
        return salida
    }

    private static let tabla: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ d: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for b in d { c = tabla[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFF_FFFF
    }

    static func escribir(_ archivos: [String: Data]) -> Data {
        var cuerpo = Data(), central = Data()
        func le(_ v: Int, _ bytes: Int, en d: inout Data) { for i in 0..<bytes { d.append(UInt8((v >> (8 * i)) & 0xFF)) } }
        for (nombre, datos) in archivos.sorted(by: { $0.key < $1.key }) {
            let n = Data(nombre.utf8), crc = Int(crc32(datos)), offset = cuerpo.count
            le(0x0403_4b50, 4, en: &cuerpo); le(20, 2, en: &cuerpo); le(0x0800, 2, en: &cuerpo); le(0, 2, en: &cuerpo)
            le(0, 2, en: &cuerpo); le(0x21, 2, en: &cuerpo)   // hora y fecha fijas: el mismo archivo da el mismo zip
            le(crc, 4, en: &cuerpo); le(datos.count, 4, en: &cuerpo); le(datos.count, 4, en: &cuerpo)
            le(n.count, 2, en: &cuerpo); le(0, 2, en: &cuerpo); cuerpo.append(n); cuerpo.append(datos)
            le(0x0201_4b50, 4, en: &central); le(20, 2, en: &central); le(20, 2, en: &central); le(0x0800, 2, en: &central)
            le(0, 2, en: &central); le(0, 2, en: &central); le(0x21, 2, en: &central)
            le(crc, 4, en: &central); le(datos.count, 4, en: &central); le(datos.count, 4, en: &central)
            le(n.count, 2, en: &central); le(0, 2, en: &central); le(0, 2, en: &central); le(0, 2, en: &central)
            le(0, 2, en: &central); le(0, 4, en: &central); le(offset, 4, en: &central); central.append(n)
        }
        var fin = Data()
        le(0x0605_4b50, 4, en: &fin); le(0, 2, en: &fin); le(0, 2, en: &fin)
        le(archivos.count, 2, en: &fin); le(archivos.count, 2, en: &fin)
        le(central.count, 4, en: &fin); le(cuerpo.count, 4, en: &fin); le(0, 2, en: &fin)
        return cuerpo + central + fin
    }
}
