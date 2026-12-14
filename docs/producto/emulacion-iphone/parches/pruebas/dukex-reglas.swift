// Pruebas de `App/OrbitalReglas.swift` de DukeX (tercera revisión del 14 dic 2026). DukeX no tiene objetivo de pruebas:
// esto se compila junto con ese archivo y se corre (`tests/test_parches_consolas.py`):
//   xcrun swiftc -parse-as-library <dukex>/ios/DukeX/DukeX/App/OrbitalReglas.swift dukex-reglas.swift -o /tmp/x && /tmp/x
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
        // 1. JIT: CS_DEBUGGED marcado sin depurador pegado no es JIT con el universal (así tronaba «lanzar»).
        espera(!OrbitalReglas.hayJIT(necesitaDepurador: true, pegado: false, csDebugged: true),
               "con el JIT universal, CS_DEBUGGED sin depurador pegado no cuenta")
        espera(OrbitalReglas.hayJIT(necesitaDepurador: true, pegado: true, csDebugged: true), "pegado sí cuenta")
        espera(OrbitalReglas.hayJIT(necesitaDepurador: false, pegado: false, csDebugged: true), "W^X: basta CS_DEBUGGED")
        espera(!OrbitalReglas.hayJIT(necesitaDepurador: false, pegado: false, csDebugged: false), "W^X sin nada: no")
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

        // 2, 3 y 9. El disco: sucio mientras corre, también tras un cierre de iOS; solo un final con estado 0 lo manda.
        let defaults = UserDefaults(suiteName: "pruebas-dukex-\(UUID().uuidString)")!
        let falsas = PartidasFalsas()
        let disco = DiscoDeXbox(defaults: defaults, partidas: falsas)
        disco.alAbrirLaApp()
        espera(falsas.inicios.last! == (true, true), "limpio: al abrir trae y escucha la salida")
        disco.arranco()
        espera(disco.sucio, "al arrancar queda sucio")
        espera(falsas.inicios.last! == (false, false), "corriendo: ni trae ni manda al ir a segundo plano")
        // iOS cerró la app con la Xbox corriendo (jetsam): al volver a abrirla, la marca sigue y no se manda nada.
        let otraVez = DiscoDeXbox(defaults: defaults, partidas: falsas)
        otraVez.alAbrirLaApp()
        espera(otraVez.sucio && falsas.inicios.last! == (false, false), "tras un cierre de iOS, sucio no se manda")
        disco.termino(bien: false, vuelveAOrbital: false)
        espera(disco.sucio && falsas.mandados == 0, "terminó mal: sigue sucio y no se manda")
        espera(falsas.inicios.last! == (false, false), "terminó mal: tampoco al ir a segundo plano")
        disco.arranco()
        disco.termino(bien: true, vuelveAOrbital: false)
        espera(!disco.sucio && falsas.mandados == 1, "terminó bien: limpio y se manda una vez")
        espera(falsas.inicios.last! == (false, true), "terminó bien: otra vez se manda al ir a segundo plano")
        disco.arranco()
        disco.termino(bien: true, vuelveAOrbital: true)
        espera(!disco.sucio && falsas.mandados == 1, "si vuelve a Orbital, se manda al irse, no dos veces")
        defaults.removePersistentDomain(forName: defaults.dictionaryRepresentation().keys.first ?? "")

        print(fallas == 0 ? "dukex-reglas: todo bien" : "dukex-reglas: \(fallas) fallas")
        exit(fallas == 0 ? 0 : 1)
    }
}
