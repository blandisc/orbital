// La piel de Orbital para los juegos que se juegan dentro (pedido de Fer, 2 dic 2026: «que diga Orbital en vez de Delta»).
// Toma la piel estándar de un núcleo de Delta (su info.json: dónde está cada botón y cada pantalla, en todas las posturas,
// el Duo incluido) y dibuja encima arte propio: los botones de vidrio de CT-A (como las apps de consola) y, en lugar del puntito de menú de
// Delta, la marca «◉ Orbital» bien visible, que abre la pausa de Orbital. Las medidas del tacto no cambian, salvo el botón
// de menú, que crece hasta abarcar la marca.
//
// Uso (lo corre ios/scripts/motor-delta.sh; corre en la Mac):
//   cat vidrio.swift hacer-piel.swift | xcrun swift - <Standard.deltaskin> <salida.deltaskin> <consola gba|gbc|nds>
// (vidrio.swift trae el dibujo de cada pieza, el mismo de las apps de consola).

let args = CommandLine.arguments
guard args.count == 4 else { FileHandle.standardError.write("Uso: hacer-piel <Standard.deltaskin> <salida.deltaskin> <consola>\n".data(using: .utf8)!); exit(1) }
let origen = URL(fileURLWithPath: args[1]), salida = URL(fileURLWithPath: args[2]), consola = args[3]

// MARK: Leer la piel estándar (un zip)

let trabajo = FileManager.default.temporaryDirectory.appendingPathComponent("piel-orbital-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: trabajo, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: trabajo) }
func correr(_ exe: String, _ a: [String], en dir: URL? = nil) {
    let p = Process(); p.executableURL = URL(fileURLWithPath: exe); p.arguments = a
    if let dir { p.currentDirectoryURL = dir }
    try! p.run(); p.waitUntilExit()
    guard p.terminationStatus == 0 else { FileHandle.standardError.write("Falló \(exe) \(a)\n".data(using: .utf8)!); exit(1) }
}
let entrada = trabajo.appendingPathComponent("entrada")
correr("/usr/bin/unzip", ["-q", origen.path, "info.json", "-d", entrada.path])
var info = try JSONSerialization.jsonObject(with: Data(contentsOf: entrada.appendingPathComponent("info.json"))) as! [String: Any]

// MARK: Dibujo

func rect(_ d: Any?) -> CGRect? {
    guard let d = d as? [String: Any], let x = d["x"] as? Double, let y = d["y"] as? Double,
          let w = d["width"] as? Double, let h = d["height"] as? Double else { return nil }
    return CGRect(x: x, y: y, width: w, height: h)
}
func dict(_ r: CGRect) -> [String: Double] { ["x": r.minX, "y": r.minY, "width": r.width, "height": r.height] }

/// El botón de menú como «◉ Orbital»: crece hacia el lado libre sin tocar otro botón ni una pantalla.
func menuGrande(_ r: CGRect, otros: [CGRect], tam: CGSize, aire: CGFloat = aireDelMenu) -> CGRect {
    let alto = max(r.height, min(30, tam.height * 0.09)), ancho = anchoOrbital(alto: alto)
    let y = r.midY - alto / 2
    func libre(_ c: CGRect) -> Bool {
        c.minX >= 2 && c.maxX <= tam.width - 2 && c.minY >= 0 && c.maxY <= tam.height && !otros.contains { $0.insetBy(dx: -aire, dy: -aire).intersects(c) }
    }
    for c in [CGRect(x: r.minX - 4, y: y, width: ancho, height: alto),               // hacia la derecha
              CGRect(x: r.midX - ancho / 2, y: y, width: ancho, height: alto),        // centrado
              CGRect(x: r.maxX + 4 - ancho, y: y, width: ancho, height: alto)] where libre(c) {
        return c
    }
    // Sin lugar junto al de Delta (3 dic: en GBA acostado, el Duo abierto incluido, caía encima del juego): el hueco libre
    // más cercano, primero con «Orbital» escrito y si no solo la marca.
    func distancia(_ c: CGRect) -> CGFloat { hypot(c.midX - r.midX, c.midY - r.midY) }
    for medida in [CGSize(width: ancho, height: alto), CGSize(width: alto, height: alto)] {
        var mejor: CGRect?
        for y in stride(from: 2, through: tam.height - medida.height, by: 2) {
            for x in stride(from: 2, through: tam.width - medida.width - 2, by: 2) {
                let c = CGRect(origin: CGPoint(x: x, y: y), size: medida)
                if libre(c), mejor.map({ distancia(c) < distancia($0) }) ?? true { mejor = c }
            }
        }
        if let mejor { return mejor }
    }
    return CGRect(x: r.midX - alto / 2, y: y, width: alto, height: alto)   // sin ningún hueco: solo la marca, donde estaba
}

/// Dónde se ve el juego dentro de la piel. La estándar de GBA acostada no lo dice (ni `screens` ni `gameScreenFrame`):
/// Delta lo pone en medio, del alto de la piel y con su proporción. En vertical el juego va arriba, fuera de la piel.
func pantallaDelJuego(_ rep: [String: Any], tam: CGSize, acostado: Bool) -> [CGRect] {
    if let marco = rect(rep["gameScreenFrame"]) { return [marco] }
    guard (rep["screens"] as? [[String: Any]] ?? []).isEmpty, acostado,
          let proporcion = ["gba": 240.0 / 160, "gbc": 160.0 / 144][consola] else { return [] }
    let ancho = min(tam.width, tam.height * proporcion), alto = ancho / proporcion
    return [CGRect(x: (tam.width - ancho) / 2, y: (tam.height - alto) / 2, width: ancho, height: alto)]
}

let nombres: [String: String] = ["a": "A", "b": "B", "x": "X", "y": "Y", "l": "L", "r": "R", "start": "Start", "select": "Select"]
/// Los colores de los botones en la consola de verdad (Fer, 8 dic 2026): el Game Boy con A y B magenta, el GBA con A y B
/// morado grisáceo. El DS los traía sin color (gris y negro): va en vidrio.
let colores: [String: [String: UInt32]] = [
    "gbc": ["a": 0xb0245f, "b": 0xb0245f],
    "gba": ["a": 0x6a5ea6, "b": 0x6a5ea6],
]

/// El área de toque mínima de un botón chico (Start, Select, el menú), en puntos de la piel. Apple pide 44 en pantalla; la
/// piel se estira al ancho del iPhone (×1.2 a ×1.4), así que 36 aquí ya son más de 44 allá.
let toqueMinimo: CGFloat = 36

/// Crece el área de toque de un botón chico con `extendedEdges` hasta `toqueMinimo` y hasta cubrir lo que se ve de él
/// (`dibujo`, más 4 de orilla: la cápsula de Start era más ancha que su toque y su orilla no respondía, 4 dic), sin meterse
/// en otro botón. Los bordes de la postura (`base`) cuentan donde el botón no trae los suyos, como en Delta.
func agrandarToque(_ item: inout [String: Any], _ r: CGRect, dibujo: CGRect, base: [String: Double], otros: [CGRect]) {
    var bordes = item["extendedEdges"] as? [String: Double] ?? [:]
    func borde(_ k: String) -> Double { bordes[k] ?? base[k] ?? 0 }
    let quiere = dibujo.insetBy(dx: -4, dy: -4)
    let falta: [String: Double] = [
        "left": max(max(0, toqueMinimo - r.width) / 2, r.minX - quiere.minX) - borde("left"),
        "right": max(max(0, toqueMinimo - r.width) / 2, quiere.maxX - r.maxX) - borde("right"),
        "top": max(max(0, toqueMinimo - r.height) / 2, r.minY - quiere.minY) - borde("top"),
        "bottom": max(max(0, toqueMinimo - r.height) / 2, quiere.maxY - r.maxY) - borde("bottom"),
    ]
    for lado in ["left", "right", "top", "bottom"] where falta[lado]! > 0 {
        var prueba = bordes; prueba[lado] = borde(lado) + falta[lado]!
        let crecida = CGRect(x: r.minX - (prueba["left"] ?? 0), y: r.minY - (prueba["top"] ?? 0),
                             width: r.width + (prueba["left"] ?? 0) + (prueba["right"] ?? 0), height: r.height + (prueba["top"] ?? 0) + (prueba["bottom"] ?? 0))
        if !otros.contains(where: { $0.intersects(crecida) }) { bordes = prueba }
    }
    if !bordes.isEmpty { item["extendedEdges"] = bordes }
}

/// Dibuja una postura dos veces (en reposo y apretada, «_pressed») y devuelve sus botones (el menú agrandado).
func dibujar(_ rep: [String: Any], en url: URL, apretado urlApretado: URL, acostado: Bool, tipo: String) -> [[String: Any]] {
    let tamD = rep["mappingSize"] as! [String: Double]
    let tam = CGSize(width: tamD["width"]!, height: tamD["height"]!)
    let pantallas = (rep["screens"] as? [[String: Any]] ?? []).compactMap { rect($0["outputFrame"]) }
    let juego = pantallas + pantallaDelJuego(rep, tam: tam, acostado: acostado)
    var items = rep["items"] as? [[String: Any]] ?? []
    // Ningún botón se sale de la pantalla (la R del DS en el Duo cerrado salía medio fuera, 8 dic): se recorta lo que sobra.
    let dentro = CGRect(origin: .zero, size: tam)
    for n in items.indices where (items[n]["inputs"] as? [String: String])?["x"] == nil {
        if let r = rect(items[n]["frame"]), !dentro.contains(r) { items[n]["frame"] = dict(r.intersection(dentro)) }
    }
    let marcos = items.compactMap { i -> CGRect? in
        let inputs = i["inputs"] as? [String]
        return inputs == ["menu"] || (i["inputs"] as? [String: String])?["x"] == "touchScreenX" ? nil : rect(i["frame"])
    } + juego
    // El menú crece hasta abarcar «◉ Orbital». Regla (3 dic): nunca tapa el juego; si no cabe fuera, la piel no se arma.
    for (n, item) in items.enumerated() where (item["inputs"] as? [String]) == ["menu"] {
        guard let r = rect(item["frame"]) else { continue }
        var grande = menuGrande(r, otros: marcos, tam: tam)
        // Sin lugar con todo su aire (GBA en el Duo abierto acostado): con el aire de antes, antes que tapar el juego.
        if juego.contains(where: { $0.intersects(grande) }) { grande = menuGrande(r, otros: marcos, tam: tam, aire: 6) }
        if juego.contains(where: { $0.intersects(grande) }) {
            FileHandle.standardError.write("El botón «Orbital» taparía el juego en \(consola) \(Int(tam.width))×\(Int(tam.height))\n".data(using: .utf8)!)
            exit(1)
        }
        items[n]["frame"] = dict(grande)
        // El toque: lo que tocaba el botón de Delta más el botón nuevo, nada más. Los bordes de Delta eran para un botón de
        // 20 y, sobre el de «Orbital», alcanzaban el toque de Start en el DS (4 dic).
        let base = rep["extendedEdges"] as? [String: Double] ?? [:], propios = item["extendedEdges"] as? [String: Double] ?? [:]
        func b(_ k: String) -> CGFloat { CGFloat(propios[k] ?? base[k] ?? 0) }
        let antes = CGRect(x: r.minX - b("left"), y: r.minY - b("top"), width: r.width + b("left") + b("right"), height: r.height + b("top") + b("bottom"))
        // Si el botón nuevo cayó lejos del de Delta (GBA acostado: pasa a la esquina), la unión cruzaría el juego: entonces
        // solo el botón nuevo y una orilla de hasta 8 que no llegue a otro botón.
        var toque = antes.intersects(grande) ? antes.union(grande) : grande
        if !antes.intersects(grande) {
            let vecinos = marcos.filter { !$0.intersects(grande) }
            for (dx0, dy0, dx1, dy1) in [(-1.0, 0.0, 0.0, 0.0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)] {
                var orilla: CGFloat = 8
                while orilla > 0 {
                    let prueba = CGRect(x: toque.minX + dx0 * orilla, y: toque.minY + dy0 * orilla,
                                        width: toque.width - dx0 * orilla + dx1 * orilla, height: toque.height - dy0 * orilla + dy1 * orilla)
                    if !vecinos.contains(where: { $0.intersects(prueba) }) && !juego.contains(where: { $0.intersects(prueba) }) { toque = prueba; break }
                    orilla -= 1
                }
            }
        }
        items[n]["extendedEdges"] = ["left": grande.minX - toque.minX, "right": toque.maxX - grande.maxX,
                                     "top": grande.minY - toque.minY, "bottom": toque.maxY - grande.maxY].mapValues { Double($0) }
    }
    // Ningún otro toque se mete en el botón «Orbital» (en GBA acostado, el borde de R caía encima: 4 dic): se recorta del
    // lado que da al botón.
    let base = rep["extendedEdges"] as? [String: Double] ?? [:]
    func toque(_ i: [String: Any]) -> CGRect? {
        guard let r = rect(i["frame"]) else { return nil }
        let e = i["extendedEdges"] as? [String: Double] ?? [:]
        func b(_ k: String) -> CGFloat { CGFloat(e[k] ?? base[k] ?? 0) }
        return CGRect(x: r.minX - b("left"), y: r.minY - b("top"), width: r.width + b("left") + b("right"), height: r.height + b("top") + b("bottom"))
    }
    if let item = items.first(where: { ($0["inputs"] as? [String]) == ["menu"] }), let f = rect(item["frame"]) {
        let m = item["extendedEdges"] as? [String: Double] ?? [:]
        func em(_ k: String) -> CGFloat { CGFloat(m[k] ?? base[k] ?? 0) }
        let menu = CGRect(x: f.minX - em("left"), y: f.minY - em("top"), width: f.width + em("left") + em("right"), height: f.height + em("top") + em("bottom"))
        for (n, item) in items.enumerated() where (item["inputs"] as? [String]) != ["menu"] {
            guard let r = rect(item["frame"]), !r.intersects(menu) else { continue }
            var bordes = item["extendedEdges"] as? [String: Double] ?? [:]
            func e(_ k: String) -> Double { bordes[k] ?? base[k] ?? 0 }
            let toque = CGRect(x: r.minX - e("left"), y: r.minY - e("top"), width: r.width + e("left") + e("right"), height: r.height + e("top") + e("bottom"))
            guard toque.intersects(menu) else { continue }
            if menu.minY >= r.maxY { bordes["bottom"] = max(0, Double(menu.minY - r.maxY) - 1) }
            else if menu.maxY <= r.minY { bordes["top"] = max(0, Double(r.minY - menu.maxY) - 1) }
            else if menu.minX >= r.maxX { bordes["right"] = max(0, Double(menu.minX - r.maxX) - 1) }
            else if menu.maxX <= r.minX { bordes["left"] = max(0, Double(r.minX - menu.maxX) - 1) }
            items[n]["extendedEdges"] = bordes
        }
    }
    // Los botones chicos crecen su área de toque (sin tocar otro botón).
    for (n, item) in items.enumerated() {
        guard let inputs = item["inputs"] as? [String], [["start"], ["select"], ["menu"]].contains(inputs), let r = rect(item["frame"]) else { continue }
        let dibujo = inputs == ["menu"] ? r : pildoraDentro(r, nombres[inputs[0]]!, toque: toque(item)!)
        // No crece hacia el toque de otro botón (antes solo se fijaba en sus dibujos: Start del DS en el Duo llegaba al menú).
        let ajenos = items.indices.filter { $0 != n }.compactMap { toque(items[$0]) }
        agrandarToque(&items[n], r, dibujo: dibujo, base: base, otros: ajenos)
    }
    // Regla (4 dic): todo lo que se ve de un botón se puede tocar, y ningún toque se mete en el botón «Orbital». Si no, la
    // piel no se arma.
    let menuToque = items.first { ($0["inputs"] as? [String]) == ["menu"] }.flatMap(toque)
    for item in items {
        guard let inputs = item["inputs"] as? [String], let r = rect(item["frame"]), let t = toque(item) else { continue }
        if [["start"], ["select"]].contains(inputs), !t.insetBy(dx: -0.5, dy: -0.5).contains(pildoraDentro(r, nombres[inputs[0]]!, toque: t)) {
            FileHandle.standardError.write("«\(inputs[0])» se ve más grande que su toque en \(consola) \(Int(tam.width))×\(Int(tam.height))\n".data(using: .utf8)!)
            exit(1)
        }
        if inputs != ["menu"], let m = menuToque, t.intersection(m).width > 0.5 && t.intersection(m).height > 0.5 {
            FileHandle.standardError.write("El toque de «\(inputs)» se mete en el de «Orbital» en \(consola) \(Int(tam.width))×\(Int(tam.height))\n".data(using: .utf8)!)
            exit(1)
        }
    }
    for (destino, presionado) in [(url, false), (urlApretado, true)] {
        var caja = CGRect(origin: .zero, size: tam)
        let ctx = CGContext(destino as CFURL, mediaBox: &caja, nil)!
        ctx.beginPDFPage(nil)
        ctx.translateBy(x: 0, y: tam.height); ctx.scaleBy(x: 1, y: -1)   // como la piel: y hacia abajo
        // Parado: negro alrededor del juego, con el hueco de cada pantalla abierto. Acostado: sin fondo (CT-A).
        if !acostado {
            ctx.addRect(caja); for p in pantallas { ctx.addRect(p) }
            ctx.setFillColor(fondoParado); ctx.fillPath(using: .evenOdd)
        }
        for item in items {
            guard let r = rect(item["frame"]) else { continue }
            // Sombra solo si el botón pisa el juego: sobre negro (el DS acostado, las orillas) ensuciaba la pantalla de al lado.
            var v = Vidrio(presionado: presionado, sobreJuego: acostado && juego.contains { $0.intersects(r) })
            if let i = item["inputs"] as? [String], i.count == 1 { v.tinte = colores[consola]?[i[0]] }
            if let d = item["inputs"] as? [String: String] {
                if d["up"] != nil { cruz(ctx, r, v) }           // la cruz; la pantalla táctil del DS no se dibuja
            } else if let inputs = item["inputs"] as? [String] {
                switch inputs {
                case ["menu"]: botonOrbital(ctx, r, v)
                case ["a"], ["b"], ["x"], ["y"]: disco(ctx, r, nombres[inputs[0]]!, v)
                case ["l"], ["r"]: _ = hombro(ctx, r, nombres[inputs[0]]!, izquierda: r.midX < tam.width / 2, v)
                case ["start"], ["select"]: _ = pildora(ctx, r, nombres[inputs[0]]!, v, toque: toque(item))
                default: break   // «a y b juntos» y demás atajos: invisibles, como en Delta
                }
            }
        }
        let v = Vidrio(presionado: presionado)
        if items.isEmpty {   // la tapa del Duo cerrado: solo la marca, sobre negro
            ctx.setFillColor(fondoParado); ctx.fill(caja)
            let lado = min(tam.width, tam.height) * 0.22
            let m = marca(en: CGRect(x: tam.width / 2 - lado / 2, y: tam.height / 2 - lado / 2, width: lado, height: lado))
            ctx.addPath(m.planeta); ctx.setFillColor(v.letra); ctx.fillPath()
            ctx.addPath(m.luna); ctx.setFillColor(luna); ctx.fillPath()
        }
        ctx.endPDFPage(); ctx.closePDF()
    }
    for n in items.indices {
        items[n]["asset"] = nil      // todo va en el fondo
        if let i = items[n]["inputs"] as? [String], [["a"], ["b"], ["x"], ["y"]].contains(i) { items[n]["mask"] = "circle" }
    }
    agrandarToques(&items, tam: tam, minimo: minimoDeToque(tipo: tipo, tam: tam), base: rep["extendedEdges"] as? [String: Double], evitar: juego)
    return items
}

// MARK: El iPhone Duo abierto (7 dic 2026)

// Regla (la misma de las apps de consola, parches/README.md): el control llena la pantalla, también la del Duo abierto. La
// estándar de GBA y GB/GBC no trae acomodo para esa pantalla («inner») y Delta caía al del iPhone: parado, los botones al
// doble de tamaño y el juego angosto con negro a los lados; acostado, la piel de parado encima del juego. Aquí se arma uno:
// los botones se reparten a todo el ancho y el juego crece sin taparlos. El del DS sí viene; su pantalla de arriba crece.
let duoParado = CGSize(width: 669, height: 951)   // la pantalla grande del Duo en puntos (la de Delta para el DS)

/// Escala un botón: su tamaño ×`s`, su centro ×(`sx`, `sy`) (los botones se reparten sin crecer de más).
func escalar(_ item: [String: Any], s: CGFloat, sx: CGFloat, sy: CGFloat) -> [String: Any] {
    var item = item
    if let r = rect(item["frame"]) {
        item["frame"] = dict(CGRect(x: r.midX * sx - r.width * s / 2, y: r.midY * sy - r.height * s / 2, width: r.width * s, height: r.height * s))
    }
    if let e = item["extendedEdges"] as? [String: Double] { item["extendedEdges"] = e.mapValues { $0 * Double(s) } }
    return item
}

/// Parado: el juego (arriba, fuera de la piel) a todo el ancho; el control llena lo que queda debajo, con los botones
/// repartidos a lo ancho y tan grandes como quepan (nunca más que la piel estirada al ancho).
func duoParadoDesde(_ rep: [String: Any], proporcion: CGFloat) -> [String: Any] {
    let tamD = rep["mappingSize"] as! [String: Double]
    let tam = CGSize(width: tamD["width"]!, height: tamD["height"]!)
    let sx = duoParado.width / tam.width
    let s = min(sx, (duoParado.height - duoParado.width / proporcion) / tam.height)
    var nueva = rep
    nueva["mappingSize"] = ["width": Double(duoParado.width), "height": Double(tam.height * s)]
    nueva["items"] = (rep["items"] as? [[String: Any]] ?? []).map { escalar($0, s: s, sx: sx, sy: s) }
    if let e = rep["extendedEdges"] as? [String: Double] { nueva["extendedEdges"] = e.mapValues { $0 * Double(s) } }
    return nueva
}

/// Acostado (como en el iPhone, CT-A): los botones con el tamaño de la piel ajustada a la pantalla, repartidos a lo alto y
/// flotando en las orillas; el juego, lo más grande que quepa con su forma, menos un renglón arriba y abajo para que el botón
/// «Orbital» tenga dónde ir sin taparlo (regla de arriba). Sin esto el juego quedaba en una tira o con la piel de parado encima.
func duoAcostadoDesde(_ rep: [String: Any], proporcion: CGFloat) -> [String: Any] {
    let tamD = rep["mappingSize"] as! [String: Double]
    let tam = CGSize(width: tamD["width"]!, height: tamD["height"]!)
    let lienzo = CGSize(width: duoParado.height, height: duoParado.width)
    let sx = lienzo.width / tam.width, sy = lienzo.height / tam.height, s = min(sx, sy)
    var nueva = rep
    nueva["mappingSize"] = ["width": Double(lienzo.width), "height": Double(lienzo.height)]
    let items = (rep["items"] as? [[String: Any]] ?? []).map { escalar($0, s: s, sx: sx, sy: sy) }
    nueva["items"] = items
    if let e = rep["extendedEdges"] as? [String: Double] { nueva["extendedEdges"] = e.mapValues { $0 * Double(s) } }
    let renglon = min(30, lienzo.height * 0.09) + 12   // el alto del botón «Orbital» (menuGrande) y su aire
    let alto = min(lienzo.height - 2 * renglon, lienzo.width / proporcion), ancho = alto * proporcion
    nueva["gameScreenFrame"] = dict(CGRect(x: (lienzo.width - ancho) / 2, y: (lienzo.height - alto) / 2, width: ancho, height: alto).integral)
    nueva["screens"] = nil
    return nueva
}

/// El DS parado en el Duo (el de Delta): la pantalla de arriba crece con su forma hasta donde empiezan los botones.
func dsParadoMasGrande(_ rep: [String: Any]) -> [String: Any] {
    var rep = rep
    guard var pantallas = rep["screens"] as? [[String: Any]], let arriba = rect(pantallas.first?["outputFrame"]) else { return rep }
    let botones = (rep["items"] as? [[String: Any]] ?? []).compactMap { rect($0["frame"]) }.filter { $0.minY >= arriba.maxY }
    let tope = (botones.map(\.minY).min() ?? duoParado.height) - 8
    let proporcion = arriba.width / arriba.height
    let ancho = min(duoParado.width, (tope - 4) * proporcion), alto = ancho / proporcion
    pantallas[0]["outputFrame"] = dict(CGRect(x: (duoParado.width - ancho) / 2, y: max(4, (tope - alto) / 2), width: ancho, height: alto).integral)
    rep["screens"] = pantallas
    return rep
}

do {
    var reps = info["representations"] as! [String: Any]
    var iphone = reps["iphone"] as! [String: Any]
    if var inner = iphone["inner"] as? [String: Any] {
        if let parado = inner["portrait"] as? [String: Any] { inner["portrait"] = dsParadoMasGrande(parado) }
        iphone["inner"] = inner
    } else if let proporcion = ["gba": 240.0 / 160, "gbc": 160.0 / 144][consola] {
        let base = (iphone["edgeToEdge"] ?? iphone["standard"]) as! [String: Any]
        iphone["inner"] = ["portrait": duoParadoDesde(base["portrait"] as! [String: Any], proporcion: proporcion),
                           "landscape": duoAcostadoDesde(base["landscape"] as! [String: Any], proporcion: proporcion)]
    }
    reps["iphone"] = iphone
    info["representations"] = reps
}

// MARK: Armar la piel nueva

let destino = trabajo.appendingPathComponent("salida")
try FileManager.default.createDirectory(at: destino, withIntermediateDirectories: true)
var reps = info["representations"] as! [String: Any]
reps = reps.filter { $0.key == "iphone" }      // iPad y Mac nunca son Ultra: sin el juego dentro
var iphone = reps["iphone"] as! [String: Any]
for (pantalla, valor) in iphone {
    var posturas = valor as! [String: Any]
    for (postura, valor) in posturas {
        var rep = valor as! [String: Any]
        let archivo = "\(pantalla)_\(postura).pdf"
        rep["items"] = dibujar(rep, en: destino.appendingPathComponent(archivo),
                              apretado: destino.appendingPathComponent(archivo.replacingOccurrences(of: ".pdf", with: "_pressed.pdf")),
                              acostado: postura == "landscape", tipo: pantalla)
        rep["assets"] = ["resizable": archivo]
        rep["translucent"] = nil
        posturas[postura] = rep
    }
    iphone[pantalla] = posturas
}
reps["iphone"] = iphone
info["representations"] = reps
info["name"] = "Orbital"
info["identifier"] = "mx.iracheta.orbital.piel.\(consola)"
info["debug"] = false
try JSONSerialization.data(withJSONObject: info, options: [.prettyPrinted, .sortedKeys]).write(to: destino.appendingPathComponent("info.json"))
try? FileManager.default.removeItem(at: salida)
correr("/usr/bin/zip", ["-qrX", salida.path, "."], en: destino)
print("Piel de Orbital: \(salida.lastPathComponent)")
