import CryptoKit
import Foundation
import os

/// Una partida de esta app y cómo se llama del lado de la TV.
///
/// `id` es el de `config.yaml › saves` en la TV. `folders` dice qué carpeta de la TV corresponde a qué carpeta de aquí
/// (relativas: la de la TV dentro de la partida, la de aquí dentro de `root`). `match` filtra archivos por nombre (por
/// ejemplo, solo los de Pikmin en la tarjeta de memoria). `copies`: carpetas de aquí que se escriben igual que otra
/// (nxnative guarda la misma partida en «save» y «save.work»).
public struct Partida: Sendable {
    public struct Folder: Sendable {
        public let tv: String
        public let here: String
        public init(tv: String, here: String) { self.tv = tv; self.here = here }
    }

    public let id: String
    public let root: URL
    public let folders: [Folder]
    public let copies: [String: String]
    public let match: @Sendable (String) -> Bool

    public init(id: String, root: URL, folders: [Folder], copies: [String: String] = [:],
                match: @escaping @Sendable (String) -> Bool = { _ in true }) {
        self.id = id; self.root = root; self.folders = folders; self.copies = copies; self.match = match
    }

    /// Una partida de un solo archivo junto al juego (los de dentro de Orbital): aquí `guardado` (el DS la llama `.dsv`) y en
    /// la TV `enTV` (`<ROM>.sav`, como la dejan mGBA y melonDS). Antes las dos tenían el nombre de aquí y la de la TV no se
    /// podía poner (13 dic 2026).
    public static func junto(id: String, guardado: URL, enTV: String) -> Partida {
        Partida(id: id, root: guardado.deletingLastPathComponent(), folders: [.init(tv: enTV, here: guardado.lastPathComponent)])
    }

    /// Los archivos de la partida que hay aquí, con el nombre que tienen en la TV. Lee cada archivo entero (una partida de
    /// Switch o de GameCube pesa decenas de MB): quien ya la leyó pasa lo leído, no la vuelve a leer (ronda 6).
    public func read(_ fm: FileManager = .default) throws -> [String: Data] {
        Self.lecturas.sumar(root.path)
        var out: [String: Data] = [:]
        try recorrer(fm) { nombre, url in out[nombre] = try Data(contentsOf: url) }
        return out
    }

    /// Los nombres (los de la TV) de los archivos de la partida que hay aquí, sin leerlos.
    func nombres(_ fm: FileManager = .default) throws -> [String] {
        var out: [String] = []
        try recorrer(fm) { nombre, _ in out.append(nombre) }
        return out
    }

    /// Para las pruebas: cuántas veces se leyó entera cada partida (por su carpeta), de cualquier camino.
    static let lecturas = CuentasDePartida()
    /// Cuántas veces se escribió cada partida (por su carpeta) en este proceso: una lectura hecha antes de una escritura ya
    /// no vale (`Lectura.vigente`; ronda 8: la de antes se mandaba encima de la que se acababa de traer).
    static let escrituras = CuentasDePartida()

    private func recorrer(_ fm: FileManager, _ cada: (String, URL) throws -> Void) throws {
        for folder in folders {
            let base = folder.here.isEmpty ? root : root.appendingPathComponent(folder.here)
            if !isDirectory(base, fm) {  // un archivo suelto (el disco de Xbox) o nada todavía
                if fm.fileExists(atPath: base.path), match(base.lastPathComponent) { try cada(folder.tv, base) }
                continue
            }
            guard let walker = fm.enumerator(at: base, includingPropertiesForKeys: [.isRegularFileKey]) else { continue }
            for case let url as URL in walker {
                guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                      match(url.lastPathComponent) else { continue }
                let rel = String(url.standardizedFileURL.path.dropFirst(base.standardizedFileURL.path.count + 1))
                try cada(folder.tv.isEmpty ? rel : "\(folder.tv)/\(rel)", url)
            }
        }
    }

    /// Pone aquí la partida que llegó de la TV: primero todo a un lado, luego en su lugar; lo de antes que ya no viene se
    /// quita (solo lo que es de esta partida).
    public func write(_ files: [String: Data], _ fm: FileManager = .default) throws {
        defer { Self.escrituras.sumar(root.path) }   // también si falla a medias: lo leído antes ya no vale
        var targets: [(URL, Data)] = []
        for (name, data) in files {
            let name = try PartidaPath.safe(name)
            guard let folder = folders.first(where: { $0.tv.isEmpty || name == $0.tv || name.hasPrefix($0.tv + "/") }) else {
                throw StoredZip.Failure.unsafePath(name)
            }
            let rest = name == folder.tv ? "" : String(name.dropFirst(folder.tv.isEmpty ? 0 : folder.tv.count + 1))
            let here = [folder.here] + copies.filter { $0.value == folder.here }.map(\.key)
            for dir in here {
                let base = dir.isEmpty ? root : root.appendingPathComponent(dir)
                targets.append((rest.isEmpty ? base : base.appendingPathComponent(rest), data))
            }
        }
        let old = try nombres(fm)   // solo los nombres: leerla entera otra vez sobraba (ronda 6)
        let stage = root.appendingPathComponent(".orbital-partida-\(UUID().uuidString)")
        try fm.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stage) }
        var staged: [(URL, URL)] = []
        for (index, (target, data)) in targets.enumerated() {
            let tmp = stage.appendingPathComponent("\(index)")
            try data.write(to: tmp)
            staged.append((tmp, target))
        }
        for name in old where files[name] == nil { try? remove(name, fm) }
        for (tmp, target) in staged {
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: target.path) { _ = try fm.replaceItemAt(target, withItemAt: tmp) } else { try fm.moveItem(at: tmp, to: target) }
        }
    }

    /// Les pone `fecha` a los archivos de esta partida: la de cuando se guardó en la TV, al traerla (así no parece que la
    /// jugaste ahora). Solo los archivos que son de esta partida (`match`), aquí y en sus copias; nunca una carpeta ni lo de
    /// otro juego (una tarjeta de GameCube es de muchos juegos: su fecha es la de todos; tercera revisión del 14 dic 2026).
    public func fechar(_ fecha: Date, _ fm: FileManager = .default) {
        for url in archivos(fm, conCopias: true) { try? fm.setAttributes([.modificationDate: fecha], ofItemAtPath: url.path) }
    }

    /// Los archivos de esta partida que hay aquí (los que `match` acepta), sin carpetas. `conCopias`: también las copias.
    func archivos(_ fm: FileManager = .default, conCopias: Bool = false) -> [URL] {
        var out: [URL] = []
        for folder in folders {
            let dirs = [folder.here] + (conCopias ? copies.filter({ $0.value == folder.here }).map(\.key) : [])
            for dir in dirs {
                let base = dir.isEmpty ? root : root.appendingPathComponent(dir)
                if !isDirectory(base, fm) {
                    if fm.fileExists(atPath: base.path), match(base.lastPathComponent) { out.append(base) }
                    continue
                }
                guard let walker = fm.enumerator(at: base, includingPropertiesForKeys: [.isRegularFileKey]) else { continue }
                for case let url as URL in walker
                where (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true && match(url.lastPathComponent) {
                    out.append(url)
                }
            }
        }
        return out
    }

    private func remove(_ name: String, _ fm: FileManager) throws {
        guard let folder = folders.first(where: { $0.tv.isEmpty || name == $0.tv || name.hasPrefix($0.tv + "/") }) else { return }
        let rest = name == folder.tv ? "" : String(name.dropFirst(folder.tv.isEmpty ? 0 : folder.tv.count + 1))
        for dir in [folder.here] + copies.filter({ $0.value == folder.here }).map(\.key) {
            let base = dir.isEmpty ? root : root.appendingPathComponent(dir)
            try? fm.removeItem(at: rest.isEmpty ? base : base.appendingPathComponent(rest))
        }
    }

    private func isDirectory(_ url: URL, _ fm: FileManager) -> Bool {
        var dir: ObjCBool = false
        return fm.fileExists(atPath: url.path, isDirectory: &dir) && dir.boolValue
    }
}

/// La huella de una partida: la misma que calcula la TV (orbital/saves.py `_hash`), así «igual» quiere decir igual.
public enum PartidaHash {
    public static func of(_ files: [String: Data]) -> String {
        guard !files.isEmpty else { return "" }
        var all = Data()
        for name in files.keys.sorted() {
            all.append(Data(name.utf8)); all.append(0)
            all.append(Data(SHA256.hash(data: files[name]!)))
        }
        return SHA256.hash(data: all).map { String(format: "%02x", $0) }.joined().prefix(32).description
    }

    /// Una partida en blanco: archivos sin nada (solo 0x00 y 0xFF, mezclados o no), como la crea un núcleo al abrir sin
    /// partida, sin contar el reloj del cartucho al final. Nunca viaja encima de una con datos, en ningún sentido (Kirby, 2–12
    /// dic 2026: una de 32 KB en blanco pisó la de la TV). Igual que la TV (`orbital/saves.py › is_blank`; revisión del 14 dic
    /// 2026: aquí solo contaba todo 0x00 o todo 0xFF, y una vacía con el reloj de Pokémon no se veía en blanco).
    public static func enBlanco(_ files: [String: Data]) -> Bool {
        !files.isEmpty && files.values.allSatisfy { sinReloj($0).allSatisfy { $0 == 0x00 || $0 == 0xFF } }
    }

    // reloj-de-la-TV: inicio (copia de `orbital/saves.py › CLOCK_TAILS`; OrbitalCore tiene la misma y una prueba lo compara)
    /// La cola del reloj del cartucho → los tamaños de la partida sin ella: 16 bytes en GBA, 44 o 48 en GB/GBC, 122 en DS.
    static let colasDelReloj: [Int: Set<Int>] = [
        16: tamanosConReloj, 44: tamanosConReloj, 48: tamanosConReloj,
        122: [512, 8 * 1024, 32 * 1024, 64 * 1024, 256 * 1024, 512 * 1024, 1024 * 1024, 2048 * 1024, 4096 * 1024, 8192 * 1024],
    ]
    static let tamanosConReloj: Set<Int> = [512, 2 * 1024, 8 * 1024, 32 * 1024, 64 * 1024, 128 * 1024]
    // reloj-de-la-TV: fin

    /// La partida sin la cola del reloj, si mide como una partida con reloj; si no, tal cual. Solo para «en blanco».
    static func sinReloj(_ datos: Data) -> Data {
        for (cola, tamanos) in colasDelReloj where tamanos.contains(datos.count - cola) { return datos.prefix(datos.count - cola) }
        return datos
    }
}

/// Qué hacer con una partida, comparando la de aquí, la de la TV y la última en que estuvieron de acuerdo.
public enum PartidaPaso: Equatable, Sendable {
    case nada, mandar, traer, preguntar

    public static func decidir(aqui: String, tv: String, acordada: String?) -> PartidaPaso {
        if aqui == tv { return .nada }
        if tv.isEmpty { return .mandar }                  // la TV no tiene: va la de aquí
        if aqui.isEmpty { return .traer }                 // aquí no hay: viene la de la TV
        if tv == acordada { return .mandar }              // solo cambió la de aquí
        if aqui == acordada { return .traer }             // solo cambió la de la TV
        return .preguntar                                 // cambiaron las dos (o nunca se juntaron): E4-A
    }
}

/// Cuántas lecturas enteras o escrituras lleva cada partida (van fuera del hilo principal). Una cuenta por carpeta de
/// partida: no crece más que las partidas de la app.
final class CuentasDePartida: Sendable {
    private let cuentas = OSAllocatedUnfairLock<[String: Int]>(initialState: [:])
    func sumar(_ clave: String) { cuentas.withLock { $0[clave, default: 0] += 1 } }
    func cuantas(_ partida: Partida) -> Int { cuentas.withLock { $0[partida.root.path] ?? 0 } }
}
