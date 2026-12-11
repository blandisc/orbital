import SwiftUI
import OrbitalCore
import OrbitalModels
import OrbitalAddons

/// Lo que hace la ficha al tocar: ver, guardar, descargar, en la TV y los avisos que dejan.
extension TitleView {
    /// Lo de «Ver» (la versión, si hay, la nube): al abrir y otra vez al cambiar el episodio que sigue (terminaste uno); antes
    /// se quedaba lo del episodio anterior (revisión del 27 nov 2026). Las fuentes tardan: no detienen el color del fondo.
    func loadVersions(_ model: TitleModel) async {
        guard model.continueVideoID != nil else { return }
        await model.loadBestSource(onCellular: env.connectivity.isCellular)
        if model.bestSource != nil { Perf.mark("title.sources") }
    }

    // MARK: acciones
    /// «Ver»: si ya se sabe que no hay fuentes (o no hay red), lo dice aquí en vez de abrir un reproductor que va a fallar.
    func play(_ model: TitleModel) {
        switch model.sourceCheck {
        case .none, .offline:
            // Qué decir lo decide el modelo (`playFallback`), con la tabla común con la TV y lo que trae esta versión (D1-B).
            switch model.playFallback(online: env.isOnline) {
            case .cause(let cause): tell(cause, model)
            case .story(let id): env.ui.openLesson(forStory: id)
            case .noInternet:
                env.notify("Sin internet", detail: "No pude buscar dónde verlo", tone: .warn, actionTitle: "Reintentar") { start(model, videoID: nil) }
            }
        default: start(model, videoID: nil)
        }
    }

    /// Una causa en un aviso: su título, su renglón y su única salida.
    func tell(_ cause: UnavailableCause, _ model: TitleModel) {
        let ui = env.services.appSettings.uiLanguage, tr = { (key: String) in Strings.tr(key, language: ui) }
        let detail = cause.detail(tr, languageName: { Streams.versionLanguageName($0, in: ui).lowercased() })
        let title = cause.title(tr, service: env.services.debrid.service)
        guard let action = cause.action else { return env.notify(title, detail: detail, tone: .warn) }
        let label = UnavailableCause.label(action, tr)
        switch action {
        case .renew:
            let renew = env.services.debrid.provider.renewURL
            env.notify(title, detail: detail, tone: .warn, actionTitle: label) { UIApplication.shared.open(renew) }   // en el navegador
        case .settings: env.notify(title, detail: detail, tone: .warn, actionTitle: label) { env.ui.openSettings = true }
        case .retry: env.notify(title, detail: detail, tone: .warn, actionTitle: label) { start(model, videoID: nil) }   // el reproductor vuelve a preguntar
        case .otherVersion: env.notify(title, detail: detail, tone: .warn)
        // «Pedirlo y avisarme» (R2-A): solo si hay qué pedir; si no, la causa sola.
        case .request:
            if env.services.debridRequests.canRequest { env.notify(title, detail: detail, tone: .warn, actionTitle: label) { requestFromDebrid(model) } }
            else { env.notify(title, detail: detail, tone: .warn) }
        }
    }

    func start(_ model: TitleModel, videoID: String?, source: Source? = nil, fromStart: Bool = false) {
        guard var request = model.playRequest(videoID: videoID) else { return }
        let picked = source ?? model.chosenSource(for: videoID)
        request.sourceIndex = picked?.index   // la que elegiste en «Elegir versión»
        request.audioLanguage = picked?.pickedLanguage   // y en qué idioma: el de su renglón
        request.fromStart = fromStart
        launch(request, source: source)
    }

    /// Tocar un episodio de la lista: igual visto que sin ver, reproduce (uno visto, desde el inicio); la versión va en «⋯».
    func startEpisode(_ model: TitleModel, videoID: String) {
        guard let request = model.episodeRequest(videoID) else { return }
        launch(request, source: nil)
    }

    /// EV1 (Fernando, 9 nov): uno sin ver empieza; uno visto abre la tarjeta «Ya lo viste» (13 nov: ver otra vez, otra versión, no visto).
    func tapEpisode(_ model: TitleModel, _ row: EpisodeRow) {
        if row.watched { rewatch = row } else { startEpisode(model, videoID: row.id) }
    }

    /// La versión de la serie para «Ver otra vez» (la bandera y el idioma; «Español» si no dice cuál).
    func rewatchVersion(_ model: TitleModel) -> String {
        let wanted = env.services.titlePrefs.languages(for: model.metaID, settings: env.services.appSettings).prefs.wanted
        let ui = env.services.appSettings.uiLanguage
        return "\(LanguageFlags.flag(wanted) ?? "") \(wanted == "es" ? Strings.tr("Español", language: ui) : Streams.versionLanguageName(wanted, in: ui))"
    }

    private func launch(_ request: PlayRequest, source: Source?) {
        if env.services.appSettings.preferInfuse { Task { await env.playExternal(request, source: source) } }
        else { env.ui.playerSource = PlayerZoomID(metaID: request.metaID, slot: "title"); env.play(request) }
    }

    func handle(source: Source, videoID: String, purpose: Purpose, model: TitleModel) {
        switch purpose {
        // La del botón «Ver» no reproduce al elegirla (Fernando, 26 nov): queda elegida y «Ver» o «En la TV» la usan. La del
        // «⋯» de otro episodio sí arranca: es «ver este así». `testChoosingAVersionDoesNotPlay`.
        case .watch where videoID == model.continueVideoID: model.select(source, videoID: videoID)
        case .watch: start(model, videoID: videoID, source: source)
        case .download:
            // Ya hay una copia (o se está bajando): una sola por película o episodio, así que se pregunta si cambiarla.
            Task {
                if let existing = await model.existingDownload(videoID) { replacing = Replacement(source: source, videoID: videoID, existing: existing); return }
                await report(model.download([videoID], source: source), model, videoID: videoID)   // la fuente que elegiste
            }
        }
    }

    /// «4K · Dolby Vision» y «12,3 GB · Torrentio» (o «Bajando 40 % · Torrentio») para la hoja «Ya la tienes».
    func describe(_ item: DownloadItem) -> (label: String, detail: Text) {
        let size = item.expectedBytes.map { ByteSize.text($0, locale: env.uiLocale) } ?? ""
        let tail = item.addon.isEmpty ? "" : " · \(item.addon)"
        if item.state != .done, let expected = item.expectedBytes, expected > 0 {
            let percent = "\(Int(Double(item.writtenBytes) / Double(expected) * 100))\u{00A0}%"
            return (item.quality ?? item.addon, Text("\(Text("Bajando \(percent)"))\(Text(verbatim: tail))"))
        }
        return (item.quality ?? item.addon, Text(verbatim: size + tail))
    }

    func describe(_ source: Source) -> (label: String, detail: Text) {
        let label = ([source.resolution] + source.hdr).filter { !$0.isEmpty }.joined(separator: " · ")
        let size = source.size > 0 ? ByteSize.text(Int64(source.size), locale: env.uiLocale) : nil
        return (label.isEmpty ? source.addon : label, Text(verbatim: [size, source.addon.isEmpty ? nil : source.addon].compactMap { $0 }.joined(separator: " · ")))
    }

    func report(_ outcome: TitleModel.DownloadOutcome, _ model: TitleModel, videoID: String? = nil) async {
        switch outcome {
        // N1: el póster vuela a Biblioteca. Una sola: lo dice el botón o el renglón (su avance), sin aviso encima. Varias: un
        // aviso breve.
        case .queued(let n):
            env.ui.downloadFlight = DownloadFlight(poster: model.poster)
            if n > 1 { env.notify(format: "Descargando %lld episodios", n, tone: .success, action: .downloads) }
        // «Ya está descargada · Ver»: la copia del iPhone, sin red.
        default: env.report(outcome, downloaded: videoID.map { (model.metaID, $0) })
        }
        await model.refreshState()
    }

    // MARK: tu calificación
    /// «Tu calificación»: tus estrellas de Trakt en la ficha (con Trakt y un título con IMDb). Tocar la misma la quita. Al final
    /// del mismo renglón, el botón redondo de «Tu nota» (F1, 12 nov 2026), centrado con las estrellas.
    @ViewBuilder func yourRating(_ model: TitleModel) -> some View {
        if model.canFavorite {
            let ratings = env.ratings
            let _ = ratings.track()
            let stars = RatingStars(value: ratings.stars(model.metaID)) { stars in
                Task { await ratings.rate(imdb: model.metaID, kind: model.kind, stars: stars) }
            }
            // FI-18: ya calificada, el nombre dice tu nota en palabras («Me gustó · 4 de 5»), como la TV.
            let name = (ratings.stars(model.metaID).map(RatingStars.words) ?? Text("Tu calificación")).recipe(.secondary, color: DS.textMuted).lineLimit(1)
            // En un renglón si cabe entero (iPad, Mac); si no, el nombre arriba y abajo las estrellas a la izquierda y la nota a
            // la derecha, centradas entre sí (el nombre nunca parte en dos).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Space.s4) { name.fixedSize(); stars; Spacer(minLength: 0); noteButton(model) }   // las estrellas junto a su nombre (antes ~300 pt de hueco, crítica 11 dic 2026)
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    name
                    HStack(spacing: DS.Space.s2) { stars; Spacer(minLength: 0); noteButton(model) }
                }
            }
            .accessibilityElement(children: .contain)   // las estrellas conservan su identificador («rating-stars»)
            .accessibilityIdentifier("title-your-rating")
        }
    }

    /// Calificar un capítulo (con Trakt): su video id es la clave en Trakt.
    func rateEpisode(_ model: TitleModel, _ videoID: String) -> ((Double?) -> Void)? {
        guard model.canFavorite else { return nil }
        let ratings = env.ratings
        return { (stars: Double?) -> Void in Task { await ratings.rate(imdb: videoID, kind: "series", stars: stars) } }
    }

    /// «▶ Ver» o «▶ Continuar T2 E6»; si ibas a medias, una línea con la barrita, cuánto falta y ↺ «Desde el principio» (R1; la
    /// TV lo dice con texto, `core/watch.js`). La versión que va a sonar va en la zona derecha del botón («🇲🇽 1080p ⌄», `playVersion`); sin
    /// versiones o sin red, el botón va entero y el aviso abajo. Mientras carga la ficha, «Cargando la ficha» entero; mientras se busca la
    /// versión de un episodio que ya se sabe, la zona derecha en gris con su ancho.
    func continueAction(_ model: TitleModel) -> ContinueAction {
        let label = model.continueLabel
        let go = { play(model) }
        // La ficha no llegó: «Reintentar» también en una película o una serie que ya empezaste (antes decía «Ver» y llevaba
        // a «Sin internet», sin otra forma de volver a cargar que salir; revisión del 28 nov 2026).
        if model.loadFailed && !model.isLoading {
            return ContinueAction(title: Text("Reintentar"), symbol: "arrow.clockwise", play: {
                Task { await model.load(); await model.loadBestSource(onCellular: env.connectivity.isCellular) }
            })
        }
        if model.continueVideoID == nil && !model.isLoading {
            // Ya cargó y no hay qué ver: sin red, o una serie que aún no tiene episodios.
            // No cargó (sin red, Cinemeta caído, un id raro): el botón mismo reintenta (OI-3, 20 nov 2026: un error trae su
            // arreglo). El aviso de abajo dice qué pasó.
            if model.error != nil {
                return ContinueAction(title: Text("Reintentar"), symbol: "arrow.clockwise", play: {
                    Task { await model.load(); await model.loadBestSource(onCellular: env.connectivity.isCellular) }
                })
            }
            return ContinueAction(title: Text("Aún sin episodios"), symbol: nil, enabled: false, play: go)
        }
        if model.continueVideoID == nil {
            // Entero mientras carga la ficha: partido, un lado salía gris (apagado) y el otro blanco, y si al final no
            // había episodios la zona de la versión aparecía y se iba (Fernando, 11 nov: «aparece la parte blanca y la otra gris»).
            return ContinueAction(title: Text("Cargando la ficha"), loading: true, enabled: false, play: go)
        }
        // Real-Debrid: «Pedirlo y avisarme» en lugar de «Ver» (R2-A) o cuánto lleva lo pedido (R3, R13).
        if let debrid = debridContinueAction(model) { return debrid }
        if let appear = appearContinueAction(model) { return appear }   // R15: «Avisarme cuando aparezca»
        if let airs = model.continueAirs {
            // Todavía no sale: la fecha en lugar de «Ver» (antes abría un reproductor que fallaba).
            return ContinueAction(title: Text("Sale el \(Strings.date(airs, .dayMonth, language: env.services.appSettings.uiLanguage))"), symbol: "calendar", enabled: false, play: go)
        }
        let ui = env.services.appSettings.uiLanguage
        let languageName = model.recommendedLanguage.map { $0 == "es" ? Strings.tr("Español", language: ui) : Streams.versionLanguageName($0, in: ui) }
        let cause = model.unavailableCause.map { Text(verbatim: $0.title { Strings.tr($0, language: ui) }) }
        // Sin versiones o sin respuesta: el aviso abajo y el botón entero (no hay versión que elegir).
        let note: Text? = model.sourceCheck == .none ? (cause ?? Text("Sin versiones por ahora")) : model.sourceCheck == .offline ? (!env.isOnline ? Text("Sin conexión") : model.offersInstant ? Text("Tus complementos no contestan") : Text("La búsqueda de versiones no contesta"))   // edición: el primero solo con instantStreams
            : nil
        // Buscando de verdad (`.unknown`): si la búsqueda ya contestó y ninguna versión sirve para «Ver», el botón va entero
        // (antes la zona derecha se quedaba en gris para siempre).
        let pending = note == nil && model.recommendedSource == nil && model.sourceCheck == .unknown
        let left = label.isResume ? Vocabulary.runtimeText(minutes: model.minutesToFinish).map { Text("quedan \($0)") } : nil
        return ContinueAction(title: primaryLabel(label, model), progress: model.resumeFraction, left: left, note: note,
                              version: playVersion(model, languageName: languageName, pending: pending),
                              play: go, restart: label.isResume ? { [.none, .offline].contains(model.sourceCheck) ? play(model) : start(model, videoID: nil, fromStart: true) } : nil, aside: wantedAside(model) ?? premiumAside(model, note: note),
                              why: model.poorFit.map(poorFitReason), tint: artAccent)
    }

    /// FIC-3 · «Tu cuenta no tiene Premium» dice qué hacer: «Revisar» abre Ajustes (donde está tu cuenta).
    func premiumAside(_ model: TitleModel, note: Text?) -> (title: Text, symbol: String, action: () -> Void)? {
        guard note != nil, model.sourceCheck == .none, model.unavailableCause == .noPremium else { return nil }
        return (Text("Revisar"), "person.crop.circle.badge.exclamationmark", { env.ui.openSettings = true })
    }

    /// N5-A · «La de inglés pesa 64 GB y aquí no se ve bien» (o «…viene en AV1…»).
    func poorFitReason(_ fit: PoorFit) -> Text {
        let ui = env.services.appSettings.uiLanguage
        let name = VersionText.inline(fit.language.map { Streams.versionLanguageName($0, in: ui) } ?? SourcesModel.quality(fit.source), ui)
        switch fit.problem {
        case .heavy(let gb): return Text("La de \(name) pesa \(String(gb)) GB y aquí no se ve bien")
        case .format(let format): return Text("La de \(name) viene en \(format) y aquí no se ve bien")
        }
    }

    func primaryLabel(_ label: (isResume: Bool, season: Int?, episode: Int?), _ model: TitleModel) -> Text {
        if let s = label.season, let e = label.episode { return label.isResume ? Text("Continuar T\(s) E\(e)") : Text("Ver T\(s) E\(e)") }
        // Los nombres de la TV (`core/watch.js`): «Continuar» siempre dice qué continúa.
        if label.isResume { return model.kind == "series" ? Text("Continuar el episodio") : Text("Continuar la película") }
        return Text("Ver")
    }

}

/// EV1: la tarjeta de un episodio que ya viste (Fernando, 13 nov 2026: «que créate una tarjeta, que no aparezca esta
/// notificación como del sistema, toda fea»; antes, 9 nov, era la pregunta del sistema). Arriba su miniatura, «T2 E5 · nombre»
/// y «Ya lo viste»; grande, «Ver otra vez» con la versión de la serie; debajo, otra versión o idioma y marcarlo como no visto.
/// Es una `ChoiceSheet` (regla «Las preguntas son tarjetas de la app»). https://claude.ai/artifact/25F8bQVYpNq1ZBzj221YVm
struct RewatchCard: ViewModifier {
    @Binding var row: EpisodeRow?
    let version: String
    let again: (String) -> Void
    let versions: (String) -> Void
    let unwatch: (String) -> Void

    func body(content: Content) -> some View {
        content.choiceSheet(item: $row) { episode in
            let name = episode.hasTitle ? Text("T\(episode.season) E\(episode.number) · \(Text(verbatim: episode.title))") : Text("T\(episode.season) E\(episode.number)")
            return ChoiceCard(title: name, detail: Text("Ya lo viste"), art: episode.thumbnail,
                              primary: ChoiceAction(id: "rewatch-again", title: Text("Ver otra vez"), detail: Text.flagged(version), symbol: "play.fill") { again(episode.id) },
                              options: [
                                ChoiceAction(id: "rewatch-versions", title: Text("Otra versión o idioma"), symbol: DS.Symbol.switchVersion) { versions(episode.id) },
                                ChoiceAction(id: "rewatch-unwatch", title: Text("Marcar como no visto"), symbol: DS.Symbol.watched) { unwatch(episode.id) },
                              ],
                              id: "rewatch-card")
        }
    }
}
