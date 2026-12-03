import Foundation

/// Los comandos que preparan memoria de modo rápido: un «M» (escribir un byte, 0x69) por página de 16 KB, ya armados con
/// su suma, para mandarlos en tandas (StikDebug, `makeBulkWriteCommands`). Puro, para probarlo sin iPhone.
public enum Memoria {
    public static let pagina: UInt64 = 16_384
    /// «$M» + 9 cifras + «,1:69» + «#» + 2 de suma.
    public static let largo = 19

    public static func escrituras(desde: UInt64, paginas: Int) -> [UInt8] {
        let hex = Array("0123456789abcdef".utf8)
        var salida = [UInt8]()
        salida.reserveCapacity(paginas * Self.largo)
        var direccion = desde
        for _ in 0..<paginas {
            var cuerpo = Array("M".utf8)
            for corrimiento in stride(from: 32, through: 0, by: -4) { cuerpo.append(hex[Int((direccion >> UInt64(corrimiento)) & 0xf)]) }
            cuerpo += Array(",1:69".utf8)
            let suma = cuerpo.reduce(UInt8(0)) { $0 &+ $1 }
            salida.append(UInt8(ascii: "$"))
            salida += cuerpo
            salida += [UInt8(ascii: "#"), hex[Int(suma >> 4)], hex[Int(suma & 0xf)]]
            direccion += Self.pagina
        }
        return salida
    }
}
