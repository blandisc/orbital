import Foundation

/// Fase 7 (1 dic 2026): la actualización y lo descargable de un juego de Switch que bajó Orbital (`updates/` y `dlc/` junto
/// al juego, en la carpeta compartida) quedan instalados en MeloNX como si los hubieras importado, pero sin copiarlos (la de
/// MK8 pesa 5 GB). MeloNX los anota en `Documents/games/<id>/updates.json` y `dlc.json` con rutas relativas a Documentos, y
/// Ryujinx las lee pegándolas a esa carpeta: la ruta a la carpeta compartida va con `..`.
///
/// Lo tuyo manda: una actualización que importaste tú en MeloNX y elegiste se queda elegida, y lo descargable que importaste
/// no se toca. Lo de Orbital que ya no está (Orbital quitó el juego o lo cambió) sale de las listas.
public enum ExtrasDeSwitch {
    /// La ruta de `hasta` vista desde la carpeta `desde` (`../../Shared/AppGroup/…`). Los dos deben existir: así
    /// `resolvingSymlinksInPath` los deja iguales (`/private/var` y `/var` son lo mismo en iOS).
    public static func ruta(desde: URL, hasta: URL) -> String {
        let a = desde.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        let b = hasta.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        var comun = 0
        while comun < min(a.count, b.count), a[comun] == b[comun] { comun += 1 }
        return (Array(repeating: "..", count: a.count - comun) + b[comun...]).joined(separator: "/")
    }

    /// `updates.json` de un juego: las de Orbital en la lista y, si no elegiste otra tuya que siga ahí, la de Orbital elegida
    /// (la de mayor `[v…]`; Orbital manda una) cuando llega nueva. Si ya estaba y la apagaste («ninguna»), se respeta.
    /// `esDeOrbital` reconoce una ruta de la carpeta compartida; `existe`, si el archivo sigue (relativo a Documentos).
    public static func actualizaciones(_ actual: [String: Any]?, deOrbital: [String], esDeOrbital: (String) -> Bool,
                                       existe: (String) -> Bool) -> [String: Any] {
        let antes = (actual?["paths"] as? [String]) ?? []
        let tuyas = antes.filter { !esDeOrbital($0) }
        let elegida = (actual?["selected"] as? String) ?? ""
        let nueva = deOrbital.max { version($0) < version($1) }
        let seQueda = !elegida.isEmpty && !esDeOrbital(elegida) && existe(elegida)
        let apagada = actual != nil && elegida.isEmpty && nueva.map(antes.contains) == true
        let sigue = esDeOrbital(elegida) && deOrbital.contains(elegida)
        let escogida = seQueda || sigue ? elegida : (apagada ? "" : (nueva ?? ""))
        return ["paths": tuyas + deOrbital, "selected": escogida]
    }

    /// Lo que Orbital recuerda de sus extras, aparte de `dlc.json` (MeloNX la reescribe con Codable y borraría lo ajeno):
    /// la huella (tamaño y fecha) de cada uno ya leído, los que Ryujinx no pudo leer (no se reintentan hasta que cambien) y
    /// los que tenías apagados cuando hubo que sacarlos para releerlos. Vive en `games/<id>/orbital-extras.json`.
    public struct Registro: Codable, Equatable, Sendable {
        public var huellas: [String: String] = [:]
        public var fallidos: [String: String] = [:]
        public var apagados: [String] = []
        public init() {}

        public static func leer(en juego: URL) -> Registro {
            (try? Data(contentsOf: juego.appendingPathComponent(archivo))).flatMap { try? JSONDecoder().decode(Registro.self, from: $0) } ?? Registro()
        }

        public func guardar(en juego: URL) {
            try? FileManager.default.createDirectory(at: juego, withIntermediateDirectories: true)
            try? JSONEncoder().encode(self).write(to: juego.appendingPathComponent(Self.archivo), options: .atomic)
        }

        static let archivo = "orbital-extras.json"
    }

    /// `dlc.json` de un juego: lo tuyo igual; de lo de Orbital, lo que ya estaba (con lo que hayas apagado) y lo nuevo con su
    /// lista de contenidos. `leer` es Ryujinx: nil si ahora no se puede intentar (otro hilo, juego corriendo), vacía si no lo
    /// pudo leer. Si Orbital cambió un extra con el mismo nombre, se relee; si no se puede, sale de la lista (sus contenidos
    /// viejos ya no existen: Ryujinx se caería al montarlo) y entra al releerlo, apagado si lo tenías apagado.
    public static func descargables(_ actual: [[String: Any]], deOrbital: [String], esDeOrbital: (String) -> Bool,
                                    registro: inout Registro, huella: (String) -> String? = { _ in nil },
                                    leer: (String) -> [[String: Any]]?) -> [[String: Any]] {
        let ruta = { (d: [String: Any]) in d["path"] as? String ?? "" }
        let encendido = { (d: [String: Any]) in (d["dlc_nca_list"] as? [[String: Any]])?.first?["is_enabled"] as? Bool ?? true }
        var salida: [[String: Any]] = []
        var intentados: Set<String> = []   // leído (o intentado) en esta pasada: un .nsp de GB no se abre dos veces
        for entrada in actual {
            let r = ruta(entrada)
            guard esDeOrbital(r) else { salida.append(entrada); continue }
            guard deOrbital.contains(r) else { continue }
            let ahora = huella(r)
            guard let ahora, let antes = registro.huellas[r], ahora != antes else {
                if let ahora, registro.huellas[r] == nil { registro.huellas[r] = ahora }
                salida.append(entrada); continue
            }
            // Cambió con el mismo nombre.
            intentados.insert(r)
            let leidos = leer(r)
            if let contenidos = leidos, !contenidos.isEmpty {
                var e = entrada
                e["dlc_nca_list"] = contenidos.map { var c = $0; c["is_enabled"] = encendido(entrada); return c }
                registro.huellas[r] = ahora
                salida.append(e)
            } else {
                registro.huellas[r] = nil
                if leidos != nil { registro.fallidos[r] = ahora }   // vacía = no se pudo; nil = ahora no
                if !encendido(entrada), !registro.apagados.contains(r) { registro.apagados.append(r) }
            }
        }
        for nueva in deOrbital where !intentados.contains(nueva) && !salida.contains(where: { ruta($0) == nueva }) {
            let ahora = huella(nueva)
            if let ahora, registro.fallidos[nueva] == ahora { continue }   // ya falló así: no se reintenta hasta que cambie
            guard let contenidos = leer(nueva) else { continue }
            guard !contenidos.isEmpty else { if let ahora { registro.fallidos[nueva] = ahora }; continue }
            let prendido = !registro.apagados.contains(nueva)
            salida.append(["path": nueva, "dlc_nca_list": contenidos.map { var c = $0; c["is_enabled"] = prendido; return c }])
            registro.huellas[nueva] = ahora
            registro.fallidos[nueva] = nil
            registro.apagados.removeAll { $0 == nueva }
        }
        let siguen = Set(deOrbital)
        registro.huellas = registro.huellas.filter { siguen.contains($0.key) }
        registro.fallidos = registro.fallidos.filter { siguen.contains($0.key) }
        registro.apagados = registro.apagados.filter { siguen.contains($0) }
        return salida
    }

    /// Lo de Orbital que quitaste tú en las hojas de MeloNX («Delete»): no vuelve a entrar, y el archivo no se borra
    /// (es de Orbital: lo quita Orbital). Vive junto a `updates.json`, en `games/<id>/orbital-quitados.json`.
    public static func quitados(en juego: URL) -> Set<String> {
        let url = juego.appendingPathComponent("orbital-quitados.json")
        guard let datos = try? Data(contentsOf: url), let lista = try? JSONDecoder().decode([String].self, from: datos) else { return [] }
        return Set(lista)
    }

    public static func anotarQuitado(_ ruta: String, en juego: URL) {
        let todos = quitados(en: juego).union([ruta]).sorted()
        try? FileManager.default.createDirectory(at: juego, withIntermediateDirectories: true)
        try? JSONEncoder().encode(todos).write(to: juego.appendingPathComponent("orbital-quitados.json"), options: .atomic)
    }

    private static func version(_ ruta: String) -> Int {
        guard let r = ruta.range(of: #"\[v(\d+)\]"#, options: [.regularExpression, .caseInsensitive]) else { return -1 }
        return Int(ruta[r].dropFirst(2).dropLast()) ?? -1
    }
}
