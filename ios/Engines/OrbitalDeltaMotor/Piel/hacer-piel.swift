// La piel de Orbital para los juegos que se juegan dentro (pedido de Fer, 2 dic 2026: «que diga Orbital en vez de Delta»).
// Toma la piel estándar de un núcleo de Delta (su info.json: dónde está cada botón y cada pantalla, en todas las posturas,
// el Duo incluido) y dibuja encima arte propio: los botones de vidrio de CT-A (como las apps de consola) y, en lugar del puntito de menú de
// Delta, la marca «◉ Orbital» bien visible, que abre la pausa de Orbital. Las medidas del tacto no cambian, salvo el botón
// de menú, que crece hasta abarcar la marca.
//
// Uso (lo corre ios/scripts/motor-delta.sh; corre en la Mac):
//   cat vidrio.swift piel-dibujo.swift hacer-piel.swift | xcrun swift - <Standard.deltaskin> <salida.deltaskin> <consola gba|gbc|nds>
// (vidrio.swift y piel-dibujo.swift traen el dibujo, el mismo de las apps de consola).

let args = CommandLine.arguments
guard args.count == 4 else { FileHandle.standardError.write("Uso: hacer-piel <Standard.deltaskin> <salida.deltaskin> <consola>\n".data(using: .utf8)!); exit(1) }
let origen = URL(fileURLWithPath: args[1]), salida = URL(fileURLWithPath: args[2])
consola = args[3]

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
        var rep = sinIsla(valor as! [String: Any], tipo: pantalla, acostado: postura == "landscape")
        let archivo = "\(pantalla)_\(postura).pdf"
        guard let items = dibujar(rep, en: destino.appendingPathComponent(archivo),
                                  apretado: destino.appendingPathComponent(archivo.replacingOccurrences(of: ".pdf", with: "_pressed.pdf")),
                                  acostado: postura == "landscape", tipo: pantalla) else {
            FileHandle.standardError.write("\(falloDePiel ?? "La piel no se armó")\n".data(using: .utf8)!)
            exit(1)
        }
        rep["items"] = items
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
