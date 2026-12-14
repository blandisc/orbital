// Pruebas de `App/OrbitalReglas.swift` de DukeX (revisiones del 14 dic 2026). DukeX no tiene objetivo de pruebas: esto se
// compila junto con ese archivo TAL COMO SALE DEL PARCHE (`dukex.patch`; lo saca `tests/test_parches_consolas.py`) y se corre:
//   xcrun swiftc -parse-as-library OrbitalReglas.swift dukex-reglas.swift -o /tmp/x && /tmp/x
// Sale con 1 si algo falla.
import Darwin
import Foundation

@MainActor
final class PartidasFalsas: PartidasDelDisco {
    var inicios: [(juntar: Bool, escuchar: Bool)] = []
    var mandados = 0
    func iniciar(juntarAlAbrir: Bool, escucharSalida: Bool) { inicios.append((juntarAlAbrir, escucharSalida)) }
    func mandarYa() { mandados += 1 }
}

var fallas = 0
func espera(_ ok: Bool, _ que: String, linea: Int = #line) {
    if !ok { fallas += 1; print("FALLA (línea \(linea)): \(que)") }
}

@main
struct Pruebas {
    @MainActor
    static func main() {
        // 1. JIT universal: sin zona, CS_DEBUGGED marcado sin depurador pegado no es JIT (así tronaba «lanzar»); con la zona
        // armada sí, aunque el depurador ya se haya soltado (el núcleo lo suelta a propósito al armarla: cuarta revisión,
        // la Xbox no abría nunca).
        espera(!OrbitalReglas.hayJIT(necesitaDepurador: true, zonaLista: false, pegado: false, csDebugged: true),
               "sin zona, CS_DEBUGGED sin depurador pegado no cuenta")
        espera(OrbitalReglas.hayJIT(necesitaDepurador: true, zonaLista: false, pegado: true, csDebugged: true),
               "sin zona y pegado: se puede armar")
        espera(OrbitalReglas.hayJIT(necesitaDepurador: true, zonaLista: true, pegado: false, csDebugged: false),
               "zona lista y depurador suelto: sí hay JIT")
        espera(OrbitalReglas.hayJIT(necesitaDepurador: false, zonaLista: false, pegado: false, csDebugged: true),
               "W^X: basta CS_DEBUGGED")
        espera(!OrbitalReglas.hayJIT(necesitaDepurador: false, zonaLista: false, pegado: false, csDebugged: false),
               "W^X sin nada: no")
        // El segundo juego del mismo proceso: la zona ya está y el depurador suelto; no hay otro viaje a StikDebug.
        espera(!OrbitalReglas.vaAStikDebug(necesitaViaje: true, universal: true, zonaLista: true, modoRapidoLlego: false,
                                           pegado: false, csDebugged: true), "segundo juego, zona lista: sin viaje")
        espera(!OrbitalReglas.vaAStikDebug(necesitaViaje: true, universal: true, zonaLista: true, modoRapidoLlego: true,
                                           pegado: false, csDebugged: true), "modo rápido, segundo juego: sin viaje")
        espera(OrbitalReglas.vaAStikDebug(necesitaViaje: true, universal: true, zonaLista: false, modoRapidoLlego: false,
                                          pegado: false, csDebugged: false), "primer juego sin JIT: a StikDebug")
        espera(!OrbitalReglas.vaAStikDebug(necesitaViaje: true, universal: true, zonaLista: false, modoRapidoLlego: true,
                                           pegado: true, csDebugged: true), "modo rápido con depurador: sin viaje")
        espera(OrbitalReglas.vaAStikDebug(necesitaViaje: true, universal: true, zonaLista: false, modoRapidoLlego: true,
                                          pegado: false, csDebugged: true), "modo rápido ya suelto y sin zona: a StikDebug")
        espera(!OrbitalReglas.vaAStikDebug(necesitaViaje: false, universal: true, zonaLista: false, modoRapidoLlego: false,
                                           pegado: false, csDebugged: false), "sin viaje pedido, no")
        // Este proceso corre sin depurador: P_TRACED tiene que salir en falso (y un pid que no existe, también).
        espera(!OrbitalReglas.depuradorPegado(), "este proceso no tiene depurador pegado")
        espera(!OrbitalReglas.depuradorPegado(pid: 999_999), "un pid que no existe no tiene depurador")

        // 4. Lanzar: el candado de 30 s ya no vale si ese arranque terminó o falló.
        espera(!OrbitalReglas.bloqueaLanzar(corriendo: false, terminado: true, segundosDesdeArranque: 3),
               "un arranque que ya terminó no bloquea")
        espera(OrbitalReglas.bloqueaLanzar(corriendo: false, terminado: false, segundosDesdeArranque: 3),
               "un arranque en camino sí bloquea")
        espera(OrbitalReglas.bloqueaLanzar(corriendo: true, terminado: false, segundosDesdeArranque: 300), "corriendo bloquea")
        espera(!OrbitalReglas.bloqueaLanzar(corriendo: false, terminado: false, segundosDesdeArranque: 31), "después de 30 s no")

        // 6. Qué está abierto.
        func que(_ at: String?, _ pt: String?, _ orb: String?, _ carpeta: String?, _ pide: String, esJuego: Bool = true)
            -> OrbitalReglas.Abierto {
            OrbitalReglas.queHay(esJuego: esJuego, abiertoTitulo: at, pideTitulo: pt, abiertoDeOrbital: orb,
                                 abiertoEnCarpeta: carpeta, pideJuego: pide)
        }
        espera(que("4C410015", "0x4c410015", nil, nil, "halo") == .mismo, "mismo Title ID, escrito distinto")
        espera(que("4C410015", "4D530004", "halo", nil, "halo") == .otro, "Title ID distinto manda aunque el id coincida")
        espera(que(nil, nil, "halo", nil, "halo") == .mismo, "sin Title ID, el que pidió Orbital")
        espera(que(nil, nil, "halo", nil, "fable") == .otro, "sin Title ID y otro juego: antes le cambiaba el nombre")
        espera(que(nil, "4C410015", nil, "fable", "halo") == .otro, "sin Title ID del abierto, por su carpeta")
        espera(que(nil, nil, nil, "halo", "halo") == .mismo, "por carpeta, el mismo")
        espera(que(nil, nil, nil, nil, "halo") == .noSeSabe, "sin nada con qué comparar: no se sabe")
        espera(que(nil, "4C410015", nil, nil, "halo", esJuego: false) == .tablero, "el tablero de la Xbox abierto")
        espera(OrbitalReglas.aviso(.mismo, nombreAbierto: "A", pide: "B") == nil, "el mismo juego no avisa")
        espera(OrbitalReglas.aviso(.otro, nombreAbierto: "Halo", pide: "Fable") == "Cierra «Halo» para abrir «Fable».", "aviso")
        espera(OrbitalReglas.aviso(.tablero, nombreAbierto: "x", pide: "Fable")?.contains("tablero") == true, "aviso del tablero")
        espera(OrbitalReglas.aviso(.noSeSabe, nombreAbierto: "x", pide: "Fable") != nil, "no se sabe también avisa")

        // 2, 3 y 9. El disco: sucio desde que se enciende la Xbox, también tras un cierre de iOS; solo un final con estado 0
        // lo manda; si nunca se encendió, nada cambia.
        let suite = "pruebas-dukex-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let falsas = PartidasFalsas()
        let disco = DiscoDeXbox(defaults: defaults, partidas: falsas)
        espera(!disco.alAbrirLaApp(), "limpio: no pregunta")
        espera(falsas.inicios.last! == (true, true), "limpio: al abrir trae y escucha la salida")
        // Un .failed antes de invoke (sin JIT, sin juego): ni ensucia ni apaga la sincronización.
        disco.termino(bien: false, vuelveAOrbital: false)
        espera(!disco.sucio && falsas.inicios.count == 1 && falsas.mandados == 0, "falló antes de encender: nada cambia")
        espera(falsas.inicios.last! == (true, true), "disco limpio: sigue sincronizando")
        disco.seEnciende()
        espera(disco.sucio, "al encender queda sucio")
        espera(falsas.inicios.last! == (false, false), "corriendo: ni trae ni manda al ir a segundo plano")
        // iOS cerró la app con la Xbox corriendo (jetsam): al volver a abrirla, la marca sigue, no se manda y pregunta.
        let otraVez = DiscoDeXbox(defaults: defaults, partidas: falsas)
        espera(otraVez.alAbrirLaApp(), "tras un cierre de iOS, pregunta")
        espera(otraVez.sucio && falsas.inicios.last! == (false, false), "tras un cierre de iOS, sucio no se manda")
        otraVez.termino(bien: true, vuelveAOrbital: false)
        espera(otraVez.sucio && falsas.mandados == 0, "un final de otro proceso no limpia lo que no encendió")
        disco.termino(bien: false, vuelveAOrbital: false)
        espera(disco.sucio && falsas.mandados == 0, "terminó mal: sigue sucio y no se manda")
        espera(falsas.inicios.last! == (false, false), "terminó mal: tampoco al ir a segundo plano")
        disco.seEnciende()
        disco.termino(bien: true, vuelveAOrbital: false)
        espera(!disco.sucio && falsas.mandados == 1, "terminó bien: limpio y se manda una vez")
        espera(falsas.inicios.last! == (false, true), "terminó bien: otra vez se manda al ir a segundo plano")
        disco.seEnciende()
        disco.termino(bien: true, vuelveAOrbital: true)
        espera(!disco.sucio && falsas.mandados == 1, "si vuelve a Orbital, se manda al irse, no dos veces")
        // Las dos respuestas a «La Xbox se cerró de golpe».
        disco.seEnciende()
        let alVolver = DiscoDeXbox(defaults: defaults, partidas: falsas)
        alVolver.usarElDeLaTV()
        espera(!alVolver.sucio && falsas.inicios.last! == (true, true) && falsas.mandados == 1, "«Usar el de la TV» lo trae")
        disco.seEnciende()
        alVolver.mandarEste()
        espera(!alVolver.sucio && falsas.inicios.last! == (false, true) && falsas.mandados == 2, "«Mandar este» lo manda")

        // Sin dejar nada: la suite y su archivo (removePersistentDomain deja el .plist vacío).
        defaults.removePersistentDomain(forName: suite)
        CFPreferencesAppSynchronize(suite as CFString)
        let archivo = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/\(suite).plist")
        try? FileManager.default.removeItem(at: archivo)
        espera(!FileManager.default.fileExists(atPath: archivo.path), "la suite de prueba se borra")
        print(fallas == 0 ? "dukex-reglas: todo bien" : "dukex-reglas: \(fallas) fallas")
        exit(fallas == 0 ? 0 : 1)
    }
}
