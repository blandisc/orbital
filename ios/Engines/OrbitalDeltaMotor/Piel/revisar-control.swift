// Revisa el control de Orbital de cada consola en cada pantalla (Fer, 8 dic 2026: «ese ejercicio con cada una de las
// consolas, acostado, parado, abierto, cerrado, iPhone normal… cheques botones, cheques todo»).
//
// Para cada piel (GBA, GB/GBC y DS de Delta; GameCube de iCube; Xbox de DukeX) y cada pantalla (iPhone 17 Pro, Duo cerrado
// y Duo abierto, parado y acostado) arma la piel como la acomoda la app (a lo ancho y abajo parado, al centro acostado),
// toca el centro de cada botón y de cada lado de la cruz, y revisa que:
//   - el toque llegue a ese botón y no a otro,
//   - ningún botón se salga de la pantalla ni se encime con otro,
//   - parado, ningún botón tape el juego,
//   - cada botón mida al menos 44 puntos para el dedo,
//   - la bolita de la palanca quepa en su aro.
// Deja una imagen de cada caso (verde = el toque llegó, rojo = no) y `informe.md` con lo que falló.
// Es un modelo del acomodo, no la app: los toques dentro del juego se comprueban aparte en el simulador.
//
// Uso: xcrun swift ios/Engines/OrbitalDeltaMotor/Piel/revisar-control.swift <carpeta de salida> [--conocidas=<archivo>] <consola>=<piel> …
// (consola: gba, gbc, nds, gamecube o xbox; la piel, un .deltaskin o .manicskin).
import AppKit
import CoreGraphics
import Foundation

let args = CommandLine.arguments
guard args.count >= 3 else { print("Uso: revisar-control <salida> [--conocidas=<archivo>] <consola>=<piel> …"); exit(1) }
/// `--conocidas=<archivo>`: las fallas que ya se conocen, una por renglón, «caso: falla» tal como salen en el informe (lo
/// que va después de `#` es nota). Sale con 1 si aparece una que no está o si una de la lista ya no pasa (14 dic 2026: con un
/// número, una falla nueva podía tapar a una arreglada y nadie se enteraba; tercera revisión).
let conocidas: Set<String>? = args.dropFirst(2).first { $0.hasPrefix("--conocidas=") }.map { a in
    let texto = (try? String(contentsOfFile: String(a.dropFirst("--conocidas=".count)), encoding: .utf8)) ?? ""
    return Set(texto.split(separator: "\n").compactMap { renglon -> String? in
        let r = renglon.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        let limpio = r.trimmingCharacters(in: .whitespaces)
        return limpio.isEmpty ? nil : limpio
    })
}
var vistas: Set<String> = []
let salida = URL(fileURLWithPath: args[1])
try FileManager.default.createDirectory(at: salida, withIntermediateDirectories: true)

/// El área segura de una pantalla en una postura (arriba, izquierda, abajo, derecha), en puntos.
struct Margen { let arriba: CGFloat, izq: CGFloat, abajo: CGFloat, der: CGFloat }
/// Las cuatro áreas seguras, parado y acostado (tercera revisión del 14 dic 2026: antes solo la de arriba, parado). El Duo,
/// medido en el simulador «Orbital QA Duo» con `OrbitalAreaSeguraTests` de iCube (DUO-SEGURA); el 17 Pro y el SE, los de
/// Apple. Acostado, la postura que se midió (en el Duo, la barra de sensores a la derecha abierto y a la izquierda cerrado).
/// `sinBarra`: con la barra de estado escondida (DukeX la esconde en el juego; iCube no), si cambia: en el Duo abierto la
/// barra es los 82 de arriba de pie y los 84 del lado acostado; en el cerrado los 84 son la cámara y se quedan (medido igual).
struct Pantalla {
    let nombre: String; let tam: CGSize; let tipos: [String]; let parado: Margen; let acostado: Margen
    var sinBarra: (parado: Margen, acostado: Margen)? = nil
    /// Del barrido de pie: sin imagen ni renglón en el informe, solo cuentan sus fallas.
    var barrido = false
}
/// Las apps que esconden la barra de estado mientras juegas.
let sinBarra: Set<String> = ["xbox"]
/// Las pantallas de parado; acostadas son las mismas giradas. Cada una prueba primero el acomodo que la app escoge ahí.
let pantallas = [
    Pantalla(nombre: "iphone-17-pro", tam: CGSize(width: 402, height: 874), tipos: ["edgeToEdge", "standard"],
             parado: Margen(arriba: 62, izq: 0, abajo: 34, der: 0), acostado: Margen(arriba: 0, izq: 62, abajo: 21, der: 62)),
    Pantalla(nombre: "duo-cerrado", tam: CGSize(width: 466, height: 678), tipos: ["outer", "edgeToEdge", "standard"],
             parado: Margen(arriba: 0, izq: 0, abajo: 34, der: 84), acostado: Margen(arriba: 0, izq: 84, abajo: 34, der: 0)),
    Pantalla(nombre: "duo-abierto", tam: CGSize(width: 669, height: 951), tipos: ["inner", "edgeToEdge", "standard"],
             parado: Margen(arriba: 82, izq: 0, abajo: 34, der: 0), acostado: Margen(arriba: 0, izq: 0, abajo: 34, der: 84),
             sinBarra: (Margen(arriba: 0, izq: 0, abajo: 34, der: 0), Margen(arriba: 0, izq: 0, abajo: 34, der: 0))),
    Pantalla(nombre: "iphone-se", tam: CGSize(width: 375, height: 667), tipos: ["standard", "edgeToEdge"],
             parado: Margen(arriba: 20, izq: 0, abajo: 0, der: 0), acostado: Margen(arriba: 0, izq: 0, abajo: 0, der: 0)),
]
/// Barrido de pie para iCube y DukeX (revisión del 14 dic 2026: en el iPhone Air, el iPad a la mitad o con 1 punto más de
/// área segura quedaban 65 a 85 puntos entre el juego y el control). Anchos de 375 (el iPhone más angosto con iOS 27) a 700,
/// altos de 600 a 1200 y la de arriba en 0, 20, 47, 56, 59, 62 y 68 (abajo, 34 con isla y 0 sin ella), con la forma de un
/// teléfono o de un iPad partido: sin isla, al menos 1.78 de alto por ancho (el SE); con isla, al menos 2 (el Duo, más
/// ancho, va en las cuatro de arriba). Revisa lo mismo que en ellas: el juego a todo lo ancho, a lo más `huecoParado`
/// entre el juego y el control, los botones a los lados y cada brazo de la cruz de 44.
let barrido: [Pantalla] = {
    var lista: [Pantalla] = []
    for w in [375] + Array(stride(from: 380, through: 700, by: 20)) {
        for h in stride(from: 600, through: 1200, by: 25) {
            for arriba in [0, 20, 47, 56, 59, 62, 68] where Double(h) >= Double(w) * (arriba > 20 ? 2.0 : 1.78) {
                let tam = CGSize(width: CGFloat(w), height: CGFloat(h))
                let parado = Margen(arriba: CGFloat(arriba), izq: 0, abajo: arriba > 20 ? 34 : 0, der: 0)
                let nada = Margen(arriba: 0, izq: 0, abajo: 0, der: 0)
                lista.append(Pantalla(nombre: "barrido-\(w)x\(h)-\(arriba)", tam: tam, tipos: ["edgeToEdge"], parado: parado,
                                      acostado: nada, barrido: true))
            }
        }
    }
    return lista
}()
var barridoCasos = 0, barridoFallas: [String] = []
/// La forma del juego cuando la piel no dice dónde va.
let forma: [String: CGFloat] = ["gba": 240.0 / 160, "gbc": 160.0 / 144, "gamecube": 4.0 / 3, "xbox": 4.0 / 3, "nds": 256.0 / 192]
let nombres: [String: String] = ["a": "A", "b": "B", "x": "X", "y": "Y", "l": "L", "r": "R", "l1": "LB", "r1": "RB",
                                 "l2": "LT", "r2": "RT", "l3": "LS", "r3": "RS", "start": "Start", "select": "Select", "menu": "Orbital",
                                 "quickSave": "Guardar", "quickLoad": "Cargar", "fastForward": "Rápido", "toggleFastForward": "Rápido"]
let nombresCubo: [String: String] = ["r1": "Z", "l2": "L", "r2": "R"]
let dedo: CGFloat = 44
/// Lo más que puede quedar sin botones entre el juego y el control, parado (iCube y DukeX).
let huecoParado: CGFloat = 40

/// Si una piel parada cabe en la pantalla con el juego a todo lo ancho arriba (24 puntos o el área segura arriba, 16 abajo
/// de los botones y 8 de la piel entre los dos), como `standingVariant` en las apps, y si a ese tamaño cada botón se toca en
/// `dedo` (revisión de e0e457793: en 375×825 con 68 arriba la piel alta de Xbox cabía pero sus toques medían menos, el juego
/// a lo ancho no se armaba y quedaba el acomodo viejo, con el juego bajo la isla). Si no, va la siguiente más baja.
func toqueMasChico(_ rep: [String: Any]) -> CGFloat {
    ((rep["items"] as? [[String: Any]]) ?? []).compactMap { item -> CGFloat? in
        guard let f = rect(item["frame"]) else { return nil }
        let e = item["extendedEdges"].map(bordes) ?? bordes(rep["extendedEdges"])
        return min(f.width + e.left + e.right, f.height + e.top + e.bottom)
    }.min() ?? .greatestFiniteMagnitude
}

func cabeParada(_ rep: [String: Any], ancho: CGFloat, tam: CGSize, arriba margenArriba: CGFloat) -> Bool {
    guard let mapa = rep["mappingSize"] as? [String: Double], let w = mapa["width"], w > 0,
          let hueco = ((rep["screens"] as? [[String: Any]]) ?? []).compactMap({ rect($0["outputFrame"]) }).first, hueco.height > 0 else { return false }
    let marcos = ((rep["items"] as? [[String: Any]]) ?? []).compactMap { rect($0["frame"]) }
    guard let tope = marcos.map(\.minY).min(), let pie = marcos.map(\.maxY).max() else { return false }
    let s = ancho / CGFloat(w), libre = tam.height - max(24, margenArriba) - 16
    // Lo que deja la franja, medido en el ancho del juego (con la holgura en alto, 375×825 con 68 «cabía» por 0.4 puntos y
    // el juego salía de 374.47: no se armaba a lo ancho).
    return (libre - (pie - tope + 8) * s) * hueco.width / hueco.height >= ancho - 0.5 && toqueMasChico(rep) * s >= dedo - 0.5
}

func rect(_ d: Any?) -> CGRect? {
    guard let d = d as? [String: Any], let x = d["x"] as? Double, let y = d["y"] as? Double,
          let w = d["width"] as? Double, let h = d["height"] as? Double else { return nil }
    return CGRect(x: x, y: y, width: w, height: h)
}
func bordes(_ d: Any?) -> NSEdgeInsets {
    guard let d = d as? [String: Double] else { return NSEdgeInsets() }
    return NSEdgeInsets(top: d["top"] ?? 0, left: d["left"] ?? 0, bottom: d["bottom"] ?? 0, right: d["right"] ?? 0)
}
func pdf(_ url: URL) -> CGPDFPage? { CGPDFDocument(url as CFURL)?.page(at: 1) }
func dibujar(_ page: CGPDFPage, en r: CGRect, _ ctx: CGContext) {
    let caja = page.getBoxRect(.mediaBox)
    ctx.saveGState()
    ctx.translateBy(x: r.minX, y: r.maxY); ctx.scaleBy(x: r.width / caja.width, y: -r.height / caja.height)
    ctx.drawPDFPage(page)
    ctx.restoreGState()
}
func texto(_ s: String, en p: CGPoint, color: NSColor, alto: CGFloat = 11) {
    NSAttributedString(string: s, attributes: [.font: NSFont.boldSystemFont(ofSize: alto), .foregroundColor: color]).draw(at: p)
}

struct Boton { let nombre: String; let marco: CGRect; let toque: CGRect; let direccional: Bool; let palanca: CGSize? }

var informe = "# Revisión del control de Orbital\n\n"
var fallas = 0

for par in args.dropFirst(2) where !par.hasPrefix("--") {
    let partes = par.split(separator: "=", maxSplits: 1).map(String.init)
    let consola = partes[0], archivo = URL(fileURLWithPath: partes[1])
    let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("revisar-\(UUID().uuidString)")
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip"); p.arguments = ["-q", archivo.path, "-d", carpeta.path]
    try p.run(); p.waitUntilExit()
    defer { try? FileManager.default.removeItem(at: carpeta) }
    let info = try JSONSerialization.jsonObject(with: Data(contentsOf: carpeta.appendingPathComponent("info.json"))) as! [String: Any]
    let iphone = (info["representations"] as! [String: Any])["iphone"] as! [String: Any]
    let manic = archivo.pathExtension == "manicskin"
    informe += "## \(consola)\n\n"
    for pantalla in pantallas + (manic ? barrido : []) {
        for acostado in pantalla.barrido ? [false] : [false, true] {
            let tam = acostado ? CGSize(width: pantalla.tam.height, height: pantalla.tam.width) : pantalla.tam
            let normal: (parado: Margen, acostado: Margen) = (pantalla.parado, pantalla.acostado)
            let margenes = sinBarra.contains(consola) ? pantalla.sinBarra ?? normal : normal
            let margen = acostado ? margenes.acostado : margenes.parado
            // iCube y DukeX acomodan entre las áreas seguras de los lados (tercera revisión del 14 dic 2026); Delta, en toda
            // la pantalla.
            let ancho = manic ? tam.width - margen.izq - margen.der : tam.width
            // iCube y DukeX solo leen el acomodo de iPhone a toda pantalla; Delta escoge el de la pantalla. Acostadas en una
            // pantalla alta (entre sus lados, menos de 1.5 de ancho por alto: el Duo), la piel alta si la hay (opción B).
            let tipos = manic ? ["edgeToEdge"] : pantalla.tipos
            // Parados, iCube y DukeX escogen la piel parada más alta (de `portrait`, `portraitMedio` y `portraitAncho`) que
            // quepa con el juego a todo lo ancho arriba: así los botones llenan lo de abajo (Fer, 14 dic 2026: «ocupe toda la
            // pantalla»). Igual que `ManicSkin.standingVariant` de DukeX y `SkinLayout.standingVariant` de iCube.
            func parada(_ t: String) -> [String] {
                let todas = ["portrait", "portraitMedio", "portraitAncho", "portraitBajo"].filter { ((iphone[t] as? [String: Any])?[$0]) != nil }
                guard manic, let ultima = todas.last else { return ["portrait"] }
                return [todas.first { cabeParada((iphone[t] as! [String: Any])[$0] as! [String: Any], ancho: ancho, tam: tam, arriba: margen.arriba) } ?? ultima]
            }
            guard let (tipo, rep) = tipos.lazy.flatMap({ t in (acostado ? (manic && ancho / tam.height < 1.5 ? ["landscapeAlto", "landscape"] : ["landscape"]) : parada(t)).lazy.map { (t, $0) } })
                .compactMap({ t, postura -> (String, [String: Any])? in
                ((iphone[t] as? [String: Any])?[postura] as? [String: Any]).map { (t, $0) } }).first else { continue }
            let mapa = rep["mappingSize"] as! [String: Double]
            let m = CGSize(width: mapa["width"]!, height: mapa["height"]!)
            let centro = manic ? margen.izq + ancho / 2 : tam.width / 2
            // Como la acomoda la app: a su forma, lo más grande que quepa; parado, abajo; acostado, al centro. DukeX centra
            // también parado (`AVMakeRect`): si no se arma el juego a lo ancho, su acomodo de respaldo va al centro.
            var s = min(ancho / m.width, tam.height / m.height)
            let alCentro = acostado || consola == "xbox"
            var piel = CGRect(x: centro - m.width * s / 2, y: alCentro ? (tam.height - m.height * s) / 2 : tam.height - m.height * s,
                              width: m.width * s, height: m.height * s)
            // iCube y DukeX, parados en una pantalla más ancha que la piel (el Duo; 8 y 14 dic 2026, opción XA-B mientras
            // Fer decide), como SkinLayout.wideStandingGame de iCube y ManicSkin de DukeX. Cuenta solo la franja de los
            // botones: el juego a todo lo ancho con su forma y la piel crece con el alto que queda, solo si cada botón se
            // sigue tocando en 44 puntos; si no, como antes: la piel crece hasta el ancho y el juego guarda su alto. 24
            // puntos arriba del juego (o el área segura), 16 abajo de los botones y 8 de la piel entre los dos.
            var juegoAncho: CGRect?
            let marcos = ((rep["items"] as? [[String: Any]]) ?? []).compactMap { rect($0["frame"]) }
            let toqueMenor = toqueMasChico(rep)
            if manic, !acostado,
               let hueco = ((rep["screens"] as? [[String: Any]]) ?? []).compactMap({ rect($0["outputFrame"]) }).first,
               let arriba = marcos.map(\.minY).min(), let abajo = marcos.map(\.maxY).max() {
                // Arriba del juego, 24 puntos o el área segura si es mayor, como las apps.
                let margenArriba = max(24, margen.arriba)
                let franja = abajo - arriba + 8, libre = tam.height - margenArriba - 16, forma = hueco.width / hueco.height
                let juegoPrimero = min(ancho / m.width, max(s, (libre - ancho / forma) / franja))
                let antes = min(ancho / m.width, (libre - hueco.height * s) / franja)
                var crece: CGFloat?
                if toqueMenor * juegoPrimero >= dedo - 0.5, libre - franja * juegoPrimero >= hueco.height * s - 0.5 {
                    crece = juegoPrimero
                } else if antes > s {
                    crece = antes
                }
                if let crece {
                    let sobra = libre - franja * crece
                    let w = min(ancho, sobra * forma), h = w / forma
                    if w >= hueco.width * s - 0.5 {
                        s = crece
                        piel = CGRect(x: centro - m.width * s / 2, y: tam.height - 16 - abajo * s, width: m.width * s, height: m.height * s)
                        // Pegado al control: lo que sobre queda arriba del juego, nunca entre él y los botones.
                        juegoAncho = CGRect(x: centro - w / 2, y: margenArriba + sobra - h, width: w, height: h)
                    }
                }
            }
            func aPantalla(_ r: CGRect) -> CGRect {
                CGRect(x: piel.minX + r.minX * s, y: piel.minY + r.minY * s, width: r.width * s, height: r.height * s)
            }
            var juegos = juegoAncho.map { [$0] } ?? ((rep["screens"] as? [[String: Any]]) ?? []).compactMap { rect($0["outputFrame"]) }.map(aPantalla)
            if let g = rect(rep["gameScreenFrame"]), juegos.isEmpty { juegos = [aPantalla(g)] }
            if juegos.isEmpty, let f = forma[consola] {   // sin pantalla en la piel: el juego arriba (parado) o al centro
                let zona = acostado ? CGRect(origin: .zero, size: tam) : CGRect(x: 0, y: 0, width: tam.width, height: piel.minY)
                let w = min(zona.width, zona.height * f)
                juegos = [CGRect(x: zona.midX - w / 2, y: zona.midY - w / f / 2, width: w, height: w / f)]
            }
            let extras = bordes(rep["extendedEdges"])
            var botones: [Boton] = []
            for item in rep["items"] as? [[String: Any]] ?? [] {
                guard let f = rect(item["frame"]) else { continue }
                let marco = aPantalla(f)
                let e = item["extendedEdges"].map(bordes) ?? extras
                let toque = CGRect(x: marco.minX - e.left * s, y: marco.minY - e.top * s,
                                   width: marco.width + (e.left + e.right) * s, height: marco.height + (e.top + e.bottom) * s)
                let palanca = (item["thumbstick"] as? [String: Any]).flatMap { t -> CGSize? in
                    guard let w = t["width"] as? Double, let h = t["height"] as? Double else { return nil }
                    return CGSize(width: w * s, height: h * s)
                }
                if let d = item["inputs"] as? [String: String], let up = d["up"] {
                    let nombre = palanca != nil || up.contains("Thumbstick") ? (up.hasPrefix("right") ? (consola == "gamecube" ? "C" : "palanca der.") : "palanca") : "cruz"
                    if up == "touchScreenY" || d["x"] != nil { continue }   // la pantalla táctil del DS
                    botones.append(Boton(nombre: nombre, marco: marco, toque: toque, direccional: true, palanca: palanca))
                } else if let i = item["inputs"] as? [String], !i.isEmpty {
                    // Todos los botones, también los de la app (guardar, cargar…): los que no tienen nombre, con el suyo.
                    let n = i.map { (consola == "gamecube" ? nombresCubo[$0] : nil) ?? nombres[$0] ?? $0 }.joined(separator: "+")
                    botones.append(Boton(nombre: n, marco: marco, toque: toque, direccional: false, palanca: nil))
                } else if let d = item["inputs"] as? [String: String], d["x"] != nil {
                    continue
                }
            }
            /// A qué botones llega un toque, como lo decide cada motor. Delta aprieta todos los que tienen el dedo en su área
            /// (dos áreas encimadas aprietan dos botones); DukeX, el de área más chica; iCube, el dibujado debajo del dedo y si no,
            /// el de centro más cercano (las palancas tienen su propia superficie encima).
            func llega(_ p: CGPoint) -> [Int] {
                let candidatos = botones.indices.filter { botones[$0].toque.contains(p) }
                switch consola {
                case "gamecube":
                    if let palanca = candidatos.first(where: { botones[$0].palanca != nil && botones[$0].marco.contains(p) }) { return [palanca] }
                    return candidatos.filter { botones[$0].palanca == nil }.min { a, b in
                        let da = botones[a].marco.contains(p), db = botones[b].marco.contains(p)
                        if da != db { return da }
                        return hypot(p.x - botones[a].marco.midX, p.y - botones[a].marco.midY) < hypot(p.x - botones[b].marco.midX, p.y - botones[b].marco.midY)
                    }.map { [$0] } ?? []
                case "xbox":
                    return candidatos.min { botones[$0].toque.width * botones[$0].toque.height < botones[$1].toque.width * botones[$1].toque.height }.map { [$0] } ?? []
                default:
                    return candidatos
                }
            }
            /// Qué direcciones de la cruz aprieta un dedo en `p`, como lo decide cada motor: DukeX, más allá del 28 % del medio
            /// lado del marco en cada eje (ManicSkinTouchControlsView.directionalPadInputs); iCube, el sector de 45° (90° con
            /// las diagonales) fuera del 18 % del centro (TouchOverlayHitTester.dpadDirections).
            func direcciones(_ b: Boton, _ p: CGPoint) -> Set<String> {
                let m = b.marco
                if consola == "xbox" {
                    let h = (p.x - m.midX) / max(m.width / 2, 1), v = (p.y - m.midY) / max(m.height / 2, 1)
                    var s: Set<String> = []
                    if v <= -0.28 { s.insert("up") }; if v >= 0.28 { s.insert("down") }
                    if h <= -0.28 { s.insert("left") }; if h >= 0.28 { s.insert("right") }
                    return s
                }
                let dx = p.x - m.midX, dy = p.y - m.midY
                guard hypot(dx, dy) >= min(m.width, m.height) * 0.18 else { return [] }
                var a = atan2(dy, dx) * 180 / .pi
                if a < 0 { a += 360 }
                switch a {
                case 22.5..<67.5: return ["down", "right"]
                case 67.5..<112.5: return ["down"]
                case 112.5..<157.5: return ["down", "left"]
                case 157.5..<202.5: return ["left"]
                case 202.5..<247.5: return ["up", "left"]
                case 247.5..<292.5: return ["up"]
                case 292.5..<337.5: return ["up", "right"]
                default: return ["right"]
                }
            }
            /// El brazo de una dirección, donde se puede tocar (dentro de la pantalla y fuera del área segura): lo hondo, desde la
            /// orilla de su lado hacia el centro por la línea del medio, y lo ancho, sobre esa orilla. En cada punto aprieta esa
            /// dirección (sola o en diagonal, como lo decide cada motor), nunca la contraria, y a ningún otro botón. Lo que mide
            /// el brazo es lo menor de las dos.
            func brazo(_ b: Boton, _ d: String, _ i: Int) -> CGFloat {
                let t = b.toque.intersection(seguro), contraria = ["up": "down", "down": "up", "left": "right", "right": "left"][d]!
                guard !t.isNull, t.width > 1, t.height > 1 else { return 0 }
                func sirve(_ p: CGPoint) -> Bool {
                    let s = direcciones(b, p)
                    return t.contains(p) && llega(p) == [i] && s.contains(d) && !s.contains(contraria)
                }
                let paso: CGFloat = 0.25
                let (inicio, haciaDentro, aLoAncho): (CGPoint, CGVector, CGVector) = switch d {
                case "up": (CGPoint(x: t.midX, y: t.minY + 0.1), CGVector(dx: 0, dy: 1), CGVector(dx: 1, dy: 0))
                case "down": (CGPoint(x: t.midX, y: t.maxY - 0.1), CGVector(dx: 0, dy: -1), CGVector(dx: 1, dy: 0))
                case "left": (CGPoint(x: t.minX + 0.1, y: t.midY), CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: 1))
                default: (CGPoint(x: t.maxX - 0.1, y: t.midY), CGVector(dx: -1, dy: 0), CGVector(dx: 0, dy: 1))
                }
                func corrida(_ desde: CGPoint, _ v: CGVector) -> CGFloat {
                    var n: CGFloat = 0
                    while sirve(CGPoint(x: desde.x + v.dx * (n + paso), y: desde.y + v.dy * (n + paso))) { n += paso }
                    return n
                }
                guard sirve(inicio) else { return 0 }
                let hondo = corrida(inicio, haciaDentro)
                let ancho = corrida(inicio, aLoAncho) + corrida(inicio, CGVector(dx: -aLoAncho.dx, dy: -aLoAncho.dy))
                return min(hondo, ancho)
            }
            /// Lo que se ve de un botón: el disco de A B X Y es redondo (92 % de su lado); lo demás, su marco.
            func figura(_ b: Boton) -> CGRect {
                guard ["A", "B", "X", "Y"].contains(b.nombre), abs(b.marco.width - b.marco.height) < 2 else { return b.marco }
                let l = min(b.marco.width, b.marco.height) * 0.92
                return CGRect(x: b.marco.midX - l / 2, y: b.marco.midY - l / 2, width: l, height: l)
            }
            /// En Delta (GBA, GBC, DS) se comparan las áreas de toque: aprieta todo lo que queda bajo el dedo, y dos toques
            /// encimados aprietan dos botones. En GameCube y Xbox, que escogen uno solo, lo que se ve.
            func encimados(_ a: Boton, _ b: Boton) -> Bool {
                if !manic { return a.toque.insetBy(dx: 1, dy: 1).intersects(b.toque.insetBy(dx: 1, dy: 1)) }
                let fa = figura(a), fb = figura(b)
                if fa != a.marco && fb != b.marco {   // dos discos: se tocan si sus centros están más cerca que sus radios
                    return hypot(fa.midX - fb.midX, fa.midY - fb.midY) < (fa.width + fb.width) / 2 - 1
                }
                return fa.insetBy(dx: 1, dy: 1).intersects(fb.insetBy(dx: 1, dy: 1))
            }
            var problemas: [String] = []
            var toques: [(CGPoint, String, Bool)] = []
            let dentro = CGRect(origin: .zero, size: tam).insetBy(dx: -0.5, dy: -0.5)
            // Lo que se ve sin que lo tape la barra de sensores, la isla o las esquinas: arriba y a los lados. Abajo, la raya de
            // inicio no se esquiva (los botones van a 16 puntos del borde, XA-B); el juego, sí. En las cinco consolas.
            let seguro = CGRect(x: margen.izq, y: margen.arriba, width: tam.width - margen.izq - margen.der,
                                height: tam.height - margen.arriba).insetBy(dx: -0.5, dy: -0.5)
            let seguroJuego = CGRect(x: margen.izq, y: margen.arriba, width: tam.width - margen.izq - margen.der,
                                     height: tam.height - margen.arriba - margen.abajo).insetBy(dx: -0.5, dy: -0.5)
            for g in juegos where !seguroJuego.contains(g) { problemas.append("el juego se mete en el área segura") }
            // Regla (Fer, 14 dic 2026: «ocupe toda la pantalla»): parados en iCube y DukeX, el juego va arriba a todo lo ancho
            // entre los lados y los botones llenan lo de abajo: a lo ancho y sin un hueco de más entre el juego y ellos.
            if manic, !acostado, let juego = juegos.first, let primero = botones.map(\.marco.minY).min() {
                if juego.width < ancho - 1 { problemas.append("parado, el juego no va a todo lo ancho") }
                if juego.minY < max(24, margen.arriba) - 0.5 { problemas.append("parado, el juego empieza en \(Int(juego.minY)), arriba de \(Int(max(24, margen.arriba)))") }
                if primero - juego.maxY < -0.5 { problemas.append("parado, el control se mete \(Int(juego.maxY - primero)) pt en el juego") }
                if primero - juego.maxY > huecoParado { problemas.append("parado, \(Int(primero - juego.maxY)) pt sin botones entre el juego y el control") }
                let izq = botones.map(\.marco.minX).min() ?? 0, der = botones.map(\.marco.maxX).max() ?? 0
                if izq - margen.izq > 12 || (tam.width - margen.der) - der > 12 { problemas.append("parado, los botones no llegan a los lados") }
            }
            for (i, b) in botones.enumerated() {
                if !dentro.contains(b.marco) { problemas.append("\(b.nombre) se sale de la pantalla") }
                else if !seguro.contains(b.marco) { problemas.append("\(b.nombre) se mete en el área segura") }
                if !acostado, juegos.contains(where: { $0.insetBy(dx: 1, dy: 1).intersects(b.marco) }) { problemas.append("\(b.nombre) tapa el juego") }
                if min(b.toque.width, b.toque.height) < dedo - 0.5 {
                    problemas.append("\(b.nombre): se toca en \(Int(b.toque.width))×\(Int(b.toque.height)) pt (menos de \(Int(dedo)))")
                }
                for (j, otro) in botones.enumerated() where j > i && encimados(b, otro) {
                    problemas.append("\(b.nombre) se encima con \(otro.nombre)")
                }
                if let k = b.palanca, max(k.width, k.height) > min(b.marco.width, b.marco.height) + 0.5 {
                    problemas.append("la bolita de \(b.nombre) es más grande que su aro")
                }
                let puntos: [(String, CGPoint)] = b.direccional && b.nombre == "cruz"
                    ? [("↑", CGPoint(x: b.marco.midX, y: b.marco.minY + b.marco.height * 0.15)), ("↓", CGPoint(x: b.marco.midX, y: b.marco.maxY - b.marco.height * 0.15)),
                       ("←", CGPoint(x: b.marco.minX + b.marco.width * 0.15, y: b.marco.midY)), ("→", CGPoint(x: b.marco.maxX - b.marco.width * 0.15, y: b.marco.midY))]
                    : [(b.nombre, CGPoint(x: b.marco.midX, y: b.marco.midY))]
                // Quinta revisión del 14 dic 2026: en Xbox y GameCube cada dirección de la cruz se toca con un dedo entero: su
                // brazo (`brazo`) mide `dedo` de hondo y de ancho. Antes, la cruz de Xbox en el Duo cerrado acostado medía 66
                // puntos: unos 22 por brazo.
                if manic, b.direccional, b.nombre == "cruz" {
                    for (flecha, d) in [("↑", "up"), ("↓", "down"), ("←", "left"), ("→", "right")] {
                        let lado = brazo(b, d, i)
                        if lado < dedo - 0.5 { problemas.append("\(flecha) de la cruz se toca en \(Int(lado)) pt (menos de \(Int(dedo)))") }
                    }
                }
                for (etiqueta, punto) in puntos {
                    let llegan = llega(punto)
                    let ok = llegan == [i]
                    if !ok { problemas.append("tocar \(etiqueta) aprieta \(llegan.isEmpty ? "nada" : llegan.map { botones[$0].nombre }.joined(separator: " y "))") }
                    toques.append((punto, etiqueta, ok))
                }
            }
            if pantalla.barrido {
                // Todas las revisiones (antes solo las de `parado,` y la cruz: escondía el juego bajo la isla en 375×825 con 68).
                // Lo de la raya de inicio ya no sale: los botones van ahí a propósito y `seguro` no la cuenta.
                let suyas = problemas
                barridoCasos += 1
                barridoFallas += suyas.map { "\(consola)-\(pantalla.nombre): \($0)" }
                continue
            }
            fallas += problemas.count
            let caso = "\(consola)-\(pantalla.nombre)-\(acostado ? "acostado" : "parado")"
            for problema in problemas { vistas.insert("\(caso): \(problema)") }
            let medidas = (juegos.first.map { "juego \(Int($0.width.rounded()))×\(Int($0.height.rounded())), " } ?? "") +
                (botones.map { min($0.toque.width, $0.toque.height) }.min().map { "toque más chico \(String(format: "%.1f", $0))" } ?? "")
            informe += "- **\(caso)** (\(tipo), \(Int(tam.width))×\(Int(tam.height)); \(medidas)): " +
                (problemas.isEmpty ? "bien, \(toques.count) toques llegan" : problemas.joined(separator: "; ")) + "\n"

            // La imagen: el juego (gris), la piel encima, las bolitas y cada toque.
            let escala: CGFloat = 2
            let ctx = CGContext(data: nil, width: Int(tam.width * escala), height: Int(tam.height * escala), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.scaleBy(x: escala, y: escala)
            ctx.translateBy(x: 0, y: tam.height); ctx.scaleBy(x: 1, y: -1)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
            ctx.setFillColor(NSColor.black.cgColor); ctx.fill(CGRect(origin: .zero, size: tam))
            for g in juegos {
                // Un «juego» de muestra con colores, para ver cómo se leen los botones encima.
                let colores: [NSColor] = [.systemTeal, .systemOrange, .systemGreen, .systemIndigo]
                for (k, c) in colores.enumerated() {
                    ctx.setFillColor(c.withAlphaComponent(0.55).cgColor)
                    ctx.fill(CGRect(x: g.minX, y: g.minY + g.height * CGFloat(k) / 4, width: g.width, height: g.height / 4))
                }
                texto("juego", en: CGPoint(x: g.midX - 16, y: g.midY - 8), color: .white, alto: 14)
            }
            let assets = rep["assets"] as? [String: String] ?? [:]
            if let fondo = assets["resizable"] ?? assets["large"] ?? assets["medium"] ?? assets["small"],
               let pagina = pdf(carpeta.appendingPathComponent(fondo)) {
                dibujar(pagina, en: piel, ctx)
            }
            for item in rep["items"] as? [[String: Any]] ?? [] {
                guard let t = item["thumbstick"] as? [String: Any], let n = t["name"] as? String, let f = rect(item["frame"]),
                      let w = t["width"] as? Double, let h = t["height"] as? Double, let pagina = pdf(carpeta.appendingPathComponent(n)) else { continue }
                let marco = aPantalla(f)
                dibujar(pagina, en: CGRect(x: marco.midX - w * s / 2, y: marco.midY - h * s / 2, width: w * s, height: h * s), ctx)
            }
            for (punto, etiqueta, ok) in toques {
                let color: NSColor = ok ? .systemGreen : .systemRed
                ctx.setFillColor(color.cgColor)
                ctx.fillEllipse(in: CGRect(x: punto.x - 3.5, y: punto.y - 3.5, width: 7, height: 7))
                if !ok { texto(etiqueta, en: CGPoint(x: punto.x + 5, y: punto.y - 7), color: color) }
            }
            NSGraphicsContext.current = nil
            let imagen = NSBitmapImageRep(cgImage: ctx.makeImage()!)
            try imagen.representation(using: .png, properties: [:])!.write(to: salida.appendingPathComponent("\(caso).png"))
        }
    }
    informe += "\n"
}
informe += "Barrido de pie (iCube y DukeX): \(barridoCasos) pantallas, \(barridoFallas.count) fallas.\n"
for f in barridoFallas.prefix(40) { informe += "- \(f)\n" }
fallas += barridoFallas.count
// El barrido no tiene lista de conocidas: cualquier falla es nueva.
for f in barridoFallas { vistas.insert(f) }
informe += fallas == 0 ? "Todo bien.\n" : "\(fallas) cosas por arreglar.\n"
try informe.write(to: salida.appendingPathComponent("informe.md"), atomically: true, encoding: .utf8)
print(informe)
if let conocidas {
    let nuevas = vistas.subtracting(conocidas).sorted(), arregladas = conocidas.subtracting(vistas).sorted()
    for n in nuevas { print("Nueva: \(n)") }
    for a in arregladas { print("Ya no falla (quítala de la lista): \(a)") }
    if !nuevas.isEmpty || !arregladas.isEmpty { exit(1) }
}
