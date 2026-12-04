import Security
import SwiftUI

/// GC-B, la prueba chica (4 dic 2026): ¿puede una app de Orbital darse el modo rápido a sí misma? Con «Probar modo rápido»:
/// arranca la extensión auxiliar, espera a quedar depurada, pide una región, escribe una función que devuelve 42, la corre,
/// se suelta y la vuelve a correr. Deja el resultado en pantalla y en Documents/prueba-jit.txt (para leerlo desde la Mac).
@main struct PruebaJITApp: App {
    var body: some Scene { WindowGroup { Vista() } }
}

struct Vista: View {
    @State private var lineas: [String] = []
    @State private var termino = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Prueba del modo rápido").font(.title.bold())
                HStack {
                    Button("Emparejar con PIN") { correr(Emparejar.correr) }
                    Button("Probar modo rápido") { correr(Prueba.correr) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!termino)
                ForEach(Array(lineas.enumerated()), id: \.offset) { Text($0.element).font(.body.monospaced()) }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func correr(_ paso: @escaping (@escaping (String) -> Void) -> Void) {
        lineas = []; termino = false
        Thread.detachNewThread {
            paso { linea in DispatchQueue.main.async { lineas.append(linea); Prueba.guardar(lineas) } }
            DispatchQueue.main.async { termino = true; Prueba.guardar(lineas) }
        }
    }
}

enum Prueba {
    static func correr(_ anotar: @escaping (String) -> Void) {
        var bitacora: [String] = []
        let inicio = Date()
        func nota(_ s: String) {
            let l = String(format: "%5.1f s  ", Date().timeIntervalSince(inicio)) + s
            bitacora.append(l); anotar(l); NSLog("PruebaJIT: %@", l)
        }
        defer { guardar(bitacora) }

        orbital_jit_guarda()
        nota("depurada al empezar: \(orbital_jit_depurada() != 0)")
        let porPIN = leerEmparejamiento(Emparejar.cuenta)
        guard let emparejamiento = porPIN ?? leerEmparejamiento("modo-rapido.emparejamiento") else {
            nota("FALLA: no hay emparejamiento en el llavero compartido"); return
        }
        nota("emparejamiento \(porPIN != nil ? "por PIN (sin StikDebug)" : "de StikDebug"): \(emparejamiento.count) bytes")

        let ayudante = (Bundle.main.bundleIdentifier ?? "") + ".JITHelper"
        let respuesta = DispatchSemaphore(value: 0)
        var resultado = "sin respuesta"
        OrbitalLanzador.pedirConIdentificador(ayudante,
                              info: ["pid": NSNumber(value: getpid()), "emparejamiento": emparejamiento]) { r, e in
            resultado = e ?? "\(r?["resultado"] ?? "?") · pausas \(r?["pausas"] ?? "?")"
            respuesta.signal()
        }
        nota("ayudante pedido: \(ayudante)")

        var esperado = 0.0
        while orbital_jit_depurada() == 0 && esperado < 30 {
            if respuesta.wait(timeout: .now() + 0.25) == .success { nota("el ayudante terminó antes: \(resultado)"); return }
            esperado += 0.25
        }
        guard orbital_jit_depurada() != 0 else { nota("FALLA: 30 s sin depurador"); return }
        nota("depurada: sí")

        let largo = 16_384
        let rx = orbital_jit_reservar(largo)
        nota("región reservada: \(rx.map { String(describing: $0) } ?? "no")")
        let preparada = orbital_jit_preparar(rx, largo)
        nota("región preparada: \(preparada.map { String(describing: $0) } ?? "no (0)")")
        let antes = orbital_jit_prueba(preparada)
        nota("función con depurador: \(antes) \(antes == 42 ? "✓" : "✗")")
        orbital_jit_soltar()
        nota("soltar pedido")
        if respuesta.wait(timeout: .now() + 15) == .timedOut { nota("el ayudante no contestó en 15 s") }
        nota("ayudante: \(resultado)")
        nota("rastreada tras soltar: \(orbital_jit_rastreada())")
        let despues = orbital_jit_prueba(preparada)
        nota("función tras soltar: \(despues) \(despues == 42 ? "✓" : "✗")")
        nota(antes == 42 && despues == 42 ? "SALIÓ BIEN: Orbital puede darse el modo rápido" : "NO SALIÓ")
    }

    static func leerEmparejamiento(_ cuenta: String) -> Data? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "mx.iracheta.orbital.partidas",
                                kSecAttrAccount as String: cuenta,
                                kSecAttrAccessGroup as String: "B7KRCF776Z.mx.iracheta.orbital.partidas",
                                kSecReturnData as String: true]
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    static func guardar(_ lineas: [String]) {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? lineas.joined(separator: "\n").write(to: docs.appendingPathComponent("prueba-jit.txt"), atomically: true, encoding: .utf8)
    }
}
