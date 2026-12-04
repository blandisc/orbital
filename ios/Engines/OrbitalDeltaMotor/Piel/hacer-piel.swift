// La piel de Orbital para los juegos que se juegan dentro (pedido de Fer, 2 dic 2026: «que diga Orbital en vez de Delta»).
// Toma la piel estándar de un núcleo de Delta (su info.json: dónde está cada botón y cada pantalla, en todas las posturas,
// el Duo incluido) y dibuja encima arte propio: los botones de vidrio de CT-A (como las apps de consola) y, en lugar del puntito de menú de
// Delta, la marca «◉ Orbital» bien visible, que abre la pausa de Orbital. Las medidas del tacto no cambian, salvo el botón
// de menú, que crece hasta abarcar la marca.
//
// Uso (lo corre ios/scripts/motor-delta.sh; corre en la Mac):
//   xcrun swift hacer-piel.swift <Standard.deltaskin> <salida.deltaskin> <consola gba|gbc|nds>
import AppKit
import CoreGraphics
import CoreText
import Foundation

let args = CommandLine.arguments
guard args.count == 4 else { FileHandle.standardError.write("Uso: hacer-piel <Standard.deltaskin> <salida.deltaskin> <consola>\n".data(using: .utf8)!); exit(1) }
let origen = URL(fileURLWithPath: args[1]), salida = URL(fileURLWithPath: args[2]), consola = args[3]

// Colores de Orbital (OrbitalCore/DesignTokens.swift): grafito, papel y el turquesa de la luna.
func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}
// CT-A (Fernando, 3 dic 2026: «me gusta más el tipo minimalista»): los mismos botones que en las apps de consola
// (piel-transparente.swift): vidrio apenas claro con borde claro y su letra en papel, sin placa de grafito. Parado, el
// juego arriba y los botones abajo sobre negro; acostado, nada de fondo: los botones flotan sobre el juego y Orbital les
// pone la transparencia de «Qué tanto se ven» (Ajustes para jugar).
let fondoParado = rgb(0x070708)    // ink-1000
let boton = rgb(0xf5f4f0, 0.16)
let botonBorde = rgb(0xf5f4f0, 0.55)
let letra = rgb(0xf5f4f0, 0.92)    // papel
let letraTenue = rgb(0xf5f4f0, 0.6)
let luna = rgb(0x5fd6c6)           // teal-300, la luna de la marca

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

/// La marca (planeta con anillo y luna) en la caja de 32 de DS.Brand, como scripts/orbital_mark_path.swift.
func marca(en caja: CGRect) -> (planeta: CGPath, luna: CGPath) {
    let s = caja.height / 32, cx = caja.minX, cy = caja.minY
    let center = 16.0, planetR = 7.2, ringR = 14.51, tilt = -18.8 * Double.pi / 180
    func p(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: cx + (center + x * cos(tilt) - y * sin(tilt)) * s, y: cy + (center + x * sin(tilt) + y * cos(tilt)) * s)
    }
    let (outer, inner, gap, moonR, planetW) = (4.96, 2.34, 1.8, 1.98, 2.8)
    let ring = CGMutablePath(); let c = 0.55 * ringR
    ring.move(to: p(-ringR, 0))
    ring.addCurve(to: p(ringR, 0), control1: p(-c, outer / 0.75), control2: p(c, outer / 0.75))
    ring.addCurve(to: p(-ringR, 0), control1: p(c, inner / 0.75), control2: p(-c, inner / 0.75))
    ring.closeSubpath()
    let o = CGPoint(x: cx + center * s, y: cy + center * s)
    let circle = CGPath(ellipseIn: CGRect(x: o.x - planetR * s, y: o.y - planetR * s, width: 2 * planetR * s, height: 2 * planetR * s), transform: nil)
    let hole = ring.copy(strokingWithWidth: gap * s, lineCap: .round, lineJoin: .round, miterLimit: 10).union(ring)
    let planet = circle.copy(strokingWithWidth: planetW * s, lineCap: .butt, lineJoin: .miter, miterLimit: 10).subtracting(hole).union(ring)
    let k = planetR / 160, t = -49 * Double.pi / 180
    let m = p(570 * cos(t) * k, 223 * sin(t) * k)
    return (planet, CGPath(ellipseIn: CGRect(x: m.x - moonR * s, y: m.y - moonR * s, width: 2 * moonR * s, height: 2 * moonR * s), transform: nil))
}

func texto(_ ctx: CGContext, _ s: String, centro: CGPoint, alto: CGFloat, color: CGColor, peso: NSFont.Weight = .semibold, izquierda: CGFloat? = nil) {
    let font = NSFont.systemFont(ofSize: alto, weight: peso)
    let attr = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor(cgColor: color)!])
    let line = CTLineCreateWithAttributedString(attr)
    let ancho = CTLineGetTypographicBounds(line, nil, nil, nil)
    ctx.saveGState()
    // El PDF se dibuja con y hacia abajo (como la piel); el texto necesita y hacia arriba.
    ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    let x = izquierda ?? (centro.x - ancho / 2)
    ctx.textPosition = CGPoint(x: x, y: centro.y + (font.capHeight / 2))
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

func anchoDeTexto(_ s: String, alto: CGFloat) -> CGFloat {
    let font = NSFont.systemFont(ofSize: alto, weight: .semibold)
    return CTLineGetTypographicBounds(CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font])), nil, nil, nil)
}

func pastilla(_ ctx: CGContext, _ r: CGRect, relleno: CGColor = boton) {
    let path = CGPath(roundedRect: r, cornerWidth: min(r.width, r.height) / 2, cornerHeight: min(r.width, r.height) / 2, transform: nil)
    ctx.addPath(path); ctx.setFillColor(relleno); ctx.fillPath()
    ctx.addPath(path); ctx.setStrokeColor(botonBorde); ctx.setLineWidth(1); ctx.strokePath()
}

func cruz(_ ctx: CGContext, _ r: CGRect) {
    let b = r.width * 0.34, cx = r.midX, cy = r.midY
    let h = CGRect(x: r.minX, y: cy - b / 2, width: r.width, height: b), v = CGRect(x: cx - b / 2, y: r.minY, width: b, height: r.height)
    let path = CGPath(roundedRect: h, cornerWidth: b * 0.25, cornerHeight: b * 0.25, transform: nil)
        .union(CGPath(roundedRect: v, cornerWidth: b * 0.25, cornerHeight: b * 0.25, transform: nil))
    ctx.addPath(path); ctx.setFillColor(boton); ctx.fillPath()
    ctx.addPath(path); ctx.setStrokeColor(botonBorde); ctx.setLineWidth(1); ctx.strokePath()
    // Flechitas
    ctx.setFillColor(letraTenue)
    let a = b * 0.22
    for (dx, dy) in [(0.0, -1.0), (0.0, 1.0), (-1.0, 0.0), (1.0, 0.0)] {
        let tip = CGPoint(x: cx + dx * (r.width / 2 - b * 0.35), y: cy + dy * (r.height / 2 - b * 0.35))
        let base = CGPoint(x: tip.x - dx * a * 1.6, y: tip.y - dy * a * 1.6)
        let tri = CGMutablePath()
        tri.move(to: tip)
        tri.addLine(to: CGPoint(x: base.x + dy * a, y: base.y + dx * a))
        tri.addLine(to: CGPoint(x: base.x - dy * a, y: base.y - dx * a))
        tri.closeSubpath()
        ctx.addPath(tri); ctx.fillPath()
    }
}

/// El botón de menú como «◉ Orbital»: crece hacia el lado libre sin tocar otro botón ni una pantalla.
func menuGrande(_ r: CGRect, otros: [CGRect], tam: CGSize) -> CGRect {
    let alto = max(r.height, min(30, tam.height * 0.09)), ancho = alto * 0.95 + anchoDeTexto("Orbital", alto: alto * 0.52) + alto * 0.7
    let y = r.midY - alto / 2
    func libre(_ c: CGRect) -> Bool {
        c.minX >= 2 && c.maxX <= tam.width - 2 && c.minY >= 0 && c.maxY <= tam.height && !otros.contains { $0.insetBy(dx: -6, dy: -6).intersects(c) }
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

func dibujarMenu(_ ctx: CGContext, _ r: CGRect) {
    pastilla(ctx, r)
    let lado = r.height * 0.78
    let caja = CGRect(x: r.minX + r.height * 0.22, y: r.midY - lado / 2, width: lado, height: lado)
    let m = marca(en: r.width > r.height * 1.5 ? caja : CGRect(x: r.midX - lado / 2, y: r.midY - lado / 2, width: lado, height: lado))
    ctx.addPath(m.planeta); ctx.setFillColor(letra); ctx.fillPath()
    ctx.addPath(m.luna); ctx.setFillColor(luna); ctx.fillPath()
    if r.width > r.height * 1.5 {
        texto(ctx, "Orbital", centro: CGPoint(x: 0, y: r.midY), alto: r.height * 0.52, color: letra, izquierda: caja.maxX + r.height * 0.18)
    }
}

let nombres: [String: String] = ["a": "A", "b": "B", "x": "X", "y": "Y", "l": "L", "r": "R", "start": "Start", "select": "Select"]

/// Dibuja una postura y devuelve sus botones (con el de menú agrandado).
func dibujar(_ rep: [String: Any], en url: URL, acostado: Bool) -> [[String: Any]] {
    let tamD = rep["mappingSize"] as! [String: Double]
    let tam = CGSize(width: tamD["width"]!, height: tamD["height"]!)
    var caja = CGRect(origin: .zero, size: tam)
    let ctx = CGContext(url as CFURL, mediaBox: &caja, nil)!
    ctx.beginPDFPage(nil)
    ctx.translateBy(x: 0, y: tam.height); ctx.scaleBy(x: 1, y: -1)   // como la piel: y hacia abajo
    let pantallas = (rep["screens"] as? [[String: Any]] ?? []).compactMap { rect($0["outputFrame"]) }
    // Parado: negro alrededor del juego, con el hueco de cada pantalla abierto. Acostado: sin fondo (CT-A).
    if !acostado {
        ctx.addRect(caja); for p in pantallas { ctx.addRect(p) }
        ctx.setFillColor(fondoParado); ctx.fillPath(using: .evenOdd)
    }
    var items = rep["items"] as? [[String: Any]] ?? []
    let marcos = items.compactMap { i -> CGRect? in
        let inputs = i["inputs"] as? [String]
        return inputs == ["menu"] || (i["inputs"] as? [String: String])?["x"] == "touchScreenX" ? nil : rect(i["frame"])
    } + pantallas + pantallaDelJuego(rep, tam: tam, acostado: acostado)
    for (n, item) in items.enumerated() {
        guard let r = rect(item["frame"]) else { continue }
        var item = item
        item["asset"] = nil      // todo va en el fondo
        if let d = item["inputs"] as? [String: String] {
            if d["up"] != nil { cruz(ctx, r) }           // la cruz; la pantalla táctil del DS no se dibuja
        } else if let inputs = item["inputs"] as? [String] {
            switch inputs {
            case ["menu"]:
                let grande = menuGrande(r, otros: marcos, tam: tam)
                // Regla (3 dic): el botón «Orbital» nunca tapa el juego. Si no cabe fuera, la piel no se arma.
                if (pantallas + pantallaDelJuego(rep, tam: tam, acostado: acostado)).contains(where: { $0.intersects(grande) }) {
                    FileHandle.standardError.write("El botón «Orbital» taparía el juego en \(consola) \(Int(tam.width))×\(Int(tam.height))\n".data(using: .utf8)!)
                    exit(1)
                }
                dibujarMenu(ctx, grande)
                item["frame"] = dict(grande)
            case ["a"], ["b"], ["x"], ["y"]:
                ctx.addEllipse(in: r); ctx.setFillColor(boton); ctx.fillPath()
                ctx.addEllipse(in: r.insetBy(dx: 0.75, dy: 0.75)); ctx.setStrokeColor(botonBorde); ctx.setLineWidth(1.5); ctx.strokePath()
                texto(ctx, nombres[inputs[0]]!, centro: CGPoint(x: r.midX, y: r.midY), alto: r.height * 0.36, color: letra)
            case ["l"], ["r"]:
                pastilla(ctx, r)
                texto(ctx, nombres[inputs[0]]!, centro: CGPoint(x: r.midX, y: r.midY), alto: r.height * 0.5, color: letra)
            case ["start"], ["select"]:
                let alto = max(8, min(r.height * 0.55, 12))
                let pw = min(max(r.width * 1.8, 28), 44)   // en horizontal el área de toque es ancha; la pastilla no
                let p = CGRect(x: r.midX - pw / 2, y: r.midY - alto / 2, width: pw, height: alto)
                pastilla(ctx, p)
                let l = alto * 1.05
                let debajo = r.maxY + l + 2 <= tam.height
                texto(ctx, nombres[inputs[0]]!, centro: CGPoint(x: r.midX, y: debajo ? p.maxY + l * 0.9 : p.minY - l * 0.7), alto: l, color: letraTenue, peso: .medium)
            default: break   // «a y b juntos» y demás atajos: invisibles, como en Delta
            }
        }
        items[n] = item
    }
    if items.isEmpty {   // la tapa del Duo cerrado: solo la marca, sobre negro
        ctx.setFillColor(fondoParado); ctx.fill(caja)
        let lado = min(tam.width, tam.height) * 0.22
        let m = marca(en: CGRect(x: tam.width / 2 - lado / 2, y: tam.height / 2 - lado / 2, width: lado, height: lado))
        ctx.addPath(m.planeta); ctx.setFillColor(letra); ctx.fillPath()
        ctx.addPath(m.luna); ctx.setFillColor(luna); ctx.fillPath()
    }
    ctx.endPDFPage(); ctx.closePDF()
    return items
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
        rep["items"] = dibujar(rep, en: destino.appendingPathComponent(archivo), acostado: postura == "landscape")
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
