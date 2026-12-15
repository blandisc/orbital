import Foundation

/// Juntar una partida con la TV: lo que pasa al abrir y al salir (`juntar`), lo que se elige a la fuerza (`forzar`), traer
/// la de la TV y lo que se le dice a Orbital (`informar`). Aparte de `OrbitalPartidas.swift` para que ninguno pase de 600
/// renglones (ronda 7 de la revisión, 14 dic 2026).
extension OrbitalPartidas {
    /// Cumple una elección a la fuerza, sin pasar por `PartidaPaso` (DukeX, sexta revisión de consolas del 14 dic 2026: con
    /// el disco de la Xbox a medio escribir, «Usar el de la TV» o «Mandar este»). `.tv`: trae la de la TV como `juntar`
    /// (respaldo, escribir, fechar y acordar); `.aqui`: la manda con `force` y acuerda la nueva. Así lo que se juegue después
    /// se manda solo (antes, sin acordar, al salir se preguntaba otra vez y elegir la TV perdía lo jugado). false si no se
    /// pudo (sin TV, detenida o la TV sin esa partida): no cambia nada.
    public func forzar(_ partida: Partida, _ cual: Eleccion.Cual,
                       tv: PartidasTV? = TVLink.load().map { PartidasTV(link: $0) }) async -> Bool {
        guard let tv, !detenida else { return false }
        let hasta = ContinuousClock.now + .seconds(8)
        while trabajando, !Task.isCancelled, ContinuousClock.now < hasta { try? await Task.sleep(for: Self.sondeo) }
        guard !trabajando, !detenida, !Task.isCancelled else { return false }
        trabajando = true
        defer { trabajando = false }
        do {
            let aqui = try partida.read()
            let tvAhora: TVPartida
            /// Lo que queda aquí: lo que llegó o lo que se mandó (`informar` no vuelve a leer el disco, con el juego ya corriendo).
            var queda = aqui
            switch cual {
            case .tv:
                let remota = try await tv.info(partida.id)
                let files = try await tv.bajar(partida.id)
                guard !files.isEmpty, !detenida, !Task.isCancelled else { return false }
                try traer(partida, files, respaldo: aqui, fecha: remota.updated, remota: remota)
                queda = files
                tvAhora = remota
                ultimo[partida.id] = "elegiste la de la TV"
            case .aqui:
                // Novena revisión: la subida no hereda la cancelación de quien llama. En DukeX, `seEnciende` cancela la
                // pregunta (y con ella este `forzar`): la cancelación llegaba a la subida, que lanzaba `URLError.cancelled`
                // con la TV ya guardada, y sin acordar salía otra pregunta falsa. La subida acuerda en cuanto la TV la
                // guardó (octava revisión: aunque la hayan detenido o cancelado) y, mientras va, `forzando` hace esperar a
                // `juntar` (décima revisión).
                let id = partida.id
                let jugada = Self.fecha(partida)
                // Undécima revisión: el tope va dentro de la subida (se corta sola también cuando quien la pidió ya se
                // fue) y crece con el disco; su hora queda en `forzando` para que `juntar` espere hasta ella.
                let hastaSubida = ContinuousClock.now + Self.topeDeSubida(bytes: aqui.values.reduce(0) { $0 + $1.count })
                let antes = Self.forzando[id]
                let olvidosAntes = Self.olvidos[id]   // si se olvida mientras va (aquí quedó una en blanco), no se acuerda
                Self.forzando[id] = (max(antes?.hasta ?? hastaSubida, hastaSubida), (antes?.van ?? 0) + 1)
                let lista = Bandera()
                let subida = Task { @MainActor () -> (hash: String, acordada: Bool)? in
                    defer {
                        if let f = Self.forzando[id] { Self.forzando[id] = f.van > 1 ? (f.hasta, f.van - 1) : nil }
                        lista.poner()
                    }
                    let carga = Task { @MainActor in try await tv.subir(id, aqui, base: nil, force: true, jugada: jugada) }
                    let vigia = Task { @MainActor in
                        try? await Task.sleep(until: hastaSubida, clock: .continuous)
                        if !Task.isCancelled { carga.cancel() }
                    }
                    defer { vigia.cancel() }
                    guard let nueva = try? await carga.value else { return nil }   // pasó el tope: nada se acuerda
                    return (nueva, self.acordarSiNoSeOlvido(id, nueva, olvidosAntes: olvidosAntes))
                }
                while !lista.puesta, !Task.isCancelled { try? await Task.sleep(for: Self.sondeo) }
                // Detenida o cancelada (la Xbox se encendió): false, sin leer el disco otra vez (`informar` lo lee entero y
                // el juego ya corre; décima revisión). La subida sigue, con su tope, y acuerda sola si llega.
                guard !detenida, !Task.isCancelled else { return false }
                guard let subio = await subida.value else { return false }
                tvAhora = TVPartida(hash: subio.hash, updated: Date().timeIntervalSince1970)
                ultimo[partida.id] = "elegiste la de aquí"
                // Ronda 8: mientras subía, otra sesión abrió con una en blanco aquí y olvidó. Llegó a la TV, pero aquí ya no
                // está lo que se subió: ni se cumple la elección ni se informa (decía «al día» encima del «pendiente» de la otra).
                guard subio.acordada else { return true }
            }
            Eleccion.cumplida(partida: partida.id, raiz: raizCompartida)
            informar(partida, tvAhora, aqui: queda)
            return true
        } catch {
            return false
        }
    }

    /// `leida`: la partida de aquí, si ya se leyó en esta misma vuelta (`fijarElecciones`); si no, se lee aquí, una vez.
    func juntar(_ partida: Partida, _ tv: PartidasTV, alAbrir: Bool, hasta: ContinuousClock.Instant? = nil,
                vencido: @escaping () -> Bool = { false }, leida: Lectura? = nil) async {
        // Una detenida (la reemplazó otro `start`) nunca escribe la partida de aquí: la nueva junta, y con el juego corriendo
        // la vieja ponía los `.gci` de la TV encima (Pikmin abierto directo en iCube y luego desde Orbital).
        let aTiempo = { [hasta, self.plazo].compactMap { $0 }.min().map { ContinuousClock.now < $0 } ?? true }
        let puedeEscribir = { !self.detenida && !vencido() && aTiempo() }
        // Décima revisión: una subida forzada en camino aterriza primero (si no, la vieja pisaba lo que se manda ahora).
        // Undécima revisión: hasta la hora límite que dejó la subida (un poco más, para que su corte se asiente).
        while let f = Self.forzando[partida.id], !vencido(), ContinuousClock.now < f.hasta + .seconds(2),
              hasta.map({ ContinuousClock.now < $0 }) ?? true {
            try? await Task.sleep(for: Self.sondeo)
        }
        guard Self.forzando[partida.id] == nil else {
            // Ronda 6: esta salida temprana también olvida lo acordado si aquí está en blanco (como abrir sin TV); si no, lo
            // que juegues sobre la en blanco subía callado encima de la de la TV.
            if alAbrir { await olvidarLasEnBlanco([partida], leidas: leida.map { [partida.id: $0] } ?? [:]) }
            ultimo[partida.id] = "pendiente para la próxima vez que abras"
            return
        }
        /// Los acuerdos al empezar: si otra sesión acuerda mientras esta espera, esta no avisa que «llegó tarde» (ya llegó).
        let acuerdosAntes = Self.acuerdos[partida.id]
        var remota: TVPartida?
        /// Lo que tiene la TV al terminar: tras mandar, la de aquí (no la de antes, que haría creer que hay que elegir).
        var tvAhora: TVPartida?
        /// Una sesión vieja que llega tarde cuando otra ya acordó: no toca nada (ni la nota ni el estado de la nueva; ronda 4).
        var callar = false
        /// Lo que hay aquí, leído una sola vez (y lo que llegó, si se trajo). nil: no se pudo leer (ronda 6).
        var contenido: [String: Data]?
        /// La huella de `contenido` si ya se sacó (no se vuelve a sacar al informar; nil si cambió).
        var huellaContenido: String?
        defer { if !callar { informar(partida, tvAhora ?? remota, aqui: contenido, huella: huellaContenido) } }
        do {
            let aqui: [String: Data], hashAqui: String
            // Lo leído al fijar las elecciones, si el disco sigue igual (ronda 8: si `juntar` de otra vuelta trajo la de la
            // TV, o el juego guardó, se mandaba lo viejo); si no, se lee aquí, una vez.
            if let leida, leida.vigente(partida) { aqui = leida.datos; hashAqui = leida.huella } else {
                do { aqui = try partida.read() } catch {
                    // Protegida o a medio escribir: no es «sin TV» ni cuenta como vacía; lo acordado y lo informado se quedan.
                    ultimo[partida.id] = Self.sinLeerNota
                    return
                }
                hashAqui = PartidaHash.of(aqui)
            }
            contenido = aqui
            huellaContenido = hashAqui
            // Al abrir sin partida aquí (o en blanco) se olvida lo acordado antes de todo: si la de la TV no llega (tarde, con
            // error, sin TV, la sesión detenida…), lo que juegues y lo de la TV quedan distintos de lo acordado y se pregunta
            // en vez de mandar callado encima de la buena (Kirby, y rondas 2 y 3 de la revisión del 14 dic 2026: olvidarlo
            // solo cuando no llegaba dejaba fuera la sesión detenida, `info` sin TV y `traer` con error). Si llega, se acuerda.
            let enBlancoAqui = aqui.isEmpty || PartidaHash.enBlanco(aqui)
            if alAbrir, enBlancoAqui { olvidar(partida.id) }
            /// Si otra sesión olvida mientras se sube, lo subido no se acuerda (`acordarSiNoSeOlvido`).
            let olvidosAntes = Self.olvidos[partida.id]
            remota = try await tv.info(partida.id)
            guard let remota else { return }
            var paso = PartidaPaso.decidir(aqui: hashAqui, tv: remota.hash, acordada: acordada(partida.id))
            // La de la TV en blanco y la de aquí con avance: no hay nada que cuidar allá, se manda, sin preguntar ni traer la
            // en blanco (que además nunca cae encima de una con datos). Pasa con un juego nuevo abierto sin TV: lo acordado,
            // la en blanco, se olvidó al abrir (ronda 5); y cuando la TV volvió a una en blanco con la de aquí sin cambios
            // (`.traer`; ronda 6, decisión: se manda). Antes de ver una elección: con la TV en blanco no hay qué elegir.
            if remota.blank == true, !enBlancoAqui, paso == .preguntar || paso == .traer {
                acordar(partida.id, remota.hash); paso = .mandar
            }
            // La de aquí en blanco (el núcleo la creó al abrir sin partida, o la de la TV no llegó a tiempo) nunca sube encima
            // de la de la TV: al abrir se trae la de la TV; al salir no se manda nada. Así pasó con Kirby: abrir no esperó,
            // el juego creó una en blanco y al salir `.mandar` la subió (2–12 dic 2026).
            // Las dos en blanco: no hay nada que cuidar; lo que juegues se manda (como si la TV no tuviera).
            if enBlancoAqui, remota.blank == true {
                acordar(partida.id, remota.hash); ultimo[partida.id] = "las dos en blanco"; return
            }
            if paso != .nada, enBlancoAqui, !remota.hash.isEmpty {
                guard alAbrir else { ultimo[partida.id] = Self.enBlancoNota; return }
                paso = .traer
            }
            // Fase 6: ya elegiste en Orbital (con las dos fotos) para estas dos versiones: se hace sin volver a preguntar.
            // Traer la de la TV solo al abrir (al salir el juego podría seguir abierto y pisarla).
            if paso == .preguntar, let eleccion = Eleccion.para(partida: partida.id, aqui: hashAqui, tv: remota.hash, alAbrir: alAbrir,
                                                                raiz: raizCompartida) {
                switch eleccion.cual {
                case .aqui:
                    let nueva = try await tv.subir(partida.id, aqui, base: nil, force: true, jugada: Self.fecha(partida))
                    acordarSiNoSeOlvido(partida.id, nueva, olvidosAntes: olvidosAntes); tvAhora = remota.subida(nueva)
                    Eleccion.cumplida(partida: partida.id, raiz: raizCompartida)
                    ultimo[partida.id] = "elegiste la de aquí"
                    return
                case .tv where alAbrir:
                    alargarPlazo()
                    let files: [String: Data]
                    do { files = try await tv.bajar(partida.id) } catch {
                        Eleccion.soloExacta(eleccion, aqui: hashAqui, partida: partida.id, raiz: raizCompartida)
                        throw error
                    }
                    guard puedeEscribir() else {
                        Eleccion.soloExacta(eleccion, aqui: hashAqui, partida: partida.id, raiz: raizCompartida)
                        ultimo[partida.id] = "pendiente para la próxima vez que abras"; return
                    }
                    try traer(partida, files, respaldo: aqui, fecha: remota.updated, remota: remota)
                    contenido = files; huellaContenido = nil
                    Eleccion.cumplida(partida: partida.id, raiz: raizCompartida)
                    ultimo[partida.id] = "elegiste la de la TV"
                    return
                case .tv:
                    paso = .traer   // queda pendiente para cuando abras
                }
            }
            switch paso {
            case .nada:
                acordar(partida.id, hashAqui); ultimo[partida.id] = "al día"
                Eleccion.cumplida(partida: partida.id, raiz: raizCompartida)   // ya son la misma: no hay nada que elegir
            case .mandar:
                let nueva = try await tv.subir(partida.id, aqui, base: acordada(partida.id), jugada: Self.fecha(partida))
                acordarSiNoSeOlvido(partida.id, nueva, olvidosAntes: olvidosAntes); tvAhora = remota.subida(nueva)
                ultimo[partida.id] = "mandada a la TV"; quienMando[partida.id] = alAbrir
            case .traer where alAbrir:
                alargarPlazo()
                // No llegó (tarde o con error): se dice (antes, nada; Kirby, 14 dic 2026). No si cerraste el telón (detenida),
                // si iOS quitó el tiempo ni si otra sesión ya la trajo mientras (entonces «juegas la del iPhone» sería falso).
                let noLlego = { [self] (titulo: String) in
                    guard Self.acuerdos[partida.id] == acuerdosAntes else { callar = true; return }
                    ultimo[partida.id] = Self.tvTardeNota
                    if !detenida, !vencido() { avisar(titulo, Textos.tvTardeDetalle) }
                }
                let files: [String: Data]
                do { files = try await tv.bajar(partida.id) } catch {
                    noLlego(Textos.tvNoLlego)
                    break
                }
                guard puedeEscribir() else {
                    noLlego(Textos.tvTarde)
                    break
                }
                try traer(partida, files, respaldo: aqui, fecha: remota.updated, remota: remota)
                contenido = files; huellaContenido = nil
                Eleccion.cumplida(partida: partida.id, raiz: raizCompartida)
                ultimo[partida.id] = "traída de la TV"
            case .preguntar where alAbrir:
                // La reemplazó otro `start` mientras hablaba con la TV: la nueva pregunta (nunca dos preguntas). Lo que sí
                // sigue es mandar: una sesión reemplazada igual sube lo que jugaste (la nueva espera a que termine), y
                // escribir aquí ya lo cuida `puedeEscribir`.
                guard !detenida else { return }
                let fechaTV = remota.updated.map { Date(timeIntervalSince1970: $0) }, fechaAqui = Self.fecha(partida)
                let pregunta = Task { @MainActor in await self.preguntar(partida, fechaTV, fechaAqui) }
                preguntaEnCurso = pregunta
                let respuesta = await pregunta.value
                preguntaEnCurso = nil
                switch respuesta {
                case true?:
                    // Elegiste la de la TV cuando el juego ya pudo arrancar con la de aquí (o la TV dejó de contestar): queda
                    // como elección exacta con la de aquí de ahora. Si cierras sin jugar, llega al abrir; si juegas, lo jugado
                    // no se pisa y se vuelve a preguntar (y así se dice: tercera revisión del 14 dic 2026).
                    let elegida = Eleccion(cual: .tv, aqui: hashAqui, tv: remota.hash, fecha: .distantPast)
                    guard puedeEscribir(), let files = try? await tv.bajar(partida.id), puedeEscribir() else {
                        tvLaProxima(elegida, partida); break
                    }
                    try traer(partida, files, respaldo: aqui, fecha: remota.updated, remota: remota)
                    contenido = files; huellaContenido = nil
                    ultimo[partida.id] = "elegiste la de la TV"
                case nil:
                    ultimo[partida.id] = "pendiente: se pregunta la próxima vez"
                case false?:
                    let nueva = try await tv.subir(partida.id, aqui, base: nil, force: true, jugada: Self.fecha(partida))
                    acordarSiNoSeOlvido(partida.id, nueva, olvidosAntes: olvidosAntes); tvAhora = remota.subida(nueva)
                    ultimo[partida.id] = "elegiste la de aquí"
                }
            case .traer, .preguntar:
                ultimo[partida.id] = "pendiente para la próxima vez que abras"
            }
        } catch TVFalla.enBlanco {
            ultimo[partida.id] = Self.enBlancoNota
        } catch TVFalla.conflicto {
            ultimo[partida.id] = "cambió en la TV mientras jugabas: se pregunta al abrir"
        } catch TVFalla.jugandoEnTV {
            ultimo[partida.id] = "se está jugando en la TV: se manda después"
        } catch TVFalla.red(404) {
            // La TV contesta pero no tiene este lugar en `config.yaml › saves`: no es «sin TV», y se dice.
            ultimo[partida.id] = "la TV todavía no guarda esta partida"
        } catch {
            ultimo[partida.id] = "sin TV: se intenta la próxima vez"
        }
    }

    /// `contenido`: lo que hay aquí, ya leído (ronda 6: se leía otra vez entera). nil si no se pudo leer: se queda la huella
    /// que se informó antes (decir «sin partida» haría creer a Orbital que no hay nada que cuidar).
    func informar(_ partida: Partida, _ remota: TVPartida?, aqui contenido: [String: Data]?, huella: String? = nil) {
        let antes = informa ? PartidaEstado.leer(partida.id) : informado[partida.id]
        // En blanco cuenta como sin partida: así Orbital dice «por traer» y no pregunta cuál seguir (ronda 4: preguntaba, y
        // elegir «la del iPhone» no se cumplía porque la en blanco nunca sube).
        // Las dos en blanco sí están juntas (ronda 5: decía «por traer»).
        let aqui = contenido.map { aqui -> String in
            let hash = huella ?? PartidaHash.of(aqui)
            guard aqui.isEmpty || PartidaHash.enBlanco(aqui) else { return hash }
            if remota?.blank == true, let tv = remota?.hash { return tv }
            return hash == remota?.hash ? hash : ""
        } ?? antes?.aqui ?? ""
        let estado = PartidaEstado(aqui: aqui, acordada: acordada(partida.id) ?? "", nota: ultimo[partida.id] ?? "",
                                   fecha: Date().timeIntervalSince1970, tv: remota?.hash ?? antes?.tv,
                                   tvFecha: remota.map { $0.updated } ?? antes?.tvFecha,
                                   jugada: Self.fecha(partida)?.timeIntervalSince1970)
        informado[partida.id] = estado
        if informa { estado.save(partida.id) }
    }

    /// `fecha`: cuándo se guardó en la TV (segundos). Los archivos quedan con esa fecha: traer la de la TV no es «jugaste
    /// ahora» (antes «Seguir jugando» y la pregunta decían la hora en que llegó; revisión del 14 dic 2026).
    func traer(_ partida: Partida, _ files: [String: Data], respaldo aqui: [String: Data], fecha: Double?,
                       remota: TVPartida? = nil) throws {
        // Una en blanco de la TV tampoco cae encima de una con datos de aquí (la TV pudo recibirla de una app de antes).
        if PartidaHash.enBlanco(files) || remota?.blank == true, !aqui.isEmpty, !PartidaHash.enBlanco(aqui) {
            throw TVFalla.enBlanco
        }
        Self.respaldar(partida, aqui)
        try partida.write(files)
        if let fecha { partida.fechar(Date(timeIntervalSince1970: fecha)) }
        acordar(partida.id, PartidaHash.of(files))
    }

    /// Elegiste la de la TV pero ya no se podía poner aquí: se guarda tu elección y se dice en pantalla.
    func tvLaProxima(_ elegida: Eleccion, _ partida: Partida) {
        try? Eleccion.dejar(elegida, partida: partida.id, raiz: raizCompartida)
        ultimo[partida.id] = Self.tvLaProximaNota
        avisar(Textos.tvLaProxima, Textos.tvLaProximaDetalle)
    }
    static let enBlancoNota = "en blanco: no se junta encima de una con datos"
    static let sinLeerNota = "no se pudo leer la partida de aquí: se intenta la próxima vez"
    static let tvTardeNota = "pendiente para la próxima vez que abras"
    static let tvLaProximaNota = "elegiste la de la TV: llega al abrir si no juegas; si juegas, se pregunta otra vez"

}
