// El dibujo de la piel de Orbital (GBA, GB/GBC y DS dentro de Orbital), sin el armado del zip: lo usa el script de la Mac
// (`cat vidrio.swift piel-dibujo.swift hacer-piel.swift | xcrun swift - …`, desde `motor-delta.sh`). La app ya no lo usa: el
// editor de botones (JC2-A) se quitó el 13 dic 2026.
import CoreGraphics
import Foundation

/// La consola de la piel que se dibuja (gba, gbc, nds): cambia el color de A y B y dónde va el juego en GBA acostado.
var consola = ""
/// Por qué no se armó la última postura (`dibujar` devuelve nil): el botón «Orbital» taparía el juego, o un toque se mete
/// en otro.
var falloDePiel: String?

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
    "gbc": ["a": 0xc8286c, "b": 0xc8286c],
    "gba": ["a": 0x7a68d8, "b": 0x7a68d8],
]

/// El tono de cada consola para el vidrio sin color (la cruz, L y R, Start y Select) (11 dic 2026: «los sigo viendo
/// crudos»). Oscuro: se lee como vidrio ahumado de color, no como pintura. De pie, sobre el cuerpo, va más claro.
let tonos: [String: UInt32] = ["gba": 0x3a3488, "gbc": 0x6a2058, "nds": 0x2c5290]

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
    // En CGFloat y con su tipo escrito: mezclado con los Double de los bordes, el «/ 2» era ambiguo para el Swift de la CI
    // (Xcode 26.3, 11 dic 2026: «ambiguous use of operator '/'»).
    let mitadAncho: CGFloat = max(0, toqueMinimo - r.width) / 2, mitadAlto: CGFloat = max(0, toqueMinimo - r.height) / 2
    let izquierda: CGFloat = max(mitadAncho, r.minX - quiere.minX), derecha: CGFloat = max(mitadAncho, quiere.maxX - r.maxX)
    let arriba: CGFloat = max(mitadAlto, r.minY - quiere.minY), abajo: CGFloat = max(mitadAlto, quiere.maxY - r.maxY)
    let falta: [String: Double] = [
        "left": Double(izquierda) - borde("left"),
        "right": Double(derecha) - borde("right"),
        "top": Double(arriba) - borde("top"),
        "bottom": Double(abajo) - borde("bottom"),
    ]
    for lado in ["left", "right", "top", "bottom"] where falta[lado]! > 0 {
        var prueba = bordes; prueba[lado] = borde(lado) + falta[lado]!
        let crecida = CGRect(x: r.minX - (prueba["left"] ?? 0), y: r.minY - (prueba["top"] ?? 0),
                             width: r.width + (prueba["left"] ?? 0) + (prueba["right"] ?? 0), height: r.height + (prueba["top"] ?? 0) + (prueba["bottom"] ?? 0))
        if !otros.contains(where: { $0.intersects(crecida) }) { bordes = prueba }
    }
    if !bordes.isEmpty { item["extendedEdges"] = bordes }
}

/// Lo que ocupa arriba la isla (y la barra de estado) en un iPhone de pantalla completa, en puntos de pantalla.
let altoDeLaIsla: CGFloat = 62

/// Regla (11 dic 2026, Fer: «siento que se corta un poquito»): de pie, ninguna pantalla del juego entra bajo la isla. La
/// estándar del DS se hizo para la muesca vieja (arriba en 43) y en un 17 Pro la pantalla de arriba quedaba debajo de la isla.
/// Las pantallas bajan y se achican lo justo, sin cambiar su forma ni pasar de donde terminaban.
func sinIsla(_ rep: [String: Any], tipo: String, acostado: Bool) -> [String: Any] {
    guard tipo == "edgeToEdge", !acostado, var pantallas = rep["screens"] as? [[String: Any]],
          let tamD = rep["mappingSize"] as? [String: Double], let ancho = tamD["width"] else { return rep }
    let marcos = pantallas.map { rect($0["outputFrame"]) }
    let llenas = marcos.compactMap { $0 }
    let isla = altoDeLaIsla * CGFloat(ancho) / 402   // el 17 Pro mide 402 de ancho
    guard let arriba = llenas.map(\.minY).min(), let abajo = llenas.map(\.maxY).max(), arriba < isla else { return rep }
    let f = (abajo - isla) / (abajo - arriba)
    for (n, m) in marcos.enumerated() {
        guard let m else { continue }
        let w = m.width * f, h = m.height * f
        pantallas[n]["outputFrame"] = dict(CGRect(x: m.midX - w / 2, y: isla + (m.minY - arriba) * f, width: w, height: h))
    }
    var nuevo = rep; nuevo["screens"] = pantallas
    return nuevo
}

/// Dibuja una postura dos veces (en reposo y apretada, «_pressed») y devuelve sus botones (el menú agrandado).
func dibujar(_ rep: [String: Any], en url: URL, apretado urlApretado: URL, acostado: Bool, tipo: String) -> [[String: Any]]? {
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
    // L y R metidos entre las dos pantallas del DS (el Duo cerrado: 35 de alto entre una y otra) no crecen hacia arriba ni
    // hacia abajo sin tapar el juego. Se van a la orilla de su lado, fuera de las pantallas, si ahí caben con el dedo de
    // ancho sin meterse en lo que no es seguro (el Duo cerrado: 84 a la derecha, cuarta revisión del 14 dic 2026); si no,
    // se quedan entre las pantallas, fuera de lo no seguro, y su toque crece hacia arriba sobre la pantalla que solo se ve
    // (la de arriba del DS, que no se toca): el dibujo nunca la tapa.
    let dedo = minimoDeToque(tipo: tipo, tam: tam, acostado: acostado)
    let lados = ladosNoSeguros(tipo: tipo, tam: tam, acostado: acostado)
    let tactiles = items.compactMap { i -> CGRect? in (i["inputs"] as? [String: String])?["x"] != nil ? rect(i["frame"]) : nil }
    for n in items.indices {
        guard !acostado, let i = items[n]["inputs"] as? [String], i == ["l"] || i == ["r"], let r = rect(items[n]["frame"]), r.height < dedo else { continue }
        let encima = juego.filter { $0.minX < r.maxX && $0.maxX > r.minX && !$0.intersects(r) }
        let arriba = encima.first { abs($0.maxY - r.minY) <= 1 }
        guard arriba != nil || encima.contains(where: { abs($0.minY - r.maxY) <= 1 }) else { continue }
        let izquierda = r.midX < tam.width / 2
        let desde = max(r.minX, lados.izq), hasta = min(r.maxX, tam.width - lados.der)
        let orilla = izquierda
            ? CGRect(x: desde, y: r.minY, width: (encima.map(\.minX).min() ?? r.maxX) - desde, height: r.height)
            : CGRect(x: encima.map(\.maxX).max() ?? r.minX, y: r.minY, width: hasta - (encima.map(\.maxX).max() ?? r.minX), height: r.height)
        if orilla.width >= dedo { items[n]["frame"] = dict(orilla); continue }
        var entre = r
        entre.origin.x = izquierda ? desde : hasta - r.width
        items[n]["frame"] = dict(entre)
        if let arriba, !tactiles.contains(where: { $0.intersects(arriba) }) { items[n]["creceSobre"] = dict(arriba) }
    }
    let marcos = items.compactMap { i -> CGRect? in
        let inputs = i["inputs"] as? [String]
        return inputs == ["menu"] || (i["inputs"] as? [String: String])?["x"] == "touchScreenX" ? nil : rect(i["frame"])
    } + juego
    // El menú crece hasta abarcar «◉ Orbital». Regla (3 dic): nunca tapa el juego; si no cabe fuera, la piel no se arma.
    for (n, item) in items.enumerated() where (item["inputs"] as? [String]) == ["menu"] {
        guard let r = rect(item["frame"]) else { continue }
        // Acostado ya viene en su lugar, arriba al centro (`orbitalArribaAlCentro`): no se mueve.
        let fijo = item["orbitalFijo"] as? Bool == true
        items[n]["orbitalFijo"] = nil
        var grande = fijo ? r : menuGrande(r, otros: marcos, tam: tam)
        // Sin lugar con todo su aire (GBA en el Duo abierto acostado): con el aire de antes, antes que tapar el juego.
        if !fijo, juego.contains(where: { $0.intersects(grande) }) { grande = menuGrande(r, otros: marcos, tam: tam, aire: 6) }
        // Salvo GB y GBA acostados (CL-A, Fer, 15 dic 2026): el juego va a todo lo alto y Orbital flota encima, transparente.
        let flotaSobreElJuego = acostado && (consola == "gba" || consola == "gbc")
        if !flotaSobreElJuego, juego.contains(where: { $0.intersects(grande) }) {
            falloDePiel = "El botón «Orbital» taparía el juego en \(consola) \(Int(tam.width))×\(Int(tam.height))\n"
            return nil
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
            falloDePiel = "«\(inputs[0])» se ve más grande que su toque en \(consola) \(Int(tam.width))×\(Int(tam.height))\n"
            return nil
        }
        if inputs != ["menu"], let m = menuToque, t.intersection(m).width > 0.5 && t.intersection(m).height > 0.5 {
            falloDePiel = "El toque de «\(inputs)» se mete en el de «Orbital» en \(consola) \(Int(tam.width))×\(Int(tam.height))\n"
            return nil
        }
    }
    for (destino, presionado) in [(url, false), (urlApretado, true)] {
        var caja = CGRect(origin: .zero, size: tam)
        let ctx = CGContext(destino as CFURL, mediaBox: &caja, nil)!
        ctx.beginPDFPage(nil)
        ctx.translateBy(x: 0, y: tam.height); ctx.scaleBy(x: 1, y: -1)   // como la piel: y hacia abajo
        // Parado: negro alrededor del juego, con el hueco de cada pantalla abierto, y abajo el cuerpo de la consola (JC-B).
        // Acostado: sin fondo (CT-A).
        var cuerpo: CGRect?
        if !acostado {
            ctx.addRect(caja); for p in pantallas { ctx.addRect(p) }
            ctx.setFillColor(fondoParado); ctx.fillPath(using: .evenOdd)
            if let zona = zonaDelCuerpo(items, juego: juego, tam: tam, tipo: tipo), let color = cuerpos[consola] {
                cuerpoDeConsola(ctx, zona, color: color, huecos: pantallas)
                cuerpo = zona
            }
        }
        for item in items {
            guard let r = rect(item["frame"]) else { continue }
            // Sombra solo si el botón pisa el juego: sobre negro (el DS acostado, las orillas) ensuciaba la pantalla de al lado.
            var v = Vidrio(presionado: presionado, sobreJuego: acostado && juego.contains { $0.intersects(r) },
                           sobreCuerpo: cuerpo?.intersects(r) == true)
            if let i = item["inputs"] as? [String], i.count == 1 { v.tinte = colores[consola]?[i[0]] }
            // Sobre el cuerpo, el tono de la consola más claro: del mismo tono que el cuerpo, la cruz se perdía en él.
            if v.tinte == nil, (item["inputs"] as? [String]) != ["menu"] {
                v.veladura = tonos[consola].map { v.sobreCuerpo ? mezclar($0, 0.32) : $0 }
            }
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
        let v = Vidrio()   // la tapa no se aprieta: igual en las dos (si no, la marca cambiaba de tono)
        if items.isEmpty {   // la tapa del Duo cerrado: solo la marca, sobre negro
            ctx.setFillColor(fondoParado); ctx.fill(caja)
            let lado = min(tam.width, tam.height) * 0.22
            let m = marca(en: CGRect(x: tam.width / 2 - lado / 2, y: tam.height / 2 - lado / 2, width: lado, height: lado))
            ctx.addPath(m.planeta); ctx.setFillColor(v.letra); ctx.fillPath()
            ctx.addPath(m.luna); ctx.setFillColor(luna); ctx.fillPath()
        }
        ctx.endPDFPage(); ctx.closePDF()
    }
    // Delta enciende, al apretar, solo el rectángulo del botón («frame»). Start y Select se dibujan como cápsulas más anchas
    // que ese rectángulo, y apretarlos dejaba un cuadrito claro en medio (Fer, 11 dic 2026). El rectángulo crece hasta
    // abarcar la cápsula y los bordes se recortan lo mismo: se toca exactamente igual que antes.
    for n in items.indices {
        guard let inputs = items[n]["inputs"] as? [String], [["start"], ["select"]].contains(inputs),
              let r = rect(items[n]["frame"]), let t = toque(items[n]) else { continue }
        let u = r.union(pildoraDentro(r, nombres[inputs[0]]!, toque: t))
        items[n]["frame"] = dict(u)
        items[n]["extendedEdges"] = ["left": max(0, u.minX - t.minX), "right": max(0, t.maxX - u.maxX),
                                     "top": max(0, u.minY - t.minY), "bottom": max(0, t.maxY - u.maxY)].mapValues { Double($0) }
    }
    for n in items.indices {
        items[n]["asset"] = nil      // todo va en el fondo
        if let i = items[n]["inputs"] as? [String], [["a"], ["b"], ["x"], ["y"]].contains(i) { items[n]["mask"] = "circle" }
    }
    agrandarToques(&items, tam: tam, minimo: minimoDeToque(tipo: tipo, tam: tam, acostado: acostado), base: rep["extendedEdges"] as? [String: Double], evitar: juego)
    return items
}

/// Dónde va el cuerpo de la consola de pie (JC-B): de lo último del juego para abajo. En el Duo abierto la pantalla es tan
/// alta que el cuerpo ocupaba mucho: ahí es una franja más baja, desde un poco arriba del primer botón. Sin botones (la tapa
/// del Duo cerrado), sin cuerpo.
func zonaDelCuerpo(_ items: [[String: Any]], juego: [CGRect], tam: CGSize, tipo: String) -> CGRect? {
    let botones = items.filter { ($0["inputs"] as? [String: String])?["x"] == nil }.compactMap { rect($0["frame"]) }
    guard let primero = botones.map(\.minY).min() else { return nil }
    // Lo que no es juego de arriba a abajo: el juego que queda arriba de los botones.
    let abajoDelJuego = juego.map(\.maxY).filter { $0 <= primero + 1 }.max() ?? 0
    let tope = tipo == "inner" ? max(abajoDelJuego, primero - 28) : abajoDelJuego
    return CGRect(x: 0, y: tope, width: tam.width, height: tam.height - tope)
}

// MARK: Como Delta (Fer, 13 dic 2026: «la distribución de teclas como Delta»)

// Regla: los botones van donde los pone Delta, en cada postura. En el Duo abierto Delta usa la piel de iPad cuando la consola
// no trae una para esa pantalla (GBA y GB/GBC); la de Orbital hace lo mismo. El DS trae la suya.
let duoParado = CGSize(width: 669, height: 951)   // la pantalla grande del Duo en puntos (la de Delta para el DS)

/// El acomodo del Duo abierto de una consola sin el suyo: el de iPad de Delta, como hace Delta al caer de «inner» a iPad.
func duoComoDelta(_ ipad: [String: Any]) -> [String: Any] { ipad.filter { ["portrait", "landscape"].contains($0.key) } }

/// Regla (Fer, 13 dic 2026: en el DS acostado, «mover el botón de Orbital de la izquierda a arriba en medio»): acostado,
/// «◉ Orbital» va arriba al centro (donde Delta pone su menú en GBA; en el DS, aunque Delta lo ponga abajo) y lo que se ve
/// del juego baja y se achica lo justo para que el botón no lo tape. La pantalla táctil del DS se mueve con su pantalla. Si
/// Delta lo pone en una esquina de arriba (GB/GBC), se queda ahí: el juego no se achica.
///
/// Su toque mide al menos 44 puntos en la pantalla más chica de esa postura (`minimoDeToque`, con el Duo cerrado de lado,
/// 678×466): el botón se ve de su tamaño, centrado en una franja de toque de ese alto, y el juego empieza debajo (revisión
/// del 14 dic 2026: medía unos 35 y estaba pegado a la orilla de arriba).
func orbitalArribaAlCentro(_ rep: [String: Any], tipo: String) -> [String: Any] {
    guard let tamD = rep["mappingSize"] as? [String: Double], let w = tamD["width"], let h = tamD["height"], w > h,
          var items = rep["items"] as? [[String: Any]],
          let n = items.firstIndex(where: { ($0["inputs"] as? [String]) == ["menu"] }),
          let delta = rect(items[n]["frame"]) else { return rep }
    let tam = CGSize(width: w, height: h)
    let alCentro = abs(delta.midX - tam.width / 2) < tam.width / 6 && delta.minY < tam.height / 3
    guard consola == "nds" || alCentro else { return rep }
    let alto = min(30, tam.height * 0.09), ancho = anchoOrbital(alto: alto)
    let toque = max(alto + 8, ceil(minimoDeToque(tipo: tipo, tam: tam)))
    let arriba = floor((toque - alto) / 2), aire: CGFloat = 2
    let boton = CGRect(x: (tam.width - ancho) / 2, y: arriba, width: ancho, height: alto).integral
    let lado = max(6, (toque - ancho) / 2)
    items[n]["frame"] = dict(boton)
    items[n]["extendedEdges"] = ["top": Double(boton.minY), "bottom": Double(toque - boton.maxY), "left": Double(lado), "right": Double(lado)]
    items[n]["orbitalFijo"] = true
    var rep = rep
    let franja = toque + aire
    let zona = CGRect(x: boton.minX - lado, y: 0, width: boton.width + lado * 2, height: franja)   // el toque y su aire
    var pantallas = rep["screens"] as? [[String: Any]] ?? []
    let marcos = pantallas.map { rect($0["outputFrame"]) }
    let juego = marcos.compactMap { $0 }.isEmpty ? pantallaDelJuego(rep, tam: tam, acostado: true) : marcos.compactMap { $0 }
    // CL-A (Fer, 15 dic 2026: «acostado quiero que sea más grande el juego»): en Game Boy y Game Boy Advance el juego va a
    // todo lo alto y Orbital flota encima, transparente; ya no se achica para dejarle su franja. El DS sí la deja.
    let juegoATodoLoAlto = consola == "gba" || consola == "gbc"
    if !juegoATodoLoAlto, let tope = juego.map(\.minY).min(), let fondo = juego.map(\.maxY).max(), tope < franja,
       juego.contains(where: { $0.intersects(zona) }) {
        let f = (fondo - franja) / (fondo - tope)
        func bajar(_ m: CGRect) -> CGRect {
            CGRect(x: tam.width / 2 + (m.minX - tam.width / 2) * f, y: franja + (m.minY - tope) * f, width: m.width * f, height: m.height * f).integral
        }
        if pantallas.isEmpty, let m = juego.first {
            rep["gameScreenFrame"] = dict(bajar(m))
        } else {
            for (i, m) in marcos.enumerated() {
                guard let m else { continue }
                let nuevo = bajar(m)
                pantallas[i]["outputFrame"] = dict(nuevo)
                for k in items.indices where (items[k]["inputs"] as? [String: String])?["x"] == "touchScreenX" && rect(items[k]["frame"]) == m {
                    items[k]["frame"] = dict(nuevo)
                }
            }
            rep["screens"] = pantallas
        }
    }
    rep["items"] = items
    return rep
}

/// Lo que se le hace a una postura de Delta antes de dibujarla, igual en `hacer-piel.swift` y en la prueba de toques
/// (séptima revisión del 14 dic 2026): el DS parado del Duo abierto agranda su pantalla de arriba, de pie ninguna pantalla
/// entra bajo la isla y, acostado, «Orbital» va arriba al centro.
/// CL-A (Fer, 15 dic 2026: «acostado quiero que sea más grande el juego»): en GB y GBA acostados el juego va a todo lo alto,
/// centrado. El GB de Delta traía su lugar del juego chico (322 de ancho en el 17 Pro, de 402 de alto).
func juegoATodoLoAlto(_ rep: [String: Any]) -> [String: Any] {
    guard consola == "gba" || consola == "gbc", let tamD = rep["mappingSize"] as? [String: Double],
          let w = tamD["width"], let h = tamD["height"], w > h else { return rep }
    let tam = CGSize(width: w, height: h)
    var pantallas = rep["screens"] as? [[String: Any]] ?? []
    guard let m = (pantallas.isEmpty ? rect(rep["gameScreenFrame"]) : rect(pantallas[0]["outputFrame"])), m.height < tam.height - 1 else { return rep }
    let ancho = min(tam.width, m.width * tam.height / m.height)
    let lleno = CGRect(x: (tam.width - ancho) / 2, y: 0, width: ancho, height: ancho * m.height / m.width).integral
    var rep = rep
    if pantallas.isEmpty { rep["gameScreenFrame"] = dict(lleno) } else { pantallas[0]["outputFrame"] = dict(lleno); rep["screens"] = pantallas }
    return rep
}

func prepararPostura(_ rep: [String: Any], tipo: String, acostado: Bool, dsDelDuo: Bool) -> [String: Any] {
    var rep = dsDelDuo && !acostado ? dsParadoMasGrande(rep) : rep
    rep = sinIsla(rep, tipo: tipo, acostado: acostado)
    // De pie, Select · Orbital · Start al centro, salvo el DS: su pantalla de abajo se toca.
    if acostado { rep = orbitalArribaAlCentro(juegoATodoLoAlto(rep), tipo: tipo) } else { rep = hombrosSobreSusBotones(rep); if consola != "nds" { rep = selectOrbitalStart(rep, tipo: tipo) } }
    return rep
}

/// Regla (Fer, 15 dic 2026: «Start y Select en el centro y en medio Orbital. Porque en ese lugar Orbital lo vas a picar sin
/// querer con la mano»): de pie, abajo y al centro van Select · «◉ Orbital» · Start, en una fila a la altura de Start y
/// Select de Delta. Lejos de la esquina donde descansa el pulgar. Cada uno conserva su tamaño; entre toques, `aireDelMenu`.
/// Cuánto crecen Select y Start de pie sobre la medida de Delta.
let selectStartCrece: CGFloat = 1.6
func selectOrbitalStart(_ rep: [String: Any], tipo: String) -> [String: Any] {
    guard let tamD = rep["mappingSize"] as? [String: Double], let w = tamD["width"], let h = tamD["height"],
          var items = rep["items"] as? [[String: Any]],
          let m = items.firstIndex(where: { ($0["inputs"] as? [String]) == ["menu"] }),
          let s = items.firstIndex(where: { ($0["inputs"] as? [String]) == ["select"] }),
          let t = items.firstIndex(where: { ($0["inputs"] as? [String]) == ["start"] }),
          let sel0 = rect(items[s]["frame"]), let sta0 = rect(items[t]["frame"]) else { return rep }
    // Más grandes que los de Delta (Fer, 15 dic 2026: «Start y Select un poquito más grandes»): se tocan sin buscarlos.
    func crecer(_ r: CGRect) -> CGRect { r.insetBy(dx: -r.width * (selectStartCrece - 1) / 2, dy: -r.height * (selectStartCrece - 1) / 2) }
    let sel = crecer(sel0), sta = crecer(sta0)
    let tam = CGSize(width: w, height: h)
    // De pie aunque la piel solo mida la zona de botones (más ancha que alta): el toque mínimo y Orbital crecen con la escala.
    let minimo = ceil(minimoDeToque(tipo: tipo, tam: tam, acostado: false))
    let alto = max(30, (minimo * 0.6).rounded()), ancho = anchoOrbital(alto: alto)
    let toque = max(alto + 8, minimo)
    // Lo que se ve de Start y Select (botón y nombre) es más ancho que su marco: se cuenta eso para el aire.
    let vSel = max(medidaPildora(sel, "Select").width, sel.width), vSta = max(medidaPildora(sta, "Start").width, sta.width)
    // Un dedo de aire entre cada uno: el toque de Select y de Start (crece hasta `toque`) no llega al de Orbital.
    let aireIdeal = max(aireDelMenu + 6, (toque - min(vSel, vSta)) / 2 + 4)
    // Si no cabe en el 70 % del ancho (Duo cerrado), se aprieta el aire, sin bajar de `aireDelMenu`.
    let aireQueCabe = (tam.width * 0.7 - vSel - ancho - vSta) / 2
    let aire = max(aireDelMenu, min(aireIdeal, aireQueCabe))
    let fila = vSel + aire + ancho + aire + vSta
    let x0 = (tam.width - fila) / 2
    // Debajo de todo lo demás (la cruceta del Duo abierto quedaba encima de Select), sin salirse de la piel.
    let arriba = items.indices.filter { ![s, t, m].contains($0) }.compactMap { rect(items[$0]["frame"])?.maxY }.max() ?? 0
    let y = min(max(sel.midY, sta.midY, arriba + 4 + max(sel.height, sta.height) / 2), tam.height - max(sel.height, sta.height) / 2)
    let cSel = x0 + vSel / 2, cOrb = x0 + vSel + aire, cSta = cOrb + ancho + aire + vSta / 2
    items[s]["frame"] = dict(CGRect(x: cSel - sel.width / 2, y: y - sel.height / 2, width: sel.width, height: sel.height).integral)
    items[t]["frame"] = dict(CGRect(x: cSta - sta.width / 2, y: y - sta.height / 2, width: sta.width, height: sta.height).integral)
    let boton = CGRect(x: cOrb, y: y - alto / 2, width: ancho, height: alto).integral
    items[m]["frame"] = dict(boton)
    let arribaAbajo = Double(max(0, (toque - alto) / 2))
    items[m]["extendedEdges"] = ["top": arribaAbajo, "bottom": arribaAbajo, "left": 6, "right": 6]
    items[m]["orbitalFijo"] = true
    for k in [s, t] {   // su toque no se mete en el de «Orbital»
        var bordes = items[k]["extendedEdges"] as? [String: Double] ?? [:]
        bordes[k == s ? "right" : "left"] = 0
        items[k]["extendedEdges"] = bordes
    }
    // Lo de arriba (la cruceta, A, B) no baja su toque hasta la fila: Select y Start, ya más grandes, quedaban debajo del toque
    // de la cruceta. Se recorta su orilla de abajo para dejar 2 de aire sobre el toque más alto de la fila.
    let base = rep["extendedEdges"] as? [String: Double] ?? [:]
    func borde(_ k: Int, _ lado: String) -> Double { (items[k]["extendedEdges"] as? [String: Double])?[lado] ?? base[lado] ?? 0 }
    func toqueDe(_ k: Int) -> CGRect? {
        guard let r = rect(items[k]["frame"]) else { return nil }
        let izq: Double = borde(k, "left"), der: Double = borde(k, "right"), arr: Double = borde(k, "top"), aba: Double = borde(k, "bottom")
        let x: Double = Double(r.minX) - izq, y: Double = Double(r.minY) - arr
        let w: Double = Double(r.width) + izq + der, h: Double = Double(r.height) + arr + aba
        return CGRect(x: x, y: y, width: w, height: h)
    }
    let laFila = [s, t, m]
    let filaArriba = laFila.compactMap { rect(items[$0]["frame"]).map { Double($0.minY) } }.min() ?? Double(tam.height)
    let toqueDeLaFila = laFila.compactMap { toqueDe($0).map { Double($0.minY) } }.min() ?? filaArriba
    // 1) Lo de arriba no baja su toque más allá del toque de la fila (ni de su propio dibujo).
    for k in items.indices where !laFila.contains(k) {
        guard let r = rect(items[k]["frame"]), Double(r.maxY) <= filaArriba + 1 else { continue }
        let tope = max(0, toqueDeLaFila - 2 - Double(r.maxY))
        if borde(k, "bottom") > tope {
            var bordes = items[k]["extendedEdges"] as? [String: Double] ?? [:]
            bordes["bottom"] = tope
            items[k]["extendedEdges"] = bordes
        }
    }
    // 2) Y la fila no sube su toque hasta lo de arriba que le queda encima.
    for k in laFila {
        guard let r = rect(items[k]["frame"]), let mio = toqueDe(k) else { continue }
        let otros: [CGRect] = items.indices.filter { !laFila.contains($0) }.compactMap(toqueDe)
        let arribaDeMi: [CGRect] = otros.filter { $0.maxX > mio.minX && $0.minX < mio.maxX && Double($0.maxY) <= Double(r.minY) + 1 }
        let encima: Double? = arribaDeMi.map { Double($0.maxY) }.max()
        if let encima, Double(mio.minY) < encima + 2 {
            var bordes = items[k]["extendedEdges"] as? [String: Double] ?? [:]
            bordes["top"] = max(0.0, Double(r.minY) - encima - 2)
            items[k]["extendedEdges"] = bordes
        }
    }
    var rep = rep
    rep["items"] = items
    return rep
}

/// GBA de pie: L justo arriba de la cruceta y R justo arriba de la A (Fer, 14 dic 2026: «El L y R debería estar más abajo
/// para que esté como Delta. Debería estar arriba de la cruceta y arriba de la A»). La estándar de Delta los trae pegados a
/// la orilla de arriba de la piel, lejos de los dedos. Cada uno se centra sobre su botón, sin salirse de la piel, y su toque
/// queda `aireHombro` arriba del de abajo (Delta aprieta todo lo que está bajo el dedo: no se encima).
let aireHombro = 8.0
func hombrosSobreSusBotones(_ rep: [String: Any]) -> [String: Any] {
    guard consola == "gba", var items = rep["items"] as? [[String: Any]],
          let tamD = rep["mappingSize"] as? [String: Double], let ancho = tamD["width"] else { return rep }
    func marco(_ quien: (Any?) -> Bool) -> CGRect? { items.first { quien($0["inputs"]) }.flatMap { rect($0["frame"]) } }
    guard let cruceta = marco({ ($0 as? [String: String])?["up"] != nil }), let a = marco({ ($0 as? [String]) == ["a"] }) else { return rep }
    let deLaPiel = rep["extendedEdges"] as? [String: Double] ?? [:]
    /// Dónde empieza el toque de un botón (su marco más lo que crece hacia arriba).
    func toqueArriba(_ r: CGRect) -> Double {
        let item = items.first { rect($0["frame"]) == r } ?? [:]
        return Double(r.minY) - ((item["extendedEdges"] as? [String: Double])?["top"] ?? deLaPiel["top"] ?? 0)
    }
    for n in items.indices {
        guard let i = items[n]["inputs"] as? [String], i == ["l"] || i == ["r"], let r = rect(items[n]["frame"]) else { continue }
        let abajo = i == ["l"] ? cruceta : a
        let x = min(max(0, Double(abajo.midX - r.width / 2)), ancho - Double(r.width))
        let y = max(Double(r.minY), toqueArriba(abajo) - aireHombro - Double(r.height))
        items[n]["frame"] = dict(CGRect(x: x, y: y, width: Double(r.width), height: Double(r.height)))
        var bordes = items[n]["extendedEdges"] as? [String: Double] ?? [:]
        bordes["bottom"] = 0   // su toque no baja hasta la cruceta ni la A
        items[n]["extendedEdges"] = bordes
    }
    var rep = rep
    rep["items"] = items
    return rep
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

