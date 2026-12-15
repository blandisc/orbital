// El vidrio de los controles de Orbital (CT-B, Fernando, 4 dic 2026: «que tengan un look liquid glass… el L y el R no me
// encantan»). Lo comparten las dos pieles: hacer-piel.swift (GBA, GB/GBC y DS dentro de Orbital) y piel-transparente.swift
// (las apps de consola). No corre solo: cada piel se arma con `cat vidrio.swift <piel>.swift | xcrun swift - …`.
//
// Una piel es un PDF fijo: no puede desenfocar lo que tiene detrás. El vidrio se finge con lo que sí se puede dibujar:
// un cuerpo casi transparente que se aclara hacia arriba, un brillo suave arriba, el filo de luz (claro arriba a la
// izquierda, tenue abajo, con un reflejo abajo a la derecha), una sombra suave cuando flota sobre el juego, y la letra en
// papel con su sombrita. Apretado (el «_pressed» de la piel, que Delta muestra solo bajo el dedo), el vidrio se enciende.
#if canImport(UIKit)
import UIKit
typealias FuenteDePiel = UIFont
#else
import AppKit
typealias FuenteDePiel = NSFont
#endif
import CoreGraphics
import CoreText
import Foundation

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}
let papel: UInt32 = 0xf5f4f0
let fondoParado = rgb(0x070708)    // ink-1000: parado, alrededor del juego (y la tapa del Duo cerrado), negro
let luna = rgb(0x5fd6c6)           // teal-300, la luna de la marca
/// El aire alrededor del botón «Orbital» (abre la pausa): lejos de lo que se aprieta sin mirar (revisión del 8 dic: quedaba a
/// 9 puntos de R, de Start y de la palanca).
let aireDelMenu: CGFloat = 14

/// JC-B (Fer, 15 dic 2026: «vamos con tus sugerencias»): de pie, la zona de los botones es el cuerpo de la consola, de su
/// color (el morado del GBA, el índigo del GameCube, el negro de la Xbox…), y encima van los mismos botones de vidrio;
/// acostado no hay cuerpo: el vidrio flota sobre el juego. Oscuros a propósito: el vidrio y su letra en papel se leen encima.
let cuerpos: [String: UInt32] = [
    "gba": 0x342a78, "gbc": 0x45173c, "nds": 0x1d3460, "gamecube": 0x31276a, "xbox": 0x1a1b1d,
]

/// El cuerpo de la consola en `zona`: su color, un poco más claro arriba y más hondo abajo (la luz viene de arriba), con una
/// orilla de luz fina donde empieza, como el canto del plástico. Sin brillos. Las pantallas del juego (`huecos`, la de abajo
/// del DS) quedan abiertas: el cuerpo las rodea, nunca las tapa.
func cuerpoDeConsola(_ ctx: CGContext, _ zona: CGRect, color: UInt32, huecos: [CGRect] = []) {
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.addRect(zona); for h in huecos where h.intersects(zona) { ctx.addRect(h.intersection(zona)) }
    ctx.clip(using: .evenOdd)
    ctx.setFillColor(rgb(color)); ctx.fill(zona)
    pintarPapel(ctx, zona, color: mezclar(color, 0.1)) { g in
        g.drawLinearGradient(gris([(0.7, 1), (0, 1)], [0, 0.35]), start: CGPoint(x: zona.midX, y: zona.minY),
                             end: CGPoint(x: zona.midX, y: zona.maxY), options: [])
    }
    pintarPapel(ctx, zona, color: mezclar(color, -0.45)) { g in
        g.drawLinearGradient(gris([(0, 1), (1, 1)], [0.3, 1]), start: CGPoint(x: zona.midX, y: zona.minY),
                             end: CGPoint(x: zona.midX, y: zona.maxY), options: [])
    }
    ctx.setFillColor(rgb(papel, 0.1)); ctx.fill(CGRect(x: zona.minX, y: zona.minY, width: zona.width, height: 1))
}

/// Cómo se dibuja un control: sobre el juego (acostado) o sobre el cuerpo de la consola (de pie) lleva una sombra suave
/// abajo, como si saliera de la consola (JC-A, 15 dic 2026); sobre negro no (ensuciaba la pantalla de al lado). Apretado, se
/// enciende.
struct Vidrio {
    var presionado = false
    var sobreJuego = false
    var sobreCuerpo = false
    /// El color del botón en la consola de verdad (Fer, 8 dic 2026: «pon los colores que tenía la consola en los botones»):
    /// A verde y B roja en GameCube, A B X Y de colores en Xbox, A y B magenta en Game Boy… nil = vidrio sin color.
    var tinte: UInt32? = nil
    /// El color ahumado de las piezas sin color propio (la cruz, L y R, Start y Select): vidrio teñido con el tono de la
    /// consola en vez de gris (Fer, 11 dic 2026: «los sigo viendo crudos… ponles color»). nil = vidrio blanco.
    var veladura: UInt32? = nil

    // Medidas del vidrio (alfas sobre papel). Apretado sube todo; sobre el juego, un poco más de cuerpo para leerse.
    /// Para piezas que piden su propio cuerpo (el pozo de la palanca, casi vacío).
    var cuerpoArribaFijo: CGFloat?
    var cuerpoAbajoFijo: CGFloat?
    var cuerpoArriba: CGFloat { cuerpoArribaFijo ?? (presionado ? 0.34 : (sobreJuego ? 0.14 : 0.1)) }
    var cuerpoAbajo: CGFloat { cuerpoAbajoFijo ?? (presionado ? 0.2 : (sobreJuego ? 0.06 : 0.03)) }
    /// Sin brillos (JC-A): el reflejo de arriba solo cuando el dedo lo enciende.
    var brillo: CGFloat { presionado ? 0.3 : 0 }
    /// La banda de luz justo adentro de la orilla: el grosor del vidrio que dobla la luz.
    var lente: CGFloat { presionado ? 0.2 : 0.11 }
    var filoClaro: CGFloat { presionado ? 0.95 : 0.75 }
    var filoTenue: CGFloat { presionado ? 0.35 : 0.1 }
    var reflejo: CGFloat { presionado ? 0.6 : 0.36 }
    var letra: CGColor { tinte.map(esClaro) == true ? rgb(0x1a1a1c, 0.92) : rgb(papel, presionado ? 1 : 0.94) }
    /// Cuánto color lleva el cuerpo de un botón con tinte: se lee como el botón de la consola sin dejar de ser vidrio.
    var colorArriba: CGFloat { presionado ? 0.97 : (sobreJuego ? 0.88 : 0.84) }
    var colorAbajo: CGFloat { presionado ? 0.84 : (sobreJuego ? 0.72 : 0.68) }
    var veladuraArriba: CGFloat { presionado ? 0.78 : (sobreJuego ? 0.5 : 0.52) }
    var veladuraAbajo: CGFloat { presionado ? 0.55 : (sobreJuego ? 0.28 : 0.26) }
    /// La letra de un botón de color va más gruesa: delgada, sobre el gris o el amarillo, se veía rota (revisión del 8 dic).
    var peso: FuenteDePiel.Weight { tinte == nil ? .semibold : .bold }
    var letraTenue: CGColor { rgb(papel, presionado ? 0.9 : 0.62) }
}

/// Pinta papel con la opacidad que `dibujo` deja en una máscara gris (blanco = papel entero). Un PDF no guarda la
/// transparencia de un degradado (sale opaco: así se vio la primera vuelta, 4 dic), pero sí la de una máscara.
func pintarPapel(_ ctx: CGContext, _ caja: CGRect, color: UInt32 = papel, _ dibujo: (CGContext) -> Void) {
    let s: CGFloat = 4, caja = caja.integral
    let g = CGContext(data: nil, width: Int(caja.width * s), height: Int(caja.height * s), bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    g.setFillColor(gray: 0, alpha: 1); g.fill(CGRect(x: 0, y: 0, width: g.width, height: g.height))
    // Sin voltear: la fila de arriba de la imagen cae abajo en la piel (que va con y hacia abajo), y así queda derecha.
    g.scaleBy(x: s, y: s); g.translateBy(x: -caja.minX, y: -caja.minY)
    dibujo(g)
    ctx.saveGState()
    ctx.clip(to: caja, mask: g.makeImage()!)
    ctx.setFillColor(rgb(color)); ctx.fill(caja)
    ctx.restoreGState()
}

/// Un color claro (el amarillo, el gris de la X de GameCube) lleva la letra oscura para leerse.
func esClaro(_ hex: UInt32) -> Bool {
    let r = CGFloat(hex >> 16 & 0xff), g = CGFloat(hex >> 8 & 0xff), b = CGFloat(hex & 0xff)
    return (0.299 * r + 0.587 * g + 0.114 * b) / 255 > 0.62
}

/// Un color mezclado con blanco (t > 0) o con negro (t < 0).
func mezclar(_ hex: UInt32, _ t: CGFloat) -> UInt32 {
    func c(_ v: UInt32) -> UInt32 {
        let x = CGFloat(v)
        return UInt32(max(0, min(255, (t >= 0 ? x + (255 - x) * t : x * (1 + t)).rounded())))
    }
    return c(hex >> 16 & 0xff) << 16 | c(hex >> 8 & 0xff) << 8 | c(hex & 0xff)
}

func gris(_ valores: [(CGFloat, CGFloat)], _ lugares: [CGFloat]) -> CGGradient {
    CGGradient(colorSpace: CGColorSpaceCreateDeviceGray(), colorComponents: valores.flatMap { [$0.0, $0.1] }, locations: lugares, count: lugares.count)!
}

/// El vidrio de una figura cualquiera.
func vidrio(_ ctx: CGContext, _ figura: CGPath, _ v: Vidrio) {
    let caja = figura.boundingBoxOfPath
    let lado = min(caja.width, caja.height)
    let grosor = max(1, min(1.6, lado / 40))
    // 1. La sombra suave abajo (JC-A): el botón sale de la consola o se despega de un cielo claro; sobre negro no hace falta.
    if v.sobreJuego || v.sobreCuerpo {
        // Solo afuera: adentro el vidrio deja ver el juego tal cual (la primera vuelta lo ahumaba).
        ctx.saveGState()
        ctx.addRect(caja.insetBy(dx: -lado, dy: -lado)); ctx.addPath(figura); ctx.clip(using: .evenOdd)
        // Apretado baja: el botón se hunde y su sombra se acorta.
        ctx.setShadow(offset: CGSize(width: 0, height: lado * (v.presionado ? 0.03 : 0.07)), blur: lado * 0.16,
                      color: rgb(0x000000, v.presionado ? 0.22 : (v.sobreCuerpo ? 0.42 : 0.32)))
        ctx.addPath(figura); ctx.setFillColor(rgb(0x000000, 1)); ctx.fillPath()
        ctx.restoreGState()
    }
    let filo = figura.copy(strokingWithWidth: grosor, lineCap: .round, lineJoin: .round, miterLimit: 10)
    // 1b. El color de la consola: el cuerpo teñido, debajo del brillo y del filo de papel.
    // Con volumen (11 dic 2026): el color de base y, encima, el mismo más claro arriba y más hondo abajo, como un botón de
    // plástico traslúcido con luz de arriba. Antes era un color plano y se veía como una calcomanía.
    let arriba = CGPoint(x: caja.midX, y: caja.minY), abajo = CGPoint(x: caja.midX, y: caja.maxY)
    if let tinte = v.tinte {
        pintarPapel(ctx, caja, color: tinte) { g in
            g.addPath(figura); g.clip()
            g.drawLinearGradient(gris([(v.colorArriba, 1), (v.colorAbajo, 1)], [0, 1]), start: arriba, end: abajo, options: [])
        }
        pintarPapel(ctx, caja, color: mezclar(tinte, 0.42)) { g in
            g.addPath(figura); g.clip()
            g.drawLinearGradient(gris([(v.presionado ? 0.7 : 0.55, 1), (0, 1)], [0, 0.55]), start: arriba, end: abajo, options: [])
        }
        pintarPapel(ctx, caja, color: mezclar(tinte, -0.45)) { g in
            g.addPath(figura); g.clip()
            g.drawLinearGradient(gris([(0, 1), (v.presionado ? 0.3 : 0.55, 1)], [0.45, 1]), start: arriba, end: abajo, options: [])
        }
    } else if let veladura = v.veladura {
        pintarPapel(ctx, caja, color: veladura) { g in
            g.addPath(figura); g.clip()
            g.drawLinearGradient(gris([(v.veladuraArriba, 1), (v.veladuraAbajo, 1)], [0, 1]), start: arriba, end: abajo, options: [])
        }
    }
    pintarPapel(ctx, caja.insetBy(dx: -grosor, dy: -grosor)) { g in
        // 2. El cuerpo: se aclara hacia arriba.
        g.saveGState()
        g.addPath(figura); g.clip()
        g.drawLinearGradient(gris([(v.cuerpoArriba, 1), (v.cuerpoAbajo, 1)], [0, 1]),
                             start: CGPoint(x: caja.midX, y: caja.minY), end: CGPoint(x: caja.midX, y: caja.maxY), options: [])
        // 3. El brillo: una luz chica arriba a la izquierda (de ahí viene la luz).
        let foco = CGPoint(x: caja.minX + caja.width * 0.36, y: caja.minY + caja.height * 0.04)
        g.drawRadialGradient(gris([(1, v.brillo), (1, 0)], [0, 1]), startCenter: foco, startRadius: 0, endCenter: foco,
                             endRadius: max(caja.width, caja.height) * 0.42, options: [])
        // La lente: luz por dentro de la orilla que se apaga hacia el centro (varias capas finas: un borde duro dejaba
        // cuadritos en las puntas de la cruz, 4 dic), más clara arriba a la izquierda y abajo a la derecha.
        let capas = 7
        for i in 1...capas {
            g.saveGState()
            g.addPath(figura.copy(strokingWithWidth: lado * 0.26 * CGFloat(i) / CGFloat(capas), lineCap: .round, lineJoin: .round, miterLimit: 10)); g.clip()
            let a = v.lente / CGFloat(capas) * 1.6
            g.drawLinearGradient(gris([(1, a), (1, a * 0.15), (1, a * 0.15), (1, a * 0.8)], [0, 0.4, 0.65, 1]),
                                 start: CGPoint(x: caja.minX, y: caja.minY), end: CGPoint(x: caja.maxX, y: caja.maxY),
                                 options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            g.restoreGState()
        }
        // Apretado: el vidrio se enciende desde el centro, como si el dedo lo iluminara.
        if v.presionado {
            let centro = CGPoint(x: caja.midX, y: caja.midY)
            g.drawRadialGradient(gris([(1, 0.22), (1, 0)], [0, 1]), startCenter: centro, startRadius: 0, endCenter: centro,
                                 endRadius: max(caja.width, caja.height) * 0.55, options: [])
        }
        g.restoreGState()
        // 4. El filo: claro arriba a la izquierda, tenue en medio y otra vez claro abajo a la derecha (el reflejo del vidrio).
        g.saveGState()
        g.addPath(filo); g.clip()
        g.drawLinearGradient(gris([(v.filoClaro, 1), (v.filoTenue, 1), (v.filoTenue, 1), (v.reflejo, 1)], [0, 0.42, 0.7, 1]),
                             start: CGPoint(x: caja.minX, y: caja.minY), end: CGPoint(x: caja.maxX, y: caja.maxY),
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        g.restoreGState()
    }
}

// MARK: Letra

func fuente(_ alto: CGFloat, _ peso: FuenteDePiel.Weight) -> FuenteDePiel {
    let base = FuenteDePiel.systemFont(ofSize: alto, weight: peso)
    return base.fontDescriptor.withDesign(.rounded).flatMap { FuenteDePiel(descriptor: $0, size: alto) } ?? base
}

func anchoDeTexto(_ s: String, alto: CGFloat, peso: FuenteDePiel.Weight = .semibold) -> CGFloat {
    CTLineGetTypographicBounds(CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: fuente(alto, peso)])), nil, nil, nil)
}

/// Texto centrado en `centro` (o desde `izquierda`). La piel se dibuja con y hacia abajo; el texto necesita y hacia arriba.
func texto(_ ctx: CGContext, _ s: String, centro: CGPoint, alto: CGFloat, color: CGColor, peso: FuenteDePiel.Weight = .semibold,
           izquierda: CGFloat? = nil, sombra: Bool = false) {
    let font = fuente(alto, peso)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]))
    let ancho = CTLineGetTypographicBounds(line, nil, nil, nil)
    ctx.saveGState()
    if sombra { ctx.setShadow(offset: CGSize(width: 0, height: alto * 0.06), blur: alto * 0.25, color: rgb(0x000000, 0.45)) }
    ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    ctx.textPosition = CGPoint(x: izquierda ?? (centro.x - ancho / 2), y: centro.y + font.capHeight / 2)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

// MARK: Piezas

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

func capsula(_ r: CGRect) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: min(r.width, r.height) / 2, cornerHeight: min(r.width, r.height) / 2, transform: nil)
}

/// Un botón redondo con su letra (A, B, X, Y). El disco es un poco menor que el área de toque, para que respire.
func disco(_ ctx: CGContext, _ r: CGRect, _ letra: String, _ v: Vidrio) {
    let lado = min(r.width, r.height) * 0.92
    let d = CGRect(x: r.midX - lado / 2, y: r.midY - lado / 2, width: lado, height: lado)
    vidrio(ctx, CGPath(ellipseIn: d, transform: nil), v)
    texto(ctx, letra, centro: CGPoint(x: d.midX, y: d.midY), alto: lado * (letra.count > 1 ? 0.3 : 0.4), color: v.letra, peso: v.peso, sombra: v.sobreJuego)
}

/// Un gatillo u hombro (L, R, Z, LB…). No es la barra a lo ancho de antes: una cápsula compacta pegada a la orilla de su
/// lado, con la letra y una muesca que dice hacia dónde queda el hombro. El área de toque sigue siendo la grande.
func hombro(_ ctx: CGContext, _ r: CGRect, _ letra: String, izquierda: Bool, _ v: Vidrio) -> CGRect {
    // De pie (el DS en iPhones viejos los pone a los lados de la pantalla): una cápsula alta y delgada.
    if r.height > r.width {
        let ancho = min(r.width - 4, 30), alto = min(r.height * 0.8, ancho * 2.6)
        let c = CGRect(x: r.midX - ancho / 2, y: r.midY - alto / 2, width: ancho, height: alto)
        vidrio(ctx, capsula(c), v)
        texto(ctx, letra, centro: CGPoint(x: c.midX, y: c.midY), alto: ancho * 0.5, color: v.letra, sombra: v.sobreJuego)
        return c
    }
    let alto = min(r.height, max(26, r.height * 0.84))
    let ancho = min(r.width, max(alto * 2.1, anchoDeTexto(letra, alto: alto * 0.46) + alto * 1.3))
    let x = izquierda ? r.minX + min(12, max(0, r.width - ancho)) : r.maxX - min(12, max(0, r.width - ancho)) - ancho
    let c = CGRect(x: x, y: r.midY - alto / 2, width: ancho, height: alto)
    // La esquina de afuera arriba más redonda que las demás: sigue la curva de la pantalla del iPhone.
    let grande = alto * 0.5, chica = alto * 0.38
    let p = CGMutablePath()
    let (tl, tr, br, bl) = izquierda ? (grande, chica, chica, chica) : (chica, grande, chica, chica)
    p.move(to: CGPoint(x: c.minX + tl, y: c.minY))
    p.addLine(to: CGPoint(x: c.maxX - tr, y: c.minY)); p.addArc(tangent1End: CGPoint(x: c.maxX, y: c.minY), tangent2End: CGPoint(x: c.maxX, y: c.minY + tr), radius: tr)
    p.addLine(to: CGPoint(x: c.maxX, y: c.maxY - br)); p.addArc(tangent1End: CGPoint(x: c.maxX, y: c.maxY), tangent2End: CGPoint(x: c.maxX - br, y: c.maxY), radius: br)
    p.addLine(to: CGPoint(x: c.minX + bl, y: c.maxY)); p.addArc(tangent1End: CGPoint(x: c.minX, y: c.maxY), tangent2End: CGPoint(x: c.minX, y: c.maxY - bl), radius: bl)
    p.addLine(to: CGPoint(x: c.minX, y: c.minY + tl)); p.addArc(tangent1End: CGPoint(x: c.minX, y: c.minY), tangent2End: CGPoint(x: c.minX + tl, y: c.minY), radius: tl)
    p.closeSubpath()
    vidrio(ctx, p, v)
    texto(ctx, letra, centro: CGPoint(x: c.midX, y: c.midY), alto: alto * (letra.count > 1 ? 0.4 : 0.46), color: v.letra, sombra: v.sobreJuego)
    return c
}

/// La cruz: una sola pieza de vidrio con brazos redondeados y el centro hundido, sin flechas (JC-A, 15 dic 2026: las
/// flechas grandes la hacían ver de juguete; el dedo encuentra cada brazo por su forma).
func cruz(_ ctx: CGContext, _ r: CGRect, _ v: Vidrio) {
    let lado = min(r.width, r.height) * 0.94
    let c = CGRect(x: r.midX - lado / 2, y: r.midY - lado / 2, width: lado, height: lado)
    let b = lado * 0.34, cx = c.midX, cy = c.midY, radio = b * 0.32
    // Una sola orilla de 12 esquinas (unir dos rectángulos dejaba costuras por dentro y cuadritos oscuros, 4 dic).
    let x0 = c.minX, x1 = cx - b / 2, x2 = cx + b / 2, x3 = c.maxX, y0 = c.minY, y1 = cy - b / 2, y2 = cy + b / 2, y3 = c.maxY
    let puntos = [CGPoint(x: x1, y: y0), CGPoint(x: x2, y: y0), CGPoint(x: x2, y: y1), CGPoint(x: x3, y: y1), CGPoint(x: x3, y: y2),
                  CGPoint(x: x2, y: y2), CGPoint(x: x2, y: y3), CGPoint(x: x1, y: y3), CGPoint(x: x1, y: y2), CGPoint(x: x0, y: y2),
                  CGPoint(x: x0, y: y1), CGPoint(x: x1, y: y1)]
    let figura = CGMutablePath()
    figura.move(to: CGPoint(x: (puntos[0].x + puntos[1].x) / 2, y: y0))
    for i in 1...puntos.count {
        let esquina = puntos[i % puntos.count], siguiente = puntos[(i + 1) % puntos.count]
        let adentro = [2, 5, 8, 11].contains(i % puntos.count)   // las cuatro esquinas de adentro, más suaves
        figura.addArc(tangent1End: esquina, tangent2End: siguiente, radius: adentro ? radio * 0.6 : radio)
    }
    figura.closeSubpath()
    vidrio(ctx, figura, v)
    // El centro hundido: un círculo apenas más oscuro.
    let hueco = b * 0.56
    ctx.addEllipse(in: CGRect(x: cx - hueco / 2, y: cy - hueco / 2, width: hueco, height: hueco))
    ctx.setFillColor(rgb(0x000000, 0.18)); ctx.fillPath()
}

/// Un botón ancho que no es hombro (la Y de GameCube): una cápsula al centro de su área, con la letra grande.
func capsulaConLetra(_ ctx: CGContext, _ r: CGRect, _ letra: String, _ v: Vidrio) {
    let c = r.insetBy(dx: r.width * 0.04, dy: r.height * 0.06)
    vidrio(ctx, capsula(c), v)
    texto(ctx, letra, centro: CGPoint(x: c.midX, y: c.midY), alto: c.height * 0.42, color: v.letra, peso: v.peso, sombra: v.sobreJuego)
}

/// Start, Select, Back (JC-A, 15 dic 2026): un botón redondo y chico con su nombre abajo, como en la consola (antes, una
/// cápsula con el nombre adentro). Devuelve lo que se ve, el botón y su nombre juntos: eso es lo que debe caber en el toque.
func medidaPildora(_ r: CGRect, _ nombre: String) -> CGRect {
    let alto = altoDeRedondo(r)
    let m = medidasDeRedondo(alto)
    let ancho = max(m.boton, anchoDeTexto(nombre, alto: m.letra, peso: .medium) + 2)
    let total = m.boton + m.aire + m.letra * 1.2
    return CGRect(x: r.midX - ancho / 2, y: r.midY - total / 2, width: ancho, height: total)
}

/// El alto de referencia de Start y Select: el de su toque, entre 20 y `topeDeRedondo` puntos de la piel. En Delta el tope es
/// 42: con 26, de pie, crecer su marco no los agrandaba (Fer, 15 dic 2026: «están muy chiquitos»).
/// El tope: 26 en Xbox y GameCube; las pieles de Delta lo suben al armarse (`hacer-piel.swift`).
var topeDeRedondo: CGFloat = 26
func altoDeRedondo(_ r: CGRect) -> CGFloat { max(20, min(r.height * 0.9, topeDeRedondo)) }

/// El botón, el aire y la letra de Start y Select para un alto de referencia.
func medidasDeRedondo(_ alto: CGFloat) -> (boton: CGFloat, aire: CGFloat, letra: CGFloat) {
    (alto * 0.82, alto * 0.1, alto * 0.44)
}

/// La cápsula dentro de su área de toque: si el toque de Delta se va a un lado (Start del DS en iPhones viejos), la
/// cápsula se corre lo justo para quedar adentro, en vez de salirse del lado donde no se puede tocar.
func pildoraDentro(_ r: CGRect, _ nombre: String, toque: CGRect) -> CGRect {
    var p = medidaPildora(r, nombre)
    let t = toque.insetBy(dx: 2, dy: 2)
    if p.width <= t.width { p.origin.x = min(max(p.minX, t.minX), t.maxX - p.width) }
    if p.height <= t.height { p.origin.y = min(max(p.minY, t.minY), t.maxY - p.height) }
    return p
}

func pildora(_ ctx: CGContext, _ r: CGRect, _ nombre: String, _ v: Vidrio, toque: CGRect? = nil) -> CGRect {
    let p = toque.map { pildoraDentro(r, nombre, toque: $0) } ?? medidaPildora(r, nombre)
    let m = medidasDeRedondo(altoDeRedondo(r))
    let boton = CGRect(x: p.midX - m.boton / 2, y: p.minY, width: m.boton, height: m.boton)
    vidrio(ctx, CGPath(ellipseIn: boton, transform: nil), v)
    texto(ctx, nombre, centro: CGPoint(x: p.midX, y: boton.maxY + m.aire + m.letra * 0.6), alto: m.letra, color: v.letraTenue,
          peso: .medium, sombra: v.sobreJuego)
    return p
}

/// El botón de menú como «◉ Orbital» (o solo la marca si es cuadrado).
func botonOrbital(_ ctx: CGContext, _ r: CGRect, _ v: Vidrio) {
    vidrio(ctx, capsula(r), v)
    let lado = r.height * 0.74
    let conNombre = r.width > r.height * 1.5
    let caja = conNombre ? CGRect(x: r.minX + r.height * 0.24, y: r.midY - lado / 2, width: lado, height: lado)
                         : CGRect(x: r.midX - lado / 2, y: r.midY - lado / 2, width: lado, height: lado)
    let m = marca(en: caja)
    ctx.saveGState()
    if v.sobreJuego { ctx.setShadow(offset: .zero, blur: 3, color: rgb(0x000000, 0.4)) }
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.addPath(m.planeta); ctx.setFillColor(v.letra); ctx.fillPath()
    ctx.addPath(m.luna); ctx.setFillColor(luna); ctx.fillPath()
    ctx.endTransparencyLayer()
    ctx.restoreGState()
    if conNombre {
        texto(ctx, "Orbital", centro: CGPoint(x: 0, y: r.midY), alto: r.height * 0.46, color: v.letra, izquierda: caja.maxX + r.height * 0.16, sombra: v.sobreJuego)
    }
}

/// El ancho que necesita «◉ Orbital» a un alto dado (para buscarle lugar).
func anchoOrbital(alto: CGFloat) -> CGFloat { alto * 0.24 + alto * 0.74 + alto * 0.16 + anchoDeTexto("Orbital", alto: alto * 0.46) + alto * 0.5 }

/// La palanca: el aro va en el fondo (un pozo de vidrio que se ve a través, con su orilla y una guía por dentro); la bolita
/// que se mueve es su propio dibujo (`bolita`). Antes el aro era un disco lleno y se veía como una bola negra (4 dic).
func aro(_ ctx: CGContext, _ r: CGRect, _ v: Vidrio) {
    let lado = min(r.width, r.height) * 0.94
    let a = CGRect(x: r.midX - lado / 2, y: r.midY - lado / 2, width: lado, height: lado)
    var pozo = v; pozo.presionado = false; pozo.tinte = nil   // el pozo va sin color; el color es de la bolita
    pozo.cuerpoArribaFijo = 0.05; pozo.cuerpoAbajoFijo = 0.02
    vidrio(ctx, CGPath(ellipseIn: a, transform: nil), pozo)
    let guia = a.insetBy(dx: lado * 0.2, dy: lado * 0.2)
    ctx.addEllipse(in: guia); ctx.setStrokeColor(rgb(papel, 0.14)); ctx.setLineWidth(1); ctx.setLineDash(phase: 0, lengths: [2, 4]); ctx.strokePath()
    ctx.setLineDash(phase: 0, lengths: [])
}

func bolita(en url: URL, lado: CGFloat, _ v: Vidrio) {
    var caja = CGRect(x: 0, y: 0, width: lado, height: lado)
    let ctx = CGContext(url as CFURL, mediaBox: &caja, nil)!
    ctx.beginPDFPage(nil)
    ctx.translateBy(x: 0, y: lado); ctx.scaleBy(x: 1, y: -1)
    var fuerte = v; fuerte.presionado = true
    vidrio(ctx, CGPath(ellipseIn: caja.insetBy(dx: lado * 0.12, dy: lado * 0.12), transform: nil), fuerte)
    ctx.endPDFPage(); ctx.closePDF()
}

// MARK: El área de toque

/// Regla (Fer, 8 dic 2026, «cheques botones, cheques todo»): cada botón se toca en al menos 44 puntos, aunque se vea más
/// chico (las píldoras de Start y Select, los hombros delgados). El área crece hacia el espacio libre, sin meterse en la de
/// otro botón (Delta aprieta todos los que tienen el dedo) ni salirse de la piel. `minimo` va en puntos de la piel: más que
/// 44 cuando la piel se ve más chica que su tamaño (el Duo cerrado la achica).
func agrandarToques(_ items: inout [[String: Any]], tam: CGSize, minimo: CGFloat, base: [String: Double]? = nil, evitar: [CGRect] = []) {
    func bordes(_ i: [String: Any]) -> (t: CGFloat, l: CGFloat, b: CGFloat, r: CGFloat) {
        let e = i["extendedEdges"] as? [String: Double] ?? base ?? [:]
        return (CGFloat(e["top"] ?? 0), CGFloat(e["left"] ?? 0), CGFloat(e["bottom"] ?? 0), CGFloat(e["right"] ?? 0))
    }
    func toque(_ i: [String: Any]) -> CGRect? {
        guard let f = rect(i["frame"]) else { return nil }
        let e = bordes(i)
        return CGRect(x: f.minX - e.l, y: f.minY - e.t, width: f.width + e.l + e.r, height: f.height + e.t + e.b)
    }
    let piel = CGRect(origin: .zero, size: tam)
    // Todos crecen por turnos, un punto por lado a la vez, para que el primero no se quede con el espacio del de al lado. Lo
    // que sale de la piel no se toca (la pantalla termina ahí) y no cuenta: si no, un toque que ya salía por la orilla no
    // podía crecer hacia ningún lado («Orbital» del GBC en el SE).
    var toques = items.map { toque($0).map { $0.intersection(piel) } }
    /// Dos toques se enciman si comparten área (tocarse por el borde no cuenta).
    func encima(_ a: CGRect, _ b: CGRect) -> Bool {
        let i = a.intersection(b)
        return !i.isNull && i.width > 0.01 && i.height > 0.01
    }
    /// El punto que se agrega al crecer hacia un lado: solo eso se compara con los vecinos. Lo que ya se encimaba de antes
    /// (un punto, de los bordes de Delta) no lo frena, pero tampoco deja meterse más (cuarta revisión del 14 dic 2026: Start
    /// y Select del DS quedaban 8 puntos encimados en el Duo cerrado).
    func franja(_ t: CGRect, _ dx: CGFloat, _ dy: CGFloat, _ dw: CGFloat, _ dh: CGFloat) -> CGRect {
        if dx < 0 { return CGRect(x: t.minX - 1, y: t.minY, width: 1, height: t.height) }
        if dw > 0 { return CGRect(x: t.maxX, y: t.minY, width: 1, height: t.height) }
        if dy < 0 { return CGRect(x: t.minX, y: t.minY - 1, width: t.width, height: 1) }
        return CGRect(x: t.minX, y: t.maxY, width: t.width, height: 1)
    }
    /// Lo que no puede tapar: las pantallas del juego, salvo la suya y la que solo se ve y le toca cruzar (`creceSobre`).
    func evitarDe(_ n: Int, _ f: CGRect) -> [CGRect] {
        let sobre = rect(items[n]["creceSobre"])
        return evitar.filter { !$0.intersects(f) && $0 != sobre }
    }
    let crecen = items.indices.filter { n in
        items[n]["thumbstick"] == nil && (items[n]["inputs"] as? [String: String])?["x"] == nil && toques[n] != nil   // ni palanca ni pantalla táctil
    }
    for _ in 0..<80 {
        var creció = false
        for n in crecen {
            guard var t = toques[n], let f = rect(items[n]["frame"]) else { continue }
            let falta = (w: t.width < minimo, h: t.height < minimo)
            if !falta.w && !falta.h { continue }
            let otros = toques.indices.filter { $0 != n }.compactMap { toques[$0] } + evitarDe(n, f)
            for (dx, dy, dw, dh) in [(-1.0, 0.0, 1.0, 0.0), (0.0, 0.0, 1.0, 0.0), (0.0, -1.0, 0.0, 1.0), (0.0, 0.0, 0.0, 1.0)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
                if (dw > 0 && t.width >= minimo) || (dh > 0 && t.height >= minimo) { continue }
                let prueba = CGRect(x: t.minX + dx, y: t.minY + dy, width: t.width + dw, height: t.height + dh)
                let nuevo = franja(t, dx, dy, dw, dh)
                if piel.contains(prueba) && !otros.contains(where: { encima($0, nuevo) }) { t = prueba; creció = true }
            }
            toques[n] = t
        }
        if !creció { break }
    }
    // Si aún le falta y lo que le estorba es lo que le sobra a otro (un toque de más de `minimo` que no es su dibujo), el otro
    // cede un punto de su lado y este crece uno: Start del DS en el Duo cerrado, entre «Orbital» y Select.
    for _ in 0..<80 {
        var creció = false
        for n in crecen {
            guard var t = toques[n], let f = rect(items[n]["frame"]) else { continue }
            for (dx, dy, dw, dh) in [(0.0, -1.0, 0.0, 1.0), (0.0, 0.0, 0.0, 1.0), (-1.0, 0.0, 1.0, 0.0), (0.0, 0.0, 1.0, 0.0)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
                if (dh > 0 && t.height >= minimo) || (dw > 0 && t.width >= minimo) { continue }
                let prueba = CGRect(x: t.minX + dx, y: t.minY + dy, width: t.width + dw, height: t.height + dh)
                let nuevo = franja(t, dx, dy, dw, dh)
                guard piel.contains(prueba), !evitarDe(n, f).contains(where: { encima($0, nuevo) }) else { continue }
                var cedidos: [(Int, CGRect)] = []
                var puede = true
                for m in toques.indices where m != n {
                    guard let o = toques[m], encima(o, nuevo) else { continue }
                    guard crecen.contains(m), let fm = rect(items[m]["frame"]) else { puede = false; break }
                    let cedido: CGRect
                    switch (dx, dy, dw, dh) {   // se recorta justo hasta donde llega el que crece
                    case (0, -1, _, _): cedido = CGRect(x: o.minX, y: o.minY, width: o.width, height: prueba.minY - o.minY)   // está arriba
                    case (0, 0, 0, _): cedido = CGRect(x: o.minX, y: prueba.maxY, width: o.width, height: o.maxY - prueba.maxY) // abajo
                    case (-1, _, _, _): cedido = CGRect(x: o.minX, y: o.minY, width: prueba.minX - o.minX, height: o.height)  // a la izquierda
                    default: cedido = CGRect(x: prueba.maxX, y: o.minY, width: o.maxX - prueba.maxX, height: o.height)       // a la derecha
                    }
                    let sobra = dh > 0 ? cedido.height >= minimo : cedido.width >= minimo
                    guard sobra, cedido.contains(fm), !encima(cedido, nuevo) else { puede = false; break }
                    cedidos.append((m, cedido))
                }
                guard puede else { continue }
                for (m, c) in cedidos { toques[m] = c }
                t = prueba; creció = true
            }
            toques[n] = t
        }
        if !creció { break }
    }
    for n in items.indices { items[n]["creceSobre"] = nil }   // solo para crecer; no va en la piel
    for n in crecen {
        guard let t = toques[n], let f = rect(items[n]["frame"]) else { continue }
        items[n]["extendedEdges"] = ["top": Double(f.minY - t.minY), "left": Double(f.minX - t.minX),
                                     "bottom": Double(t.maxY - f.maxY), "right": Double(t.maxX - f.maxX)]
    }
}

/// Dónde se ve cada acomodo de la piel, parado (acostado, girado): el iPhone más chico que lo usa y el Duo cerrado, que
/// achica la piel de iPhone. De ahí sale cuánto mide el dedo (44 puntos) en puntos de la piel.
let pantallasDelAcomodo: [String: [CGSize]] = [
    "edgeToEdge": [CGSize(width: 375, height: 812), CGSize(width: 466, height: 678), CGSize(width: 402, height: 874)],
    "standard": [CGSize(width: 375, height: 667)],
    "inner": [CGSize(width: 669, height: 951)],
    "outer": [CGSize(width: 466, height: 678)],
]

/// `acostado`: la postura de la piel. Sin él, se adivina por su forma; pero la estándar de pie del GBA y del GBC mide 320×240
/// (solo los controles, más ancha que alta) y se tomaba por acostada: el dedo salía de 28 en vez de 38 y Select y «Orbital»
/// medían 42 en el SE (revisión del 14 dic 2026).
/// Lo que no se usa a los lados en cada acomodo, parado, en puntos de la pantalla: el Duo cerrado deja 84 a la derecha
/// (OrbitalAreaSeguraTests de iCube, 14 dic 2026). Va a la par que el revisor (`revisar-control.swift`).
let ladosNoSegurosDelAcomodo: [String: (izq: CGFloat, der: CGFloat, ancho: CGFloat)] = ["outer": (0, 84, 466)]

/// Lo mismo en puntos de la piel; acostado, nada (los botones van en las franjas de los lados).
func ladosNoSeguros(tipo: String, tam: CGSize, acostado: Bool) -> (izq: CGFloat, der: CGFloat) {
    guard !acostado, let l = ladosNoSegurosDelAcomodo[tipo] else { return (0, 0) }
    return (l.izq * tam.width / l.ancho, l.der * tam.width / l.ancho)
}

func minimoDeToque(tipo: String, tam: CGSize, acostado: Bool? = nil) -> CGFloat {
    let acostado = acostado ?? (tam.width > tam.height)
    let escalas = (pantallasDelAcomodo[tipo] ?? [CGSize(width: 375, height: 812)]).map { p -> CGFloat in
        let c = acostado ? CGSize(width: p.height, height: p.width) : p
        return min(c.width / tam.width, c.height / tam.height)
    }
    return 44 / (escalas.min() ?? 1)
}
