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

    /// `dlc.json` de un juego: lo tuyo igual; de lo de Orbital, lo que ya estaba (con lo que hayas apagado) y lo nuevo con su
    /// lista de contenidos (`leer`, de Ryujinx; si no la pudo leer, entra la próxima vez).
    public static func descargables(_ actual: [[String: Any]], deOrbital: [String], esDeOrbital: (String) -> Bool,
                                    leer: (String) -> [[String: Any]]) -> [[String: Any]] {
        let ruta = { (d: [String: Any]) in d["path"] as? String ?? "" }
        var salida = actual.filter { !esDeOrbital(ruta($0)) || deOrbital.contains(ruta($0)) }
        for nueva in deOrbital where !salida.contains(where: { ruta($0) == nueva }) {
            let contenidos = leer(nueva)
            if !contenidos.isEmpty { salida.append(["path": nueva, "dlc_nca_list": contenidos]) }
        }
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
