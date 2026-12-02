import OrbitalCore
import OrbitalPartidas
import SwiftUI
import UserNotifications

/// La ficha de un juego (P4–P9): dónde está, cómo va tu partida, cómo corre y cuánto llevas. «Jugar» si está aquí, «Bajar de
/// la TV» si no; mientras baja, cuánto falta y cancelar. Lo que no corre todavía dice por qué y deja intentarlo.
struct GameDetailView: View {
    let id: String
    @Environment(GamesCatalog.self) private var catalog
    @Environment(AppEnvironment.self) private var env
    @State private var launching = false
    @State private var problem: GameProblem?
    /// Fase 2: los días que le quedan al permiso de Apple de su app de consola (lo deja la app al abrir). Se lee una vez.
    @State private var engineDaysLeft: Int?
    @State private var exitNote: GameExit?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var crashed = Demo.has("-demo-game-crash")
    @AppStorage("games.firstTimeDone") private var firstTimeDone = false
    @State private var firstTime = Demo.has("-demo-game-first")
    @State private var pads = GamePads()
    /// Te fuiste a jugar a la app de la consola a esta hora (UX1-B): al volver, Orbital dice cómo quedó tu avance.
    @State private var playedSince: Date?
    @State private var news: GameSaveNews?
    /// «Ver qué quitar» (no cabe): la lista de lo que tienes en el iPhone, y de regreso a esta ficha.
    @State private var showOnPhone = false
    @State private var confirmUncarry = false
    @State private var confirmRemove = false
    @State private var confirmCancel = false
    /// «Llevar conmigo» no llegó a la TV: se dice con su «Reintentar» (no falla en silencio).
    @State private var carryFailed = false
    /// Si hay permiso de avisos: sin él no se promete «te aviso al terminar».
    @State private var canNotify = false
    /// Fase 6: la foto de dónde te quedaste (la tomó su app al salir), si la hay y lo último fue aquí.
    @State private var savePhoto: URL?
    /// Fase 6: lo que se sabe sin la TV (lo último que dejó la app) dice si hay que elegir.
    @State private var mustChoose = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if let game = catalog.game(id) {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                    hero(game)
                    // Como la ficha de una película (pulido de Juegos, 1 dic 2026): el nombre y su línea de datos, la acción con
                    // lo que le pasa a tu partida, de qué trata y, al final, «Detalles». Entre grupos, el aire de subsección.
                    VStack(alignment: .leading, spacing: DS.Layout.betweenSubsections) {
                        VStack(alignment: .leading, spacing: DS.Space.s2) {
                            if game.art.logo == nil { Text(game.title).recipe(.title) }
                            DataLine(parts: game.dataParts, color: DS.textMuted)
                        }
                        VStack(alignment: .leading, spacing: DS.Space.s4) {
                            actions(game).frame(maxWidth: DS.Fold.splits ? DS.Fold.half : nil, alignment: .leading)   // los botones no cruzan el pliegue
                            cloudProblem(game)
                            if let phone = game.phoneGame, phone.partida != nil, game.place == .phone, game.playable {
                                // Fase 6 (PJ1-A cumplido): la fila abre tus partidas de verdad, con la foto de dónde te quedaste.
                                NavigationLink(value: GameSavesRoute(id: game.id)) {
                                    HStack(spacing: DS.Space.s2) {
                                        if let photo = savePhoto { GameSavePhoto(url: photo, title: game.title).frame(width: DS.Games.savePhotoWidth) }
                                        if game.downloadable || mustChoose { GameSaveLine(save: mustChoose ? .choose : game.save) }
                                        else { GameNewsLine(news: GameSaveNews.from(phone.partida.flatMap { EngineLink.saveStates()[$0] }, since: nil), onArt: false) }
                                        Spacer(minLength: DS.Space.s2)
                                        Image(systemName: "chevron.forward").font(DS.TextRecipe.caption.font).foregroundStyle(DS.textMuted)
                                    }
                                    .frame(minHeight: DS.Size.touchTarget).contentShape(.rect)   // toda la fila se toca (44 pt)
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint(Text("Abre tus partidas"))
                                .accessibilityIdentifier("game-saves-row")
                            } else if let phone = game.phoneGame, !game.downloadable {
                                // Lo que dejó su app de consola (UX1-B), la misma línea del telón.
                                GameNewsLine(news: GameSaveNews.from(phone.partida.flatMap { EngineLink.saveStates()[$0] }, since: nil),
                                             shares: phone.partida != nil, onArt: false)
                            } else if game.place == .phone, game.playable {
                                GameSaveLine(save: game.save)
                            }
                            if !game.playable {
                                GameStatusLine(symbol: "nosign", text: Text("Todavía no corre en el iPhone"))
                                if let note = game.note {
                                    Text("\(Text(note)). Puedes intentarlo igual; tu partida de la TV no se toca.")
                                        .recipe(.body, color: DS.textMuted)
                                }
                            }
                            if let hint = game.versionHint { Text(hint).recipe(.footnote, color: DS.eyebrow) }
                            if game.place == .tv, game.downloadable { Text(Self.downloadNote(cloud: game.cloud?.ready == true, notifies: canNotify)).recipe(.footnote, color: DS.textMuted) }
                        }
                        if let about = game.about {
                            FoldingText(text: about, lines: DS.TitleAction.synopsisLines, identifier: "game-about-more")
                                .frame(maxWidth: DS.Fold.splits ? DS.Fold.half : DS.TitleAction.wideReading, alignment: .leading)
                        }
                        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                            DSSectionHead(title: Text("Detalles"))
                            facts(game)
                        }
                        .frame(maxWidth: DS.Fold.splits ? DS.Fold.half : DS.TitleAction.wideReading, alignment: .leading)
                    }
                    .padding(.horizontal, DS.Space.gutter)
                }
                .padding(.bottom, DS.Layout.screenBottom)
            }
            .ignoresSafeArea(edges: .top)
            .background(Backdrop())
            .navigationBarTitleDisplayMode(.inline)
            .fullScreenCover(isPresented: $launching) {
                GameLaunchView(game: game) { how in
                    launching = false
                    if let how { finished(how) }
                }
                .environment(env).duoBars()
            }
            .appSheet(item: $problem) { found in
                GameProblemPrompt(problem: found, game: game, free: catalog.freeGigabytes, act: { solve(found, game) },
                                  other: found == .cellular ? { problem = nil; catalog.perform(.bajarConDatos, game.id) } : nil) { problem = nil }
            }
            .navigationDestination(isPresented: $showOnPhone) { GamesPhoneView() }
            .appSheet(isPresented: $crashed) { GameCrashPrompt(game: game) { again in crashed = false; if again { launching = true } } }
            .appSheet(isPresented: $firstTime) { GameFirstTimeGuide { firstTime = false; firstTimeDone = true; launching = true } }
            .overlay(alignment: .bottom) {
                if let news {
                    GameNewsLine(news: news, onArt: false).padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s2)
                        .glassEffect(.regular, in: Capsule()).padding(.bottom, DS.Space.s8).transition(.opacity)
                } else if let exitNote {
                    GameExitToast(exit: exitNote).padding(.bottom, DS.Space.s8).transition(.opacity)
                }
            }
            .onChange(of: scenePhase) { _, phase in if phase == .active { welcomeBack(game); readSavePhoto(game) } }
            .task(id: game.phoneGame?.partida) { readSavePhoto(game) }
            .task {
                let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                canNotify = status == .authorized || status == .provisional
            }
            // Cuando el juego ya está en la lista (en la demo llega después de abrir la ficha).
            .task(id: catalog.game(id)?.phoneGame?.engine.id) {
                guard let engine = catalog.game(id)?.phoneGame?.engine else { return }
                engineDaysLeft = Demo.value(after: "-demo-motor-vence").flatMap(Int.init) ?? MotorInfo.leer(motor: engine.id)?.diasQueQuedan()
            }
            .onAppear {
                if let raw = Demo.value(after: "-demo-game-toast") { finished(.saved(GameItem.Save(rawValue: raw) ?? .synced)) }
                if let raw = Demo.value(after: "-demo-game-sheet") { problem = GameProblem(rawValue: raw) }
                if Demo.has("-demo-game-downloading") { catalog.downloadSample(game.id) }
                // Fase 3 en el simulador: `-demo-game-issue «sin red»|cambió|…` (lo que dejaría quien baja) y
                // `-demo-game-tvproblem mac|demasiados|preparar` (lo que diría la TV).
                if let nota = Demo.value(after: "-demo-game-issue") { catalog.demoDownload(game.id, nota: nota) }
                if let why = Demo.value(after: "-demo-game-tvproblem") { catalog.demoTVProblem(game.id, why) }
                if Demo.has("-demo-game-launch") { launching = true }   // con -demo-game-hold o -demo-game-play
                // Fase 8 en el simulador: `-demo-game-cloud listo|subiendo|"en cola"|preparando|problema`.
                if let state = Demo.value(after: "-demo-game-cloud") { catalog.demoCloud(game.id, state) }
            }
        } else {
            DSEmptyState(symbol: "questionmark.square.dashed", title: Text("Ese juego ya no está en la TV")) { EmptyView() }
        }
    }

    private func readSavePhoto(_ game: GameItem) {
        guard let phone = game.phoneGame, let partida = phone.partida else { savePhoto = nil; mustChoose = false; return }
        let saves = GameSaves(partida: partida, motor: phone.engine.id, juego: phone.id)
        savePhoto = saves.photoIsCurrent ? saves.fotoURL : nil
        mustChoose = saves.mustChoose
    }

    /// La primera vez, antes del primer juego, qué pasa con tus partidas y el mando (P10); después, directo.
    private func play() { if firstTimeDone { launching = true } else { firstTime = true } }

    /// Al salir de un juego se regresa a su ficha (S1-A) con cómo quedó tu partida (P23), o la hoja de «se cerró» (P24).
    private func finished(_ how: GameExit) {
        if how == .crashed { crashed = true; return }
        if case .handedOff(let since) = how {
            playedSince = since
            if Demo.has("-demo-engines") { welcomeBack(catalog.game(id)) }   // en el simulador no hay consola: se regresa luego luego
            return
        }
        if case .saved(let save) = how { catalog.setSave(id, save) }
        withAnimation(DS.Motion.base(reduceMotion)) { exitNote = how }
        guard !Demo.has("-demo-game-toast") else { return }   // en la captura se queda
        Task {
            try? await Task.sleep(for: DS.Games.exitNoteFor)
            withAnimation(DS.Motion.base(reduceMotion)) { exitNote = nil }
        }
    }

    /// Al volver de la app de la consola: se apaga «Jugando» y se dice cómo va tu avance, revisando el estado que deja la
    /// consola hasta que llegue a la TV (o se rinda: entonces «va a la TV en cuanto la alcance»). Nunca «ya está» sin prueba.
    private func welcomeBack(_ game: GameItem?) {
        guard let since = playedSince, let game else { return }
        playedSince = nil
        GamePlayingActivity.end()
        guard let partida = game.phoneGame?.partida else { return }
        Task {
            let clock = ContinuousClock(), started = clock.now, deadline = started + DS.Games.returnCheckFor
            var now = GameSaveNews.uploading
            while true {
                // En el simulador no hay consola que escriba: «subiendo» un par de revisiones y luego «ya está».
                now = Demo.has("-demo-engines") ? (clock.now - started > DS.Games.returnCheckEvery ? .reachedTV : .uploading)
                                                 : GameSaveNews.from(EngineLink.saveStates()[partida], since: since)
                withAnimation(DS.Motion.base(reduceMotion)) { news = now }
                if now != .uploading || clock.now > deadline { break }
                try? await Task.sleep(for: DS.Games.returnCheckEvery)
            }
            if now == .uploading { withAnimation(DS.Motion.base(reduceMotion)) { news = .waiting } }
            catalog.setSave(game.id, now == .reachedTV ? .synced : .pending)
            guard !Demo.has("-demo-game-toast") else { return }
            try? await Task.sleep(for: DS.Games.exitNoteFor)
            withAnimation(DS.Motion.base(reduceMotion)) { news = nil }
        }
    }

    /// El fondo ancho de la TV con su logo encima, como la ficha de una película (UX1-B); sin fondo, la portada.
    /// El Duo abierto y de pie (o a medio abrir): la portada llega hasta el pliegue.
    private var duoStand: Bool { WindowMetrics.foldAcross }   // solo a medio abrir: abierto del todo, la pantalla entera

    private func hero(_ game: GameItem) -> some View {
        GameArt(title: game.title, url: game.art.hero ?? game.art.cover, showsTitle: false)
            .frame(height: duoStand ? WindowMetrics.duoFoldTop + WindowMetrics.foldWidth + DS.TitleAction.duoFoldAir - DS.Layout.titleToContent   // de pie: el título empieza después del pliegue, sin medir (al deslizar se quedaba pegado)
                     : HomeBoard.duo ? WindowMetrics.column.width / HomeBoard.duoHeroAspect   // el Duo abierto: la portada baja de Juegos; si no, «Jugar» quedaba bajo la barra
                                     : min(WindowMetrics.column.width * DS.Games.heroShare, DS.Games.heroMax))
            .clipped()
            .overlay { LinearGradient(colors: [.clear, DS.bg], startPoint: .center, endPoint: .bottom) }
            .overlay(alignment: .bottomLeading) {
                if let logo = game.art.logo {
                    RemoteImage(url: logo, maxPoints: DS.Games.logoMaxPoints) { phase in
                        if case .success(let image) = phase { image.resizable().scaledToFit() } else { Text(game.title).recipe(.title) }
                    }
                    .frame(maxWidth: DS.Games.logoMaxPoints, maxHeight: DS.Games.logoHeight, alignment: .bottomLeading)
                    .padding(.horizontal, DS.Space.gutter)
                    .accessibilityElement().accessibilityLabel(Text(game.title)).accessibilityAddTraits(.isHeader)
                }
            }
            .opacity(game.playable ? 1 : DS.Games.unavailable)
    }

    @ViewBuilder private func actions(_ game: GameItem) -> some View {
        HStack(spacing: DS.Space.s2) {
            switch game.place {
            case .phone:
                if catalog.live, let file = GameDownloads.file(of: game), let engine = game.phoneGame?.engine {
                    // IN2-A: con Delta o XeniOS el juego se pasa con «Abrir con…» (un paso más, pero funciona hoy).
                    ShareLink(item: file) { Label("Abrir con \(engine.name)", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }   // no-es-título: el nombre de una app
                        .dsPrimaryButton().dsControlSize(.large)
                } else if game.playable {
                    Button(action: play) { Label("Jugar", systemImage: "play.fill").frame(maxWidth: .infinity) }
                        .dsPrimaryButton().dsControlSize(.large)
                } else {
                    Button(action: play) { Text("Intentar de todos modos").frame(maxWidth: .infinity) }
                        .dsGlassButton().dsControlSize(.large)
                }
            case .tv where !game.downloadable:
                // Sin app de consola en este iPhone o sin archivo que bajar: se juega en la TV (IJ1-A) y se dice por qué.
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    GameStatusLine(symbol: game.whyOnTV.symbol, text: game.whyOnTV.title)
                    if let detail = game.whyOnTV.detail { detail.recipe(.footnote, color: DS.textMuted) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .tv:
                if let issue = game.downloadIssue {
                    // Fase 3: la bajada se detuvo por algo con nombre; el botón la retoma donde iba.
                    VStack(alignment: .leading, spacing: DS.Space.s2) {
                        GameIssueNote(issue: issue)
                        Button { retry(issue, game) } label: { Label(issue.action, systemImage: issue == .noSpace ? "trash" : "arrow.clockwise").frame(maxWidth: .infinity) }
                            .dsPrimaryButton().dsControlSize(.large)
                    }
                } else if game.playable {
                    Button { download(game) } label: { Label("Bajar de la TV", systemImage: "arrow.down").frame(maxWidth: .infinity) }
                        .dsPrimaryButton().dsControlSize(.large)
                } else {
                    // E6-A: lo que no corre se puede intentar, pero no se ofrece como la acción principal.
                    Button { download(game) } label: { Label("Bajar para intentarlo", systemImage: "arrow.down").frame(maxWidth: .infinity) }
                        .dsGlassButton().dsControlSize(.large)
                }
            case .downloading(let done):
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    ProgressView(value: done).tint(game.downloadStopped ? DS.textMuted : DS.text)
                    if game.downloadNote == "preparando" {
                        Text("La TV está preparando el juego; empieza solo en un momento").recipe(.data, color: DS.textMuted)
                    } else if game.downloadNote == "espera wifi" {
                        Text("\(GameItem.sizeText(game.gigabytes * done)) de \(game.sizeText) · sigue al tener wifi").recipe(.data, color: DS.textMuted)
                    } else if game.downloadNote == "sin red" {
                        Text("\(GameItem.sizeText(game.gigabytes * done)) de \(game.sizeText) · sin red, sigue al volver").recipe(.data, color: DS.textMuted)
                    } else if game.downloadStopped {
                        Text("\(GameItem.sizeText(game.gigabytes * done)) de \(game.sizeText) · en pausa").recipe(.data, color: DS.textMuted)
                    } else if catalog.live {
                        Text("\(GameItem.sizeText(game.gigabytes * done)) de \(game.sizeText)").recipe(.data, color: DS.textMuted)
                    } else {
                        Text("\(GameItem.sizeText(game.gigabytes * done)) de \(game.sizeText) · faltan \(max(1, Int((1 - done) * 8))) min")
                            .recipe(.data, color: DS.textMuted)
                    }
                    HStack(spacing: DS.Space.s2) {
                        if game.downloadNote == "espera wifi" {   // fase 4: también en la muestra
                            Button("Bajar con datos", systemImage: "antenna.radiowaves.left.and.right") { catalog.perform(.conDatos, game.id) }
                                .dsSecondaryButton().dsControlSize(.regular)
                        } else if catalog.live {
                            if game.downloadStopped {
                                Button("Reanudar", systemImage: "arrow.down") { catalog.perform(.seguir, game.id) }.dsSecondaryButton().dsControlSize(.regular)
                            } else {
                                Button("Pausar", systemImage: "pause.fill") { catalog.perform(.pausa, game.id) }.dsSecondaryButton().dsControlSize(.regular)
                            }
                        }
                        Button("Cancelar la bajada") { confirmCancel = true }.dsSecondaryButton().dsControlSize(.regular)
                            .confirmationDialog("¿Cancelar la bajada?", isPresented: $confirmCancel, titleVisibility: .visible) {   // ds-exception: confirmación de quitar (sí o no) · en su botón: la burbuja apunta a él
                                Button("Cancelar la bajada", role: .destructive) { catalog.perform(.quitar, game.id) }
                                Button("Seguir bajando", role: .cancel) {}
                            } message: {
                                Text("Se borra lo que ya bajó.")
                            }
                    }
                }
                .task(id: game.downloadStopped) {   // cómo va lo lee del llavero que escribe quien baja
                    while !Task.isCancelled, catalog.live {
                        catalog.applyDownloads()
                        try? await Task.sleep(for: DS.Games.downloadPoll)
                    }
                }
            }
            if case .downloading = game.place {} else {
                DSIconButton(symbol: game.favorite ? "heart.fill" : "heart", label: game.favorite ? "Quitar de Favoritos" : "Agregar a Favoritos", steady: true) {
                    catalog.toggleFavorite(game.id)
                }
                DSMoreMenu {
                    if game.place == .phone, GameDownloads.file(of: game) != nil, game.playable {
                        Button("Jugar", systemImage: "play.fill", action: play)   // ya lo pasaste a su app: ábrelo directo
                    }
                    if catalog.removable(game) {
                        Button("Quitar del iPhone", systemImage: "trash", role: .destructive) { confirmRemove = true }
                    }
                    if game.playable, GameSavesView.ready, game.phoneGame?.partida != nil { NavigationLink(value: GameSavesRoute(id: game.id)) { Label("Partidas", systemImage: "clock.arrow.circlepath") } }
                    // Fase 8: la TV lo sube a tu OneDrive y lo bajas fuera de casa, con la TV apagada.
                    if catalog.reachable, game.cloud != nil {
                        Button("Quitar de tu OneDrive", systemImage: "icloud.slash") { confirmUncarry = true }   // PJ3-B: igual que la TV
                    } else if catalog.reachable, game.cloudOk, game.tvFile || game.downloadable {
                        Button { carry(game) } label: {
                            Label { Text("Guardar copia en tu OneDrive"); Text("La TV lo sube para que lo bajes fuera de casa") } icon: { Image(systemName: "icloud.and.arrow.up") }
                        }
                    }
                    if GamesSettingsView.showsUnfinished {
                        NavigationLink(value: GamesSettingsRoute.buttons) { Label("Botones en pantalla", systemImage: "circle.grid.cross") }
                    }
                }
                .confirmationDialog("¿Quitar \(game.title) del iPhone?", isPresented: $confirmRemove, titleVisibility: .visible) {   // ds-exception: confirmación de quitar (sí o no) · en el menú que la abrió
                    Button("Quitar del iPhone", role: .destructive) { catalog.perform(.quitar, game.id) }
                    Button("Dejarlo", role: .cancel) {}
                } message: {
                    Text("Liberas \(game.sizeText). Tu partida se queda en la TV; para volver a jugar aquí hay que bajarlo otra vez.")
                }
                .confirmationDialog("¿Quitar \(game.title) de tu OneDrive?", isPresented: $confirmUncarry, titleVisibility: .visible) {   // ds-exception: confirmación de quitar (sí o no)
                    Button("Dejarla", role: .cancel) {}
                    Button("Quitar de tu OneDrive", role: .destructive) { Task { await catalog.carry(game.id, false, orbital: env.services.orbital) } }
                } message: {
                    Text("Se borra la copia de tu OneDrive. El juego se queda en la TV y en tu iPhone, y ya no se sube solo.")
                }
            }
        }
    }

    /// Lo que conviene saber antes de jugar, en renglones.
    private func facts(_ game: GameItem) -> some View {
        VStack(spacing: 0) {
            GameFact(label: "Dónde", value: game.place == .phone ? Text("En tu iPhone") : Text("En la TV"))
            if game.place == .tv, game.downloadable {
                GameFact(label: "Necesita", value: Text("\(Int(game.neededGigabytes.rounded(.up))) GB · tienes \(Int(catalog.freeGigabytes)) libres"))
            }
            if game.minutesPlayed > 0 {
                GameFact(label: "Jugado", value: game.place == .phone ? game.playedText : Text("\(game.playedText) en la TV"))
            }
            if game.playable {
                GameFact(label: "Cómo corre", value: game.runsText)
                if let note = game.note { GameFact(label: "Qué se sabe", value: Text(note)) }
            }
            if game.needsFastMode { GameFact(label: "Al abrir", value: Text("Pide el modo rápido")) }
            if let extras = Self.extrasText(game) { GameFact(label: "Incluye", value: extras) }
            if let daysCount = engineDaysLeft, daysCount <= GameItem.engineWarningDays, let engine = game.phoneGame?.engine {
                GameFact(label: "Su app", value: daysCount == 0 ? Text("\(Text(verbatim: engine.name)) ya no abre: se reinstala desde la Mac")   // no-es-título: el nombre de la app de consola
                                                               : Text("\(Text(verbatim: engine.name)) deja de abrir en \(daysCount) días: se reinstala desde la Mac"))   // no-es-título: la app de consola
            }
            if let cloud = game.cloud { GameFact(label: "Fuera de casa", value: Self.cloudText(cloud)) }
            if !game.genres.isEmpty { GameFact(label: "Género", value: Text(verbatim: game.genres.joined(separator: ", "))) }
            if let developer = game.developer { GameFact(label: "Estudio", value: Text(verbatim: developer)) }
            if let players = game.players { GameFact(label: "Jugadores", value: Text(verbatim: players)) }
            if game.place == .phone {
                GameFact(label: "Mando", value: pads.connected ? Text("\(Text(verbatim: pads.name ?? "")) · conectado") : Text("Botones en pantalla"))
            }
        }
    }

    /// Fase 7: lo que viaja con un juego de Switch, con las palabras de la TV (`extras` en menus-settings.js).
    static func extrasText(_ game: GameItem) -> Text? {
        switch (game.withUpdate, game.extras) {
        case (false, 0): nil
        case (true, 0): Text("Con su actualización")
        case (true, 1): Text("Con su actualización · 1 extra")
        case (true, let n): Text("Con su actualización · \(n) extras")
        case (false, 1): Text("1 extra")
        case (false, let n): Text("\(n) extras")
        }
    }

    /// Cómo va la copia en tu OneDrive (fase 8), con las mismas palabras que la TV (`cloudValue` en menus-settings.js;
    /// design/vocabulario.json lo cuida). El porcentaje se trunca en los dos: nunca «100 %» antes de terminar.
    static func cloudText(_ cloud: OrbitalRemote.Cloud) -> Text {
        switch cloud.state {
        case "listo": Text("En tu OneDrive")
        case "subiendo": Text("Subiendo \(Int(cloud.fraction * 100))\u{00A0}%")
        case "preparando": Text("Preparando")
        case "problema": Text("No se pudo subir")
        default: Text("En fila para subir")
        }
    }

    /// Qué pasa al bajar: de dónde viene y si te avisa (solo con permiso de avisos).
    static func downloadNote(cloud: Bool, notifies: Bool) -> LocalizedStringKey {
        switch (cloud, notifies) {
        case (true, true): "Se baja aunque cierres Orbital: en casa, de la TV; fuera, de tu OneDrive. Te aviso al terminar."
        case (true, false): "Se baja aunque cierres Orbital: en casa, de la TV; fuera, de tu OneDrive."
        case (false, true): "Se baja en casa, por wifi, aunque cierres Orbital. Te aviso al terminar."
        case (false, false): "Se baja en casa, por wifi, aunque cierres Orbital."
        }
    }

    /// Un problema con tu OneDrive trae su arreglo (fase 8): el de la TV al subir, o que «Llevar conmigo» no llegó.
    @ViewBuilder private func cloudProblem(_ game: GameItem) -> some View {
        if game.cloud?.state == "problema" || carryFailed {
            DSProblem(title: carryFailed ? Text("La TV no pudo empezar a subirlo") : Text("No se pudo subir a tu OneDrive"),
                      detail: carryFailed ? Text("Revisa que la TV esté prendida.") : game.cloud.flatMap { $0.how.isEmpty ? nil : Text(verbatim: $0.how) },
                      symbol: "icloud.slash") {
                Button("Reintentar", systemImage: "arrow.clockwise") { carry(game) }.dsProblemFix(primary: true)
            }
            .transition(.opacity)
        }
    }

    /// «Llevar conmigo» y «Reintentar»: la TV empieza a subirlo; si no contesta, se dice.
    private func carry(_ game: GameItem) {
        Task {
            let ok = await catalog.carry(game.id, true, orbital: env.services.orbital)
            withAnimation(DS.Motion.base(reduceMotion)) { carryFailed = !ok }
        }
    }

    private func download(_ game: GameItem) {
        if game.neededGigabytes > Double(catalog.freeGigabytes) { problem = .noSpace; return }
        if GameDownloads.onCellular { problem = .cellular; return }   // fase 4: con datos se pregunta antes
        catalog.perform(.bajar, game.id)
    }

    /// El botón de cada problema hace lo que dice (fase 3) y te deja en esta ficha.
    private func solve(_ found: GameProblem, _ game: GameItem) {
        problem = nil
        switch found {
        case .tvDown: Task { if catalog.live { await catalog.load(from: env.services.orbital) }; download(game) }
        case .noSpace: showOnPhone = true
        case .offline, .tvPlaying: play()
        case .cellular: catalog.perform(.bajarConWifi, game.id)
        }
    }

    private func retry(_ issue: EngineLink.DownloadState.Issue, _ game: GameItem) {
        switch issue {
        case .noSpace: if game.neededGigabytes > Double(catalog.freeGigabytes) { problem = .noSpace } else { catalog.perform(.bajar, game.id) }
        case .tvDown, .noCloud: Task { if catalog.live { await catalog.load(from: env.services.orbital) }; catalog.perform(.bajar, game.id) }
        case .noNetwork, .changed, .incomplete, .failed: catalog.perform(.bajar, game.id)
        }
    }
}

extension GameItem {
    /// Por qué se juega en la TV (fase 3): sin app para su consola, va dentro de su app y se instala desde la Mac, tiene
    /// demasiados archivos o falta prepararlo en la TV.
    var whyOnTV: (symbol: String, title: Text, detail: Text?) {
        if phoneGame?.engine.fromMac == true || tvProblem == "mac" {
            return ("laptopcomputer", Text("Se instala desde la Mac"), Text("Va dentro de su propia app; no se baja de la TV."))
        }
        switch tvProblem {
        case "demasiados": return ("exclamationmark.triangle", Text("Tiene demasiados archivos para bajarlo"),
                                   Text("En la TV, «Juegos en tu iPhone» dice cómo juntarlos."))
        case "preparar": return ("wrench.and.screwdriver", Text("Falta prepararlo en la TV"),
                                 Text("En la TV, «Juegos en tu iPhone» dice cómo."))
        default: return ("tv", Text("Por ahora se juega en la TV"), nil)
        }
    }

    /// «Switch · 2019 · Aventura · 7.1 GB · con MeloNX»: lo que se sabe, en la línea de datos de siempre (`DataLine`, como
    /// la ficha de una película); si no cabe, se van primero las partes del final.
    var dataParts: [String] {
        var parts = [String(localized: console.name)]
        if year > 0 { parts.append(String(year)) }
        if let genre = genres.first { parts.append(genre) }
        if gigabytes > 0 { parts.append(sizeText) }
        if let engine = phoneGame?.engine, !downloadable { parts.append(String(localized: "con \(engine.name)")) }   // no-es-título: el nombre de una app del iPhone
        return parts
    }

    /// «Va bien», «Con MeloNX · Con fallas», con de dónde sale si es un dato real.
    var runsText: Text {
        let base: Text = switch runs { case .good: Text("Va bien"); case .issues: Text("Con fallas"); case .notYet: Text("No corre todavía") }
        if let runsSource { return Text("\(base) (\(Text(runsSource)))") }
        return base
    }
}

/// Un renglón de datos: el nombre a la izquierda y el valor a la derecha.
private struct GameFact: View {
    let label: LocalizedStringKey
    let value: Text

    var body: some View {
        LabeledContent {
            value.recipe(.labelLarge, color: DS.text).multilineTextAlignment(.trailing)
        } label: {
            Text(label).recipe(.secondary, color: DS.textMuted)
        }
        .padding(.vertical, DS.Space.s2)
        .overlay(alignment: .bottom) { Rectangle().fill(DS.hairline).frame(height: DS.Stroke.hairline) }
    }
}

/// Una línea de estado con su ícono (P4).
struct GameStatusLine: View {
    let symbol: String
    let text: Text

    var body: some View {
        Label { text.recipe(.label, color: DS.textMuted) } icon: { Image(systemName: symbol).font(DS.TextRecipe.label.font).foregroundStyle(DS.textMuted) }
    }
}

/// Cómo va tu partida con la TV (P25): un punto y una frase.
struct GameSaveLine: View {
    let save: GameItem.Save

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            Circle().fill(dot).frame(width: DS.Games.statusDot, height: DS.Games.statusDot)
                .overlay { if save == .notShared || save == .notYet || save == .failed { Circle().strokeBorder(ring, lineWidth: DS.Stroke.regular) } }
            text.recipe(.label, color: DS.textMuted)
        }
        .accessibilityElement(children: .combine)
    }

    private var text: Text {
        switch save {
        case .synced: Text("Partida al día con la TV")
        case .pending: Text("Va a la TV cuando vuelvas a casa")
        case .failed: Text("No se pudo mandar · se reintenta solo")
        case .notShared: Text("Esta consola todavía no comparte partidas")
        case .choose: Text("Jugaste aquí y en la TV · elige con cuál sigues")
        case .fromTV: Text("Al abrir el juego llega la de la TV")
        case .notYet: Text("Todavía no se junta con la TV")
        }
    }
    private var dot: Color { switch save { case .synced, .fromTV: DS.text; case .pending, .choose: DS.warning; case .failed, .notShared, .notYet: .clear } }
    private var ring: Color { save == .failed ? DS.warning : DS.textMuted }
}


/// Qué detuvo la bajada (fase 3), en dos líneas: qué pasó y qué hace el botón.
private struct GameIssueNote: View {
    let issue: EngineLink.DownloadState.Issue

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Label { title.recipe(.labelLarge) } icon: { Image(systemName: "exclamationmark.circle").foregroundStyle(DS.warning) }
            detail.recipe(.secondary, color: DS.textMuted)
        }
    }

    private var title: Text {
        switch issue {
        case .noNetwork: Text("Se cortó la red")
        case .tvDown: Text("La TV no responde")
        case .changed: Text("El juego cambió en la TV")
        case .incomplete: Text("Un archivo llegó incompleto")
        case .noSpace: Text("Se llenó el iPhone")
        case .failed: Text("No se pudo bajar")
        case .noCloud: Text("No llego a tu OneDrive")
        }
    }
    private var detail: Text {
        switch issue {
        case .noNetwork: Text("Lo que ya bajó se queda. Sigue donde iba.")
        case .tvDown: Text("Prende Orbital en la TV. Lo que ya bajó se queda.")
        case .changed: Text("Se baja de nuevo solo lo que cambió.")
        case .incomplete: Text("Se vuelve a bajar ese archivo; lo demás se queda.")
        case .noSpace: Text("Quita juegos que ya no juegas y sigue donde iba. Tus partidas se quedan en la TV.")
        case .failed: Text("Lo que ya bajó se queda. Vuelve a intentarlo.")
        case .noCloud: Text("Prende Orbital en la TV o conecta OneDrive en Ajustes. Lo que ya bajó se queda.")
        }
    }
}

extension EngineLink.DownloadState.Issue {
    var action: LocalizedStringKey {
        switch self {
        case .noNetwork, .tvDown, .incomplete, .failed, .noCloud: "Reintentar"
        case .changed: "Bajar la versión nueva"
        case .noSpace: "Ver qué quitar"
        }
    }
}
