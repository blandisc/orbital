// CT-A (Fernando, 3 dic 2026: «me gusta más el tipo minimalista»): el control de Orbital para las apps de consola (Xbox en
// DukeX, GameCube en iCube), el mismo en todas. El juego ocupa la pantalla (acostado, todo el alto; parado, arriba) y los
// botones flotan encima, sueltos y transparentes: un disco de vidrio con borde claro y su letra en papel, la cruz, las
// palancas y, en el lugar del menú, la marca «◉ Orbital», que abre la pausa de Orbital. Acostado la piel es «translucent»: la
// app la dibuja encima del juego con la transparencia de «Qué tanto se ven» (Ajustes para jugar); de pie, la franja de los
// botones es el cuerpo de la consola, de su color, y va entera (JC-B, 15 dic 2026). Las medidas del tacto no cambian,
// salvo el menú, que crece hasta abarcar la marca. Con un control conectado, las apps esconden la piel solas.
//
// Uso (corre en la Mac):
//   cat vidrio.swift piel-transparente.swift | xcrun swift - <Original.manicskin> <salida.manicskin> <consola xbox|gamecube>
// (vidrio.swift trae el dibujo de cada pieza, el mismo de GBA y DS).

let args = CommandLine.arguments
guard args.count == 4 else { FileHandle.standardError.write("Uso: piel-transparente <Original.manicskin> <salida.manicskin> <consola>\n".data(using: .utf8)!); exit(1) }
let origen = URL(fileURLWithPath: args[1]), salida = URL(fileURLWithPath: args[2]), consola = args[3]
// Xbox acostado: Back y Start crecen con su casilla (Fer, 15 dic 2026); GameCube se queda en 26.
if consola == "xbox" { topeDeRedondo = 34 }

let trabajo = FileManager.default.temporaryDirectory.appendingPathComponent("piel-transparente-\(UUID().uuidString)")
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

/// Cómo se llama cada botón en cada consola (lo que dice el botón de verdad).
let nombres: [String: [String: String]] = [
    "xbox": ["a": "A", "b": "B", "x": "X", "y": "Y", "l1": "LB", "r1": "RB", "l2": "LT", "r2": "RT", "l3": "LS", "r3": "RS",
             "start": "Start", "select": "Back"],
    "gamecube": ["a": "A", "b": "B", "x": "X", "y": "Y", "r1": "Z", "l2": "L", "r2": "R", "start": "Start"],
]
/// Los colores de los botones en la consola de verdad (Fer, 8 dic 2026). GameCube: A verde, B roja, X y Y grises, Z morada y
/// la palanca C amarilla. Xbox (el control Duke): A verde, B roja, X azul, Y amarilla. Lo que no está aquí va en vidrio sin color.
let colores: [String: [String: UInt32]] = [
    "gamecube": ["a": 0x28a55b, "b": 0xd8343f, "x": 0xc9c7c2, "y": 0xc9c7c2, "r1": 0x6c5bd4, "palancaC": 0xf5c000],
    "xbox": ["a": 0x3aae4a, "b": 0xd9302c, "x": 0x2f6fd6, "y": 0xecc423],
]

/// El juego: acostado, todo el alto de la pantalla con su forma (4:3), al centro; parado, a lo ancho arriba, donde estaba.
func pantallaGrande(_ r: CGRect, tam: CGSize, acostado: Bool, alto: Bool = false) -> CGRect {
    let forma = r.width / r.height
    if alto {
        // Opción B (cuarta revisión del 14 dic 2026): la izquierda en una sola columna, la derecha en dos; el juego, lo demás.
        let ancho = tam.width - franjasAlto.izq - franjasAlto.der
        return CGRect(x: franjasAlto.izq, y: (tam.height - ancho / forma) / 2, width: ancho, height: ancho / forma)
    }
    if acostado {
        // Las franjas de los lados guardan al menos `franjaMinima` para los botones (en un iPhone sin muesca el juego encoge).
        let alto = tam.height, ancho = min(tam.width - 2 * franjaMinima, alto * forma)
        return CGRect(x: (tam.width - ancho) / 2, y: (tam.height - ancho / forma) / 2, width: ancho, height: ancho / forma)
    }
    let ancho = tam.width
    return CGRect(x: 0, y: r.minY, width: ancho, height: ancho / forma)
}

/// Lo mínimo de cada franja a los lados del juego acostado: ahí viven los botones, sin tapar el juego.
let franjaMinima: CGFloat = 150

/// Acostado en una pantalla alta (el Duo, cerrado y abierto: lo que queda entre sus lados mide menos de `formaAlto` de ancho
/// por alto), las apps usan la piel `landscapeAlto` (Fer, 14 dic 2026: más ancho para el juego, opción B; antes 364 puntos de
/// ancho en el Duo cerrado). Mide lo del Duo cerrado entre sus lados (594×466): ahí cada punto de la piel es un punto.
let tamAlto = CGSize(width: 594, height: 466)
let formaAlto: CGFloat = 1.5
/// Quinta revisión del 14 dic 2026: la izquierda lleva la cruz con cada brazo de 44 (su casilla mide 115) y la derecha una
/// sola columna de toques de 44 y aire (71). El juego, lo demás: 400 × 300 (antes 420 × 315, con la cruz de 66 y brazos de
/// unos 22 puntos).
let franjasAlto = (izq: CGFloat(123), der: CGFloat(71))
/// Las pantallas acostadas que usan la piel alta (entre sus lados): Duo cerrado y Duo abierto.
let altoEntreLados: [CGSize] = [CGSize(width: 594, height: 466), CGSize(width: 867, height: 669)]

/// Control acostado (Fernando, 4 dic 2026: «no sirve el control cuando lo acuestas… se ve feo»): cada botón va en su lado,
/// como en el control de verdad, y nada toca el juego (lo revisa `revisarAcostado`). Xbox: izquierda LT·LB, palanca, cruz,
/// Back·LS y «Orbital»; derecha RB·RT, Y, X·B, A, palanca y RS·Start. GameCube: izquierda L, palanca, cruz y «Orbital»;
/// derecha Z·R, Y, A grande con la X, B·Start y la palanca C.
/// 14 dic 2026 (las 19 fallas acostadas: RS de 33 puntos, X y Y de GameCube con el Duo cerrado…): cada franja de los lados se
/// reparte en renglones y cada botón tiene su casilla, que es su toque (`toqueDe`) y mide `minimo` por lado (44 puntos en la
/// pantalla donde la piel queda más chica, el Duo cerrado). Lo que se ve es más chico y va al centro de su casilla (los
/// gatillos, del ancho que los dibuja `hombro`, para que se vean donde se tocan); las
/// casillas no se enciman, así que cada toque llega a su botón.
let toqueDe = "orbitalToque"

func acomodarAcostado(_ items: [[String: Any]], juego: CGRect, tam: CGSize, minimo: CGFloat, alto: Bool = false) -> [[String: Any]] {
    let orilla: CGFloat = 4, aire: CGFloat = 4, m = ceil(minimo)
    var casilla: [String: CGRect] = [:], dibujo: [String: CGRect] = [:]
    var palancaIzq = CGRect.zero, palancaDer = CGRect.zero, cruzMarco = CGRect.zero, cruzCasilla = CGRect.zero
    /// Lo que se ve, de `w`×`h`, al centro de su casilla (nunca más grande que ella).
    func centrado(_ c: CGRect, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        let w = min(w, c.width), h = min(h, c.height)
        return CGRect(x: c.midX - w / 2, y: c.midY - h / 2, width: w, height: h)
    }
    func cuadro(_ c: CGRect, _ lado: CGFloat) -> CGRect { centrado(c, lado, lado) }
    /// La cruz (quinta revisión del 14 dic 2026): su casilla es su toque, y lo que se ve va al centro, del tamaño con el que
    /// cada brazo (una dirección, sola o en diagonal) mide `m` de hondo desde la orilla de la casilla. DukeX cuenta una
    /// dirección pasado el 28 % del medio lado de lo dibujado (14 % del lado); iCube, fuera del 18 % del lado desde el centro.
    /// Lo revisa `brazo` en revisar-control.swift.
    func ponerCruz(_ c: CGRect) {
        let k: CGFloat = consola == "gamecube" ? 0.18 : 0.14, lado = min(c.width, c.height)
        cruzCasilla = cuadro(c, lado)
        cruzMarco = cuadro(c, min(lado, max(48, (lado / 2 - m - 1) / k)))
    }
    /// Un renglón de la franja, de `alto`, partido en `n` casillas iguales.
    func renglon(_ franja: CGRect, _ y: inout CGFloat, _ alto: CGFloat, _ n: Int = 1) -> [CGRect] {
        let ancho = (franja.width - aire * CGFloat(n - 1)) / CGFloat(n)
        defer { y += alto + aire }
        return (0..<n).map { CGRect(x: franja.minX + CGFloat($0) * (ancho + aire), y: y, width: ancho, height: alto) }
    }
    let izq = CGRect(x: orilla, y: orilla, width: juego.minX - 2 * orilla, height: tam.height - 2 * orilla)
    let der = CGRect(x: juego.maxX + orilla, y: orilla, width: tam.width - juego.maxX - 2 * orilla, height: tam.height - 2 * orilla)
    /// Una palanca con su botón (LS o RS) al lado, en el mismo renglón.
    func palancaConBoton(_ franja: CGRect, _ y: inout CGFloat, alto: CGFloat) -> (palanca: CGRect, boton: CGRect) {
        let lado = min(franja.width - m - aire, 116, alto)
        let p = CGRect(x: franja.minX, y: y, width: lado, height: lado)
        let b = CGRect(x: franja.maxX - m, y: y + (lado - m) / 2, width: m, height: m)
        y += lado + aire
        return (p, b)
    }
    /// La derecha de Xbox: RB·RT, Y, X·B, A y la palanca con RS a su lado. En la piel alta (una columna): RB, RT, Y, X, B, A,
    /// RS y la palanca.
    func derechaDeXbox() {
        var y = der.minY
        let disco: CGFloat = 46
        if alto {
            let hueco = max(0, (der.height - 7 * (m + aire) - m) / 8)
            for n in ["r1", "r2", "y", "x", "b", "a", "r3"] {
                let c = renglon(der, &y, m)[0]; y += hueco
                casilla[n] = c
                if ["y", "x", "b", "a"].contains(n) { dibujo[n] = cuadro(c, disco) }
            }
            dibujo["r3"] = cuadro(casilla["r3"]!, 36)
            palancaDer = cuadro(CGRect(x: der.minX, y: y, width: der.width, height: der.maxY - y), min(der.width, 116, der.maxY - y))
            for n in ["l1", "l2", "r1", "r2"] { if let c = casilla[n] { dibujo[n] = centrado(c, 64, 34) } }
            return
        }
        let rr = renglon(der, &y, m, 2)
        casilla["r1"] = rr[0]; casilla["r2"] = rr[1]
        let yb = renglon(der, &y, m)[0], xb = renglon(der, &y, m, 2), ab = renglon(der, &y, m)[0]
        casilla["y"] = yb; dibujo["y"] = cuadro(yb, disco)
        casilla["x"] = xb[0]; dibujo["x"] = cuadro(xb[0], disco)
        casilla["b"] = xb[1]; dibujo["b"] = cuadro(xb[1], disco)
        casilla["a"] = ab; dibujo["a"] = cuadro(ab, disco)
        let (pDer, rs) = palancaConBoton(der, &y, alto: min(100, der.maxY - y))
        palancaDer = pDer
        casilla["r3"] = rs; dibujo["r3"] = cuadro(rs, 36)
        for n in ["l1", "l2", "r1", "r2"] { if let c = casilla[n] { dibujo[n] = centrado(c, 64, 34) } }
    }
    if consola == "gamecube" {
        // Izquierda: L, palanca, cruz y «Orbital»; lo que sobra de alto va entre los renglones.
        // En la piel alta (opción B) Start pasa a la izquierda, arriba de «Orbital»: a la derecha, en media franja, su
        // cápsula se salía de la pantalla.
        let filas: CGFloat = alto ? 3 : 2
        let resto = izq.height - filas * m - (filas + 1) * aire
        // Quinta revisión: primero la cruz (hasta 124, para que sus brazos midan `m`), luego la palanca con lo que queda.
        let cruzLado = min(izq.width, 124, resto - 80), palanca = min(izq.width, 120, resto - cruzLado)
        let hueco = (resto - palanca - cruzLado) / 3
        var y = izq.minY
        let l = renglon(izq, &y, m)[0]; y += hueco
        palancaIzq = cuadro(CGRect(x: izq.minX, y: y, width: izq.width, height: palanca), palanca); y += palanca + aire + hueco
        ponerCruz(CGRect(x: izq.minX, y: y, width: izq.width, height: cruzLado)); y += cruzLado + aire + hueco
        let startIzq = alto ? renglon(izq, &y, m)[0] : nil
        let menu = renglon(izq, &y, m)[0]
        casilla["l2"] = l; dibujo["l2"] = centrado(l, 70, 38)
        casilla["menu"] = menu
        // Derecha: Z·R, Y, A con la X, B·Start y la palanca C.
        y = der.minY
        // En la piel alta, una sola columna: Z, R, Y, X, A y B (quinta revisión: la izquierda creció para la cruz).
        let zr = alto ? [renglon(der, &y, m)[0], renglon(der, &y, m)[0]] : renglon(der, &y, m, 2)
        casilla["r1"] = zr[0]; dibujo["r1"] = cuadro(zr[0], 40)
        casilla["r2"] = zr[1]; dibujo["r2"] = centrado(zr[1], 66, 34)
        let yb = renglon(der, &y, m)[0]; casilla["y"] = yb; dibujo["y"] = centrado(yb, 70, 36)
        let altoA = m + 10
        if alto {
            let x = renglon(der, &y, m)[0], a = CGRect(x: der.minX, y: y, width: der.width, height: altoA); y += altoA + aire
            casilla["a"] = a; dibujo["a"] = cuadro(a, 60); casilla["x"] = x; dibujo["x"] = cuadro(x, 44)
        } else {
            let a = CGRect(x: der.minX, y: y, width: der.width - m - aire, height: altoA)
            let x = CGRect(x: a.maxX + aire, y: y, width: m, height: altoA); y += altoA + aire
            casilla["a"] = a; dibujo["a"] = cuadro(a, 60); casilla["x"] = x; dibujo["x"] = cuadro(x, 44)
        }
        if let startIzq {
            let b = renglon(der, &y, m)[0]
            casilla["b"] = b; dibujo["b"] = cuadro(b, 42); casilla["start"] = startIzq; dibujo["start"] = centrado(startIzq, 54, 26)
        } else {
            let bs = renglon(der, &y, m, 2)
            casilla["b"] = bs[0]; dibujo["b"] = cuadro(bs[0], 42); casilla["start"] = bs[1]; dibujo["start"] = centrado(bs[1], 54, 26)
        }
        let c = min(der.width, 90, der.maxY - y)
        palancaDer = cuadro(CGRect(x: der.minX, y: y, width: der.width, height: der.maxY - y), c)
    } else if alto {
        // Opción B, quinta revisión: la izquierda lleva LT·LB, la palanca con LS, la cruz, Back·Start y «Orbital»; la derecha,
        // una columna (`derechaDeXbox`).
        let cruzLado = min(izq.width, 124)
        let resto = izq.height - 3 * m - 5 * aire - cruzLado
        let palanca = min(izq.width - m - aire, 116, resto)
        let hueco = max(0, (resto - palanca) / 2)
        var y = izq.minY
        let hombros = renglon(izq, &y, m, 2); y += hueco
        let (pIzq, ls) = palancaConBoton(izq, &y, alto: palanca)
        palancaIzq = pIzq
        ponerCruz(CGRect(x: izq.minX, y: y, width: izq.width, height: cruzLado)); y += cruzLado + aire + hueco
        let bs = renglon(izq, &y, m, 2), menu = renglon(izq, &y, m)[0]
        casilla["l2"] = hombros[0]; casilla["l1"] = hombros[1]
        casilla["l3"] = ls; dibujo["l3"] = cuadro(ls, 36)
        casilla["select"] = bs[0]; dibujo["select"] = centrado(bs[0], 62, 34)
        casilla["start"] = bs[1]; dibujo["start"] = centrado(bs[1], 62, 34)
        casilla["menu"] = menu
        derechaDeXbox()
    } else {
        // Izquierda: LT·LB, palanca con LS a su lado, cruz, Back·Start y «Orbital». Derecha: RB·RT, Y, X·B, A y la palanca
        // con RS a su lado. Tercera revisión del 14 dic 2026: entre las áreas seguras de los lados la piel queda más chica
        // (el Duo cerrado), y con RS·Start en su propio renglón la palanca derecha ya no llegaba a 44.
        let resto = izq.height - 3 * m - 4 * aire
        // Quinta revisión: primero la cruz (hasta 124, para que sus brazos midan `m`), luego la palanca con lo que queda.
        let cruzLado = min(izq.width, 124, resto - 68), palanca = min(izq.width - m - aire, 116, resto - cruzLado)
        let hueco = (resto - palanca - cruzLado) / 2
        var y = izq.minY
        let hombros = renglon(izq, &y, m, 2); y += hueco
        let (pIzq, ls) = palancaConBoton(izq, &y, alto: palanca)
        palancaIzq = pIzq
        ponerCruz(CGRect(x: izq.minX, y: y, width: izq.width, height: cruzLado)); y += cruzLado + aire + hueco
        let bs = renglon(izq, &y, m, 2), menu = renglon(izq, &y, m)[0]
        casilla["l2"] = hombros[0]; casilla["l1"] = hombros[1]
        casilla["select"] = bs[0]; dibujo["select"] = centrado(bs[0], 62, 34)
        casilla["start"] = bs[1]; dibujo["start"] = centrado(bs[1], 62, 34)
        casilla["l3"] = ls; dibujo["l3"] = cuadro(ls, 36)
        casilla["menu"] = menu
        derechaDeXbox()
    }
    // «Orbital» con su ancho de siempre, al centro de su casilla (menuGrande lo corre 4 a la izquierda al crecerlo).
    // Xbox, un poco más grande (Fer, 15 dic 2026: Back, Start y Orbital «un poquito más grandes en modo acostado»).
    if let c = casilla["menu"] { dibujo["menu"] = (consola == "xbox" ? centrado(c, 104, 36) : centrado(c, 94, 30)).offsetBy(dx: 4, dy: 0) }
    // Regla (14 dic 2026): acostado, cada casilla mide `minimo` por lado, no se encima con otra ni toca el juego; si no, la
    // piel no se arma.
    var fallas: [String] = []
    if cruzCasilla != .zero { casilla["cruz"] = cruzCasilla }
    let lista = casilla.sorted { $0.key < $1.key }
    for (i, (n, c)) in lista.enumerated() {
        if min(c.width, c.height) < minimo - 0.5 { fallas.append("\(n) se toca en \(Int(c.width))×\(Int(c.height)), menos de \(Int(minimo))") }
        if c.intersects(juego) { fallas.append("el toque de \(n) se mete al juego") }
        for (o, d) in lista[(i + 1)...] where c.intersects(d) { fallas.append("el toque de \(n) se encima con el de \(o)") }
    }
    if !fallas.isEmpty {
        FileHandle.standardError.write("Toques acostados de \(consola): \(fallas.joined(separator: "; "))\n".data(using: .utf8)!)
        exit(1)
    }
    let sinBordes: [String: Double] = ["top": 0, "left": 0, "bottom": 0, "right": 0]
    var vistos: Set<String> = [], salida: [[String: Any]] = []
    for var item in items {
        if let inputs = item["inputs"] as? [String], inputs.count == 1 {
            // RT venía dos veces en la de DukeX; guardar y cargar rápido, invisibles sobre el juego, se van.
            if vistos.contains(inputs[0]) || ["quickSave", "quickLoad"].contains(inputs[0]) { continue }
            vistos.insert(inputs[0])
            guard let c = casilla[inputs[0]] else { continue }
            item["frame"] = dict(dibujo[inputs[0]] ?? c); item[toqueDe] = dict(c)
        } else if let d = item["inputs"] as? [String: String], d["up"] != nil, let f = rect(item["frame"]) {
            item["frame"] = dict(item["thumbstick"] != nil ? (f.midX > tam.width / 2 ? palancaDer : palancaIzq) : cruzMarco)
            if item["thumbstick"] == nil { item[toqueDe] = dict(cruzCasilla) }   // el toque de la cruz es su casilla
        }
        item["extendedEdges"] = sinBordes
        salida.append(item)
    }
    return salida
}

/// El toque de cada botón es su casilla (`toqueDe`): los bordes se calculan al final, cuando lo que se ve ya no se mueve.
func bordesDeCasilla(_ items: inout [[String: Any]]) {
    for n in items.indices {
        guard let c = rect(items[n][toqueDe]), let f = rect(items[n]["frame"]) else { continue }
        let t = c.union(f)
        items[n]["extendedEdges"] = ["top": Double(f.minY - t.minY), "left": Double(f.minX - t.minX),
                                     "bottom": Double(t.maxY - f.maxY), "right": Double(t.maxX - f.maxX)]
        items[n][toqueDe] = nil
    }
}

/// Parado (Fer, 13 y 14 dic 2026: «no ocupa los extremos de la derecha y la izquierda»): los botones van en una franja baja
/// al pie de la piel, para que en el Duo el juego vaya a todo lo ancho arriba y aun así cada botón se toque en 44 puntos.
/// La app crece la piel hasta el ancho con el alto que deja el juego (SkinLayout.wideStandingGame de iCube y ManicSkin de
/// DukeX): con el juego a lo ancho, al Duo cerrado (466×678) le quedan unos 288 puntos y al abierto (669×951) 409, así que la
/// franja mide a lo más 248 de la piel de Xbox (414 de ancho) y 220 de la de GameCube (375). Como en el control de verdad:
/// Xbox arriba LT·LB, «Orbital», RB·RT; abajo la palanca y la cruz en diagonal a la izquierda, Back·Start y LS·RS al centro,
/// A B X Y y la palanca derecha a la derecha. GameCube arriba L, «Orbital», Z y R; abajo la palanca y la cruz a la
/// izquierda, la Y ancha, la A grande con la B y la X, Start y la palanca C. Guardar y cargar rápido (invisibles encima del
/// juego) se van, como acostado: están en la pausa de Orbital. Lo que se ve puede ser chico; el toque crece a 44 puntos
/// después (`agrandarToques`).
/// Las medidas van en la piel a toda pantalla (414×896 de Xbox, 375×812 de GameCube); la de iPhone con botón (414×736)
/// las lleva pegadas al pie igual.
func parado(_ items: [[String: Any]], tam: CGSize, franja alto: CGFloat) -> [[String: Any]] {
    let alPie = tam.height - (consola == "gamecube" ? 812 : 896)
    func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y + alPie, width: w, height: h) }
    var lugar: [String: CGRect]
    var palancaIzq: CGRect, palancaDer: CGRect, cruzMarco: CGRect
    if consola == "gamecube" {
        lugar = [
            "l2": r(4, 576, 84, 44), "menu": r(108, 578, 94, 30), "r1": r(216, 576, 48, 44), "r2": r(270, 576, 101, 44),
            "y": r(239, 626, 66, 40), "a": r(245, 670, 60, 60), "x": r(309, 660, 42, 60), "b": r(192, 712, 44, 44),
            "start": r(240, 752, 54, 44),
        ]
        palancaIzq = r(4, 626, 100, 100); cruzMarco = r(108, 716, 80, 80); palancaDer = r(309, 734, 62, 62)
    } else {
        // La franja baja (el SE y el Duo abierto, que es donde Fer juega): CX-B con Back · «Orbital» · Start en la fila de hasta
        // abajo, como en las otras (Fer, 15 dic 2026: «Start, Back y Orbital… hasta abajo en modo parado»). A la izquierda la
        // cruz sobre la palanca de moverse; al centro la de la cámara; A B X Y a la derecha, y debajo de A B X Y y la cámara, la
        // fila de Back · «Orbital» · Start. Sin LS ni RS (doble toque en su palanca). La cruz mide 96 (en el SE cada brazo llega
        // a 44, lo mide el revisor).
        lugar = [
            "l2": r(4, 614, 68, 46), "l1": r(76, 614, 68, 46),
            "r1": r(270, 614, 68, 46), "r2": r(342, 614, 68, 46),
            "select": r(108, 812, 56, 50), "menu": r(186, 820, 104, 32), "start": r(312, 812, 56, 50),
            // ABXY a 49 de renglón: en el SE (375 de ancho) cada toque llega a 44 sin pisar al de al lado (14 dic 2026).
            "y": r(318, 664, 46, 46), "x": r(272, 713, 46, 46), "b": r(364, 713, 46, 46), "a": r(318, 762, 46, 46),
        ]
        cruzMarco = r(6, 668, 96, 96); palancaIzq = r(6, 766, 96, 96); palancaDer = r(134, 680, 104, 104)
    }
    // La alta (un iPhone de pie), con su propio acomodo en tres renglones para que los botones crezcan.
    let alta = alto >= 330 ? paradoAlto(alto: alto, tam: tam) : nil
    if let alta { (lugar, palancaIzq, palancaDer, cruzMarco) = alta }
    let sinBordes: [String: Double] = ["top": 0, "left": 0, "bottom": 0, "right": 0]
    var vistos: Set<String> = [], salida: [[String: Any]] = []
    for var item in items {
        if let inputs = item["inputs"] as? [String], inputs.count == 1 {
            // RT venía dos veces en la de DukeX; guardar y cargar rápido se van.
            if vistos.contains(inputs[0]) || ["quickSave", "quickLoad"].contains(inputs[0]) { continue }
            vistos.insert(inputs[0])
            guard let nuevo = lugar[inputs[0]] else { continue }   // un botón que esta consola no usa, fuera
            item["frame"] = dict(nuevo)
        } else if let d = item["inputs"] as? [String: String], d["up"] != nil, let f = rect(item["frame"]) {
            if item["thumbstick"] != nil {
                item["frame"] = dict(f.midX > tam.width / 2 ? palancaDer : palancaIzq)
            } else {
                item["frame"] = dict(cruzMarco)
            }
        }
        item["extendedEdges"] = sinBordes      // los bordes de la piel original eran para otro acomodo: crecen otra vez
        salida.append(item)
    }
    if alta == nil { salida = estirar(salida, a: alto, tam: tam) }
    // Regla (14 dic 2026): la franja mide lo que dice su piel; si crece de más, en esa pantalla el juego ya no va a todo lo
    // ancho, y si mide menos, queda un hueco sin botones. La piel no se arma.
    let marcos = salida.compactMap { rect($0["frame"]) }
    let franja = (marcos.map(\.maxY).max() ?? 0) - (marcos.map(\.minY).min() ?? 0)
    if abs(franja - alto) > 0.5 {
        FileHandle.standardError.write("Franja parada de \(consola) de \(franja) y no de \(alto)\n".data(using: .utf8)!)
        exit(1)
    }
    return salida
}

/// Parado, el control ocupa todo lo de abajo del juego (Fer, 14 dic 2026: «que el control de Xbox, cuando está en modo
/// parado, ocupe toda la pantalla»). Lo de abajo cambia de forma con la pantalla: un iPhone deja bajo el juego un cuadro más
/// alto que ancho; el SE y el Duo cerrado, uno casi cuadrado; el Duo abierto, uno ancho. Por eso hay tres pieles paradas,
/// enteras y con la franja de otro alto (de la piel; nunca se estira el dibujo): `portrait` (alta), `portraitMedio` y
/// `portraitAncho` (la de antes). La app usa la más alta que quepa con el juego a todo lo ancho arriba (ManicSkin de DukeX y
/// SkinLayout.standingVariant de iCube; el revisor hace lo mismo).
let franjasParadas: [String: [(postura: String, alto: CGFloat)]] = [
    "xbox": [("portrait", 500), ("portraitMedio", 370), ("portraitAncho", 248)],
    "gamecube": [("portrait", 448), ("portraitMedio", 336), ("portraitAncho", 220), ("portraitBajo", 186)],
]

/// La franja alta (la de un iPhone de pie, unos 500 de la piel): abajo del renglón de los gatillos, tres renglones como en
/// el control de verdad. Xbox: la palanca izquierda y A B X Y en diamante; Back, LS, RS y Start; la cruz y la palanca
/// derecha. GameCube: la palanca y la A grande con la B, la X y la Y; Start; la cruz y la palanca C. Todo pegado al pie.
func paradoAlto(alto: CGFloat, tam: CGSize) -> (lugar: [String: CGRect], palancaIzq: CGRect, palancaDer: CGRect, cruz: CGRect) {
    let cubo = consola == "gamecube"
    let pie = tam.height - (cubo ? 812 - 796 : 896 - 862), top = pie - alto, w = tam.width
    // La media (el SE y el Duo cerrado, unos 370): dos renglones grandes y lo chico (Back, LS, RS, Start) en un cuadro entre
    // la cruz y la palanca derecha; la alta, tres renglones.
    let tres = alto >= 440
    let y0 = top + (cubo ? (tres ? 54 : 50) : 56), medio: CGFloat = tres ? 50 : 0
    let grande = (pie - y0 - medio - (tres ? 16 : 8)) / 2   // el alto de los dos renglones grandes
    let y1 = y0 + grande + 8
    var lugar: [String: CGRect]
    let palanca = min(grande, 150)
    let palancaIzq = CGRect(x: 10, y: y0 + (grande - palanca) / 2, width: palanca, height: palanca)
    if cubo {
        lugar = ["l2": CGRect(x: 4, y: top, width: 84, height: 44), "menu": CGRect(x: 108, y: top + 2, width: 94, height: 30),
                 "r1": CGRect(x: 216, y: top, width: 48, height: 44), "r2": CGRect(x: 270, y: top, width: 101, height: 44),
                 "start": tres ? CGRect(x: w / 2 - 27, y: y1 + 3, width: 54, height: 44)
                     : CGRect(x: w / 2 - 27, y: pie - grande / 2 - 22, width: 54, height: 44)]
        // La A y sus vecinas, como en `parado` pero crecidas (su caja medía 159×130), a la derecha.
        let base: [String: CGRect] = ["y": CGRect(x: 239, y: 626, width: 66, height: 40), "a": CGRect(x: 245, y: 670, width: 60, height: 60),
                                      "x": CGRect(x: 309, y: 660, width: 42, height: 60), "b": CGRect(x: 192, y: 712, width: 44, height: 44)]
        let f = min(grande / 130, (w - 8 - palancaIzq.maxX - 8) / 159)
        let ox = w - 8 - 159 * f, oy = y0 + (grande - 130 * f) / 2
        for (k, r) in base { lugar[k] = CGRect(x: ox + (r.minX - 192) * f, y: oy + (r.minY - 626) * f, width: r.width * f, height: r.height * f) }
        // La cruz de 140 en la alta: sus brazos miden 44 desde el iPhone de 375 (con 130 eran 42; barrido del 14 dic 2026).
        let cruz = min(grande, 140), c = min(grande, tres ? 110 : 100)
        return (lugar, palancaIzq, CGRect(x: w - 14 - c, y: pie - c, width: c, height: c), CGRect(x: 14, y: pie - cruz, width: cruz, height: cruz))
    }
    // CX-B (Fer, 15 dic 2026: «Start, Back y Orbital… hasta abajo en modo parado»): dos renglones grandes para los pulgares y,
    // pegado al pie, Back · Orbital · Start. Arriba la cruz (izquierda) y la palanca de la cámara (derecha); abajo, bajo los
    // pulgares, la palanca de moverse y A B X Y. LS y RS: doble toque en su palanca.
    // La alta, con su renglón propio al pie; la media (el SE, el Duo cerrado) no tiene alto para él sin achicar la cruz: ahí
    // Back y Start van al pie en el hueco del centro, entre la palanca y A B X Y, y «Orbital» justo encima.
    let fila: CGFloat = 46, yb = pie - fila
    let grandeB = tres ? (yb - 8 - y0 - 8) / 2 : (pie - y0 - 8) / 2, y1b = y0 + grandeB + 8
    lugar = ["l2": CGRect(x: 4, y: top, width: 68, height: 46), "l1": CGRect(x: 76, y: top, width: 68, height: 46),
             "r1": CGRect(x: w - 144, y: top, width: 68, height: 46), "r2": CGRect(x: w - 72, y: top, width: 68, height: 46),
             "select": CGRect(x: w / 2 - 47 - 8 - 58, y: yb, width: 58, height: fila), "menu": CGRect(x: w / 2 - 47, y: yb + 8, width: 94, height: 30),
             "start": CGRect(x: w / 2 + 47 + 8, y: yb, width: 58, height: fila)]
    // A B X Y en diamante, cada uno de `d`, a la derecha del renglón de abajo.
    let d = min(64, (grandeB - 8) / 3), e = d * 1.05
    let cx = w - 8 - d / 2 - e, cy = y1b + grandeB / 2
    lugar["y"] = CGRect(x: cx - d / 2, y: cy - e - d / 2, width: d, height: d)
    lugar["x"] = CGRect(x: cx - e - d / 2, y: cy - d / 2, width: d, height: d)
    lugar["b"] = CGRect(x: cx + e - d / 2, y: cy - d / 2, width: d, height: d)
    lugar["a"] = CGRect(x: cx - d / 2, y: cy + e - d / 2, width: d, height: d)
    // En la media la palanca de moverse mide 128 para que Back y Start quepan entre ella y A B X Y con su toque de 44.
    let palancaB = min(grandeB, tres ? 150 : 128), camara = min(grandeB, tres ? 150 : 130), cruz = min(grandeB, tres ? 150 : 140)
    let moverse = CGRect(x: 10, y: y1b + (grandeB - palancaB) / 2, width: palancaB, height: palancaB)
    if !tres, let x = lugar["x"] {
        let izq = moverse.maxX + 4, der = x.minX - 4, ancho = (der - izq - 4) / 2
        lugar["select"] = CGRect(x: izq, y: yb, width: ancho, height: fila)
        lugar["start"] = CGRect(x: der - ancho, y: yb, width: ancho, height: fila)
        let m = min(94, der - izq)
        lugar["menu"] = CGRect(x: (izq + der) / 2 - m / 2, y: yb - 8 - 30, width: m, height: 30)
    }
    return (lugar, moverse, CGRect(x: w - 10 - camara, y: y0 + (grandeB - camara) / 2, width: camara, height: camara),
            CGRect(x: 10, y: y0 + (grandeB - cruz) / 2, width: cruz, height: cruz))
}

/// La franja de `parado` (la baja, de 248 o 220) crecida hasta `alto`: el renglón de arriba (gatillos, «Orbital») sube al
/// tope y lo demás se reparte hacia abajo (sus centros, a la misma proporción del pie) y crece por igual lo que quepa sin
/// encimarse ni salirse. Cada botón queda entero y redondo.
func estirar(_ items: [[String: Any]], a alto: CGFloat, tam: CGSize) -> [[String: Any]] {
    let marcos = items.map { rect($0["frame"]) }
    guard let pie = marcos.compactMap({ $0?.maxY }).max(), let tope = marcos.compactMap({ $0?.minY }).min() else { return items }
    let subir = (pie - alto) - tope
    let arriba = Set(marcos.indices.filter { marcos[$0].map { $0.minY < tope + 12 } ?? false })
    let finArriba = arriba.compactMap { marcos[$0]?.maxY }.max() ?? tope
    let desde = finArriba + 4, hasta = finArriba + subir + 4
    let k = (pie - hasta) / max(1, pie - desde)
    let abajo = marcos.indices.filter { marcos[$0] != nil && !arriba.contains($0) }
    // Más baja que la de `parado` (la de GameCube para el Duo abierto con la barra de estado), todo se achica por igual.
    let g0: CGFloat = k < 1 ? k : 1
    /// Los centros de los de abajo se reparten por igual (c → a + b·c) para que el primero toque `hasta` y el último el pie.
    func lugar(_ b: CGFloat) -> (CGFloat, CGFloat) {
        (abajo.map { b * marcos[$0]!.midY - marcos[$0]!.height * g0 / 2 }.min()!, abajo.map { b * marcos[$0]!.midY + marcos[$0]!.height * g0 / 2 }.max()!)
    }
    var lo: CGFloat = 0, hi: CGFloat = 10
    for _ in 0..<60 { let m = (lo + hi) / 2; let (t, f) = lugar(m); if f - t < pie - hasta { lo = m } else { hi = m } }
    let b = lo, a = hasta - lugar(b).0
    var nuevos: [CGRect?] = marcos.indices.map { i -> CGRect? in
        guard let r = marcos[i] else { return nil }
        if arriba.contains(i) { return r.offsetBy(dx: 0, dy: subir) }
        let w = r.width * g0, h = r.height * g0, cy = a + b * r.midY
        return CGRect(x: r.midX - w / 2, y: cy - h / 2, width: w, height: h)
    }
    /// Luego cada grupo crece por igual lo que le quepa (sin salirse de la franja ni encimarse, con 4 de aire): primero la
    /// cruz y las palancas, que son las que más se usan; luego A B X Y, Back y Start, y LS y RS. Los de un grupo, del mismo
    /// tamaño.
    do {
        func grupo(_ i: Int) -> Int {
            if let d = items[i]["inputs"] as? [String: String], d["up"] != nil { return items[i]["thumbstick"] != nil ? 0 : 1 }
            let n = (items[i]["inputs"] as? [String])?.first ?? ""
            return ["a", "b", "x", "y"].contains(n) ? 2 : ["start", "select"].contains(n) ? 3 : 4
        }
        for gr in 0...4 {
            let miembros = abajo.filter { grupo($0) == gr }
            // Achicada (k < 1), cada grupo vuelve a crecer lo que quepa hasta su tamaño, y la cruz un poco más.
            let tope: CGFloat = k > 1 ? (gr <= 1 ? 1.6 : 1.35) : (gr == 1 ? 1.25 : 1) / g0
            var mejor = miembros.map { nuevos[$0]! }
            for g in stride(from: 1.01, through: tope, by: 0.01) {
                let prueba = miembros.map { i -> CGRect in
                    let r = nuevos[i]!, w = r.width * g, h = r.height * g
                    return CGRect(x: min(max(r.midX - w / 2, 4), tam.width - 4 - w), y: min(max(r.midY - h / 2, hasta), pie - h), width: w, height: h)
                }
                let otros = nuevos.indices.filter { !miembros.contains($0) }.compactMap { nuevos[$0] }
                let choca = prueba.enumerated().contains { n, c in
                    otros.contains { $0.insetBy(dx: -4, dy: -4).intersects(c) } ||
                        prueba.enumerated().contains { m, d in m != n && d.insetBy(dx: -4, dy: -4).intersects(c) }
                }
                if choca { break }
                mejor = prueba
            }
            for (n, i) in miembros.enumerated() { nuevos[i] = mejor[n] }
        }
    }
    // Lo de más abajo llega al pie (la franja mide justo `alto`).
    return items.indices.map { i in
        var item = items[i]
        if let r = nuevos[i] { item["frame"] = dict(r) }
        return item
    }
}

/// Regla (Fernando, 4 dic 2026): acostado (y Xbox también parado), ningún botón tapa el juego, se sale de la pantalla ni se encima con otro.
/// Si alguien lo rompe, la piel no se arma.
func revisarAcostado(_ items: [[String: Any]], juego: CGRect, tam: CGSize) {
    let marcos = items.compactMap { i -> (String, CGRect)? in
        guard let r = rect(i["frame"]) else { return nil }
        let nombre = (i["inputs"] as? [String])?.joined() ?? ((i["thumbstick"] != nil ? "palanca" : "cruz") + "@\(Int(r.midX))")
        return (nombre, r)
    }
    var fallas: [String] = []
    for (n, r) in marcos {
        if r.intersects(juego) { fallas.append("\(n) tapa el juego") }
        if !CGRect(origin: .zero, size: tam).contains(r) { fallas.append("\(n) se sale de la pantalla") }
    }
    for (i, a) in marcos.enumerated() { for b in marcos[(i + 1)...] where a.1.intersects(b.1) { fallas.append("\(a.0) se encima con \(b.0)") } }
    if !fallas.isEmpty {
        FileHandle.standardError.write("Piel acostada de \(consola) mal armada: \(fallas.joined(separator: "; "))\n".data(using: .utf8)!)
        exit(1)
    }
}

/// Lo que mide la bolita de la palanca contra su base: dibujada (76 % de su lado) ocupa poco más de la mitad del aro y le
/// queda camino para moverse sin salirse.
let bolitaEnElAro: CGFloat = 0.72

/// Acostado, iCube y DukeX acomodan la piel entre las áreas seguras de los lados (tercera revisión del 14 dic 2026): lo que
/// queda de cada pantalla. El iPhone de 375×812 (44 a cada lado), el Duo cerrado (84 de la barra de sensores), el 17 Pro (62
/// a cada lado), el Duo abierto (84) y el SE (sin nada). Las mismas medidas que `pantallas` en revisar-control.swift.
let acostadoEntreLados: [CGSize] = [CGSize(width: 724, height: 375), CGSize(width: 594, height: 466), CGSize(width: 750, height: 402),
                                    CGSize(width: 867, height: 669), CGSize(width: 667, height: 375)]

/// El toque más chico, en puntos de la piel, para que en cada una de esas pantallas mida 44 (`alto`: en las de la piel alta).
func minimoAcostadoEntreLados(tam: CGSize, alto: Bool = false) -> CGFloat {
    44 / ((alto ? altoEntreLados : acostadoEntreLados).map { min($0.width / tam.width, $0.height / tam.height) }.min() ?? 1)
}

func dibujar(_ rep: [String: Any], en url: URL, apretado urlApretado: URL, acostado: Bool, destino: URL, tipo: String,
             alto: Bool = false, franja: CGFloat = 0) -> ([[String: Any]], [[String: Any]]) {
    let tamD = rep["mappingSize"] as! [String: Double]
    let tam = CGSize(width: tamD["width"]!, height: tamD["height"]!)
    var screens = rep["screens"] as? [[String: Any]] ?? []
    var pantallas = screens.compactMap { rect($0["outputFrame"]) }.map { pantallaGrande($0, tam: tam, acostado: acostado, alto: alto) }
    var items = rep["items"] as? [[String: Any]] ?? []
    if acostado, ["xbox", "gamecube"].contains(consola), let juego = pantallas.first {
        items = acomodarAcostado(items, juego: juego, tam: tam, minimo: minimoAcostadoEntreLados(tam: tam, alto: alto), alto: alto)
        revisarAcostado(items, juego: juego, tam: tam)
    } else if ["xbox", "gamecube"].contains(consola), let juego = pantallas.first {
        // En la piel más corta (la de iPhone con botón, 414×736) la franja alta no cabe con el juego arriba: mide lo que quede.
        let pieDeLaPiel = tam.height - (consola == "gamecube" ? 812 - 796 : 896 - 862)
        items = parado(items, tam: tam, franja: min(franja, pieDeLaPiel - 8 - juego.height))
        // El juego, justo arriba de la franja (8 de aire), a todo lo ancho de la piel.
        let tope = items.compactMap { rect($0["frame"]) }.map(\.minY).min() ?? tam.height
        let lugar = CGRect(x: juego.minX, y: max(0, tope - 8 - juego.height), width: juego.width, height: juego.height)
        pantallas[0] = lugar
        revisarAcostado(items, juego: lugar, tam: tam)
    }
    for i in screens.indices where i < pantallas.count { screens[i]["outputFrame"] = dict(pantallas[i]) }
    // Regla (8 dic 2026, la X de GameCube cortada en la orilla derecha): ningún botón se sale de la pantalla. La piel original
    // trae la X parada medio fuera; se recorta lo que sobra, así se ve y se toca entera sin pisar la A.
    let dentro = CGRect(origin: .zero, size: tam).insetBy(dx: 4, dy: 4)
    for n in items.indices {
        if let r = rect(items[n]["frame"]), !dentro.contains(r) { items[n]["frame"] = dict(r.intersection(dentro)) }
    }
    // Para el menú: sin tocar otro botón. Acostado el juego queda debajo de los botones (es lo que pidió Fer).
    let marcos = items.compactMap { i -> CGRect? in (i["inputs"] as? [String]) == ["menu"] ? nil : rect(i["frame"]) }
    for (n, item) in items.enumerated() where (item["inputs"] as? [String]) == ["menu"] {
        if let r = rect(item["frame"]) { items[n]["frame"] = dict(menuGrande(r, otros: marcos, tam: tam)) }
    }
    let nombresAqui = nombres[consola] ?? [:]
    for (destinoPDF, presionado) in [(url, false), (urlApretado, true)] {
        var caja = CGRect(origin: .zero, size: tam)
        let ctx = CGContext(destinoPDF as CFURL, mediaBox: &caja, nil)!
        ctx.beginPDFPage(nil)
        ctx.translateBy(x: 0, y: tam.height); ctx.scaleBy(x: 1, y: -1)   // como la piel: y hacia abajo
        // Parado: negro solo de la franja de botones para abajo (8 puntos de la piel arriba del primero); arriba, transparente.
        // En una pantalla más ancha que la piel (el Duo) la app usa solo esa franja y la crece hasta el ancho, con el juego
        // arriba (Fer, 8 dic 2026: «no llena la pantalla»); un negro desde el hueco taparía el juego.
        // JC-B (15 dic 2026): esa franja es el cuerpo de la consola, de su color (índigo el GameCube, negro la Xbox).
        var cuerpo: CGRect?
        if !acostado {
            let pie = max(0, (items.compactMap { rect($0["frame"]) }.map(\.minY).min() ?? 0) - 8)
            cuerpo = CGRect(x: 0, y: pie, width: tam.width, height: tam.height - pie)
            if let cuerpo { cuerpoDeConsola(ctx, cuerpo, color: cuerpos[consola] ?? 0x070708, huecos: pantallas) }
        }
        var dibujados: Set<String> = []   // un botón repetido (la piel de Xbox trae RT dos veces) se toca, pero se dibuja una vez
        for item in items {
            guard let r = rect(item["frame"]) else { continue }
            var v = Vidrio(presionado: presionado, sobreJuego: acostado && pantallas.contains { $0.intersects(r) },
                           sobreCuerpo: cuerpo?.intersects(r) == true)
            if let i = item["inputs"] as? [String], i.count == 1 { v.tinte = colores[consola]?[i[0]] }
            if let d = item["inputs"] as? [String: String], d["up"] != nil {
                if item["thumbstick"] != nil { aro(ctx, r, v) } else { cruz(ctx, r, v) }
            } else if let inputs = item["inputs"] as? [String] {
                switch inputs {
                case ["menu"]: botonOrbital(ctx, r, v)
                case ["start"], ["select"]: _ = pildora(ctx, r, nombresAqui[inputs[0]] ?? inputs[0], v)
                case let i where i.count == 1 && nombresAqui[i[0]] != nil && !dibujados.contains(i[0]):
                    dibujados.insert(i[0])
                    let nombre = nombresAqui[i[0]]!
                    if ["l1", "r1", "l2", "r2"].contains(i[0]) && r.width > r.height * 1.4 {      // gatillos y hombros
                        _ = hombro(ctx, r, nombre, izquierda: r.midX < tam.width / 2, v)
                    } else if r.width > r.height * 1.4 {                                         // la Y ancha de GameCube
                        capsulaConLetra(ctx, r, nombre, v)
                    } else {                            // botones: disco
                        disco(ctx, r, nombre, v)
                    }
                default: break   // guardar y cargar rápido y demás atajos: invisibles
                }
            }
        }
        ctx.endPDFPage(); ctx.closePDF()
    }
    // Como en hacer-piel (11 dic 2026): Delta enciende al apretar solo el «frame»; crece hasta abarcar la cápsula de Start
    // y Select (si no, un cuadrito claro en medio) y los bordes se recortan lo mismo, así el toque no cambia.
    for n in items.indices {
        guard let inputs = items[n]["inputs"] as? [String], [["start"], ["select"]].contains(inputs), let r = rect(items[n]["frame"]) else { continue }
        let u = r.union(medidaPildora(r, nombresAqui[inputs[0]] ?? inputs[0])).integral
        guard u != r.integral else { continue }
        var e = items[n]["extendedEdges"] as? [String: Double] ?? [:]
        e["left"] = max(0, (e["left"] ?? 0) - Double(r.minX - u.minX)); e["right"] = max(0, (e["right"] ?? 0) - Double(u.maxX - r.maxX))
        e["top"] = max(0, (e["top"] ?? 0) - Double(r.minY - u.minY)); e["bottom"] = max(0, (e["bottom"] ?? 0) - Double(u.maxY - r.maxY))
        items[n]["frame"] = dict(u); items[n]["extendedEdges"] = e
    }
    for n in items.indices {
        items[n]["asset"] = nil      // todo va en el fondo
        if var palanca = items[n]["thumbstick"] as? [String: Any] {
            // La bolita de la palanca (del tamaño que tenía la de la piel original), siempre encendida: es lo que el dedo mueve.
            // La palanca C de GameCube, amarilla como la de verdad; la izquierda, en vidrio.
            let esC = consola == "gamecube" && ((items[n]["inputs"] as? [String: String])?["up"]?.hasPrefix("right") ?? false)
            let nombre = esC ? "orbital-palanca-c.pdf" : "orbital-palanca.pdf"
            var vb = Vidrio(sobreJuego: acostado); if esC { vb.tinte = colores["gamecube"]?["palancaC"] }
            bolita(en: destino.appendingPathComponent(nombre), lado: 200, vb)
            palanca["name"] = nombre
            // Regla (8 dic 2026, «el stick está mal dibujado»): la bolita cabe en su aro. La de la piel original medía casi el
            // doble de la base y tapaba la L y el juego; así se mueve dentro del aro y nunca se sale de él.
            if let base = rect(items[n]["frame"]) {
                let lado = min(base.width, base.height) * bolitaEnElAro
                palanca["width"] = Double(lado); palanca["height"] = Double(lado)
            }
            items[n]["thumbstick"] = palanca
        }
    }
    bordesDeCasilla(&items)
    // Parado, la piel crece hasta el ancho de la pantalla (el Duo) o se encoge a ella: el iPhone más angosto (375) es donde
    // queda más chica, y ahí cada toque mide 44 puntos.
    let minimo = !["xbox", "gamecube"].contains(consola) ? minimoDeToque(tipo: tipo, tam: tam)
        : acostado ? minimoAcostadoEntreLados(tam: tam, alto: alto) : 44 * tam.width / 375
    agrandarToques(&items, tam: tam, minimo: minimo, base: rep["extendedEdges"] as? [String: Double], evitar: pantallas)
    return (items, screens)
}

let destino = trabajo.appendingPathComponent("salida")
try FileManager.default.createDirectory(at: destino, withIntermediateDirectories: true)
var reps = info["representations"] as! [String: Any]
reps = reps.filter { $0.key == "iphone" }      // Ultra: solo iPhone
var iphone = reps["iphone"] as! [String: Any]
for (pantalla, valor) in iphone {
    var posturas = valor as! [String: Any]
    for (postura, valor) in posturas {
        let acostado = postura == "landscape"
        // Parado, Xbox y GameCube: las tres pieles de `franjasParadas`, cada una entera.
        let variantes = !acostado ? franjasParadas[consola] ?? [(postura, 0)] : [(postura, 0)]
        for (nombre, franja) in variantes {
            var rep = valor as! [String: Any]
            let archivo = "\(pantalla)_\(nombre).pdf"
            let (items, screens) = dibujar(rep, en: destino.appendingPathComponent(archivo),
                                          apretado: destino.appendingPathComponent(archivo.replacingOccurrences(of: ".pdf", with: "_pressed.pdf")),
                                          acostado: acostado, destino: destino, tipo: pantalla, franja: franja)
            rep["items"] = items
            if !screens.isEmpty { rep["screens"] = screens }
            rep["assets"] = ["resizable": archivo]
            rep["translucent"] = acostado      // acostado, encima del juego con la transparencia de Ajustes
            posturas[nombre] = rep
        }
    }
    // La piel alta (opción B, 14 dic 2026): la acostada, rehecha para las pantallas altas del Duo.
    if ["xbox", "gamecube"].contains(consola), var rep = (valor as! [String: Any])["landscape"] as? [String: Any] {
        rep["mappingSize"] = ["width": Double(tamAlto.width), "height": Double(tamAlto.height)]
        let archivo = "\(pantalla)_landscapeAlto.pdf"
        let (items, screens) = dibujar(rep, en: destino.appendingPathComponent(archivo),
                                      apretado: destino.appendingPathComponent(archivo.replacingOccurrences(of: ".pdf", with: "_pressed.pdf")),
                                      acostado: true, destino: destino, tipo: pantalla, alto: true)
        rep["items"] = items
        if !screens.isEmpty { rep["screens"] = screens }
        rep["assets"] = ["resizable": archivo]
        posturas["landscapeAlto"] = rep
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
print("Piel transparente de Orbital: \(salida.lastPathComponent)")
