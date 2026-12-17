import SwiftUI
import OrbitalCore
import OrbitalModels

/// «Para ti»: el mosaico (como en la TV, solo películas y series) y las listas (Trakt y plataformas).
struct ParaTiView: View {
    let onOpenDirectory: (ExploreDestination) -> Void
    @Environment(\.titleName) var titleName
    @Environment(AppEnvironment.self) private var env
    @State private var model: ModelObserver<ParaTiModel>
    @State private var tint = ArtTint()
    /// Escondida en la baraja de la Mac (solo se lee dentro de acciones, no al dibujar: cambiar de pestaña no la repinta).
    @TabHidden private var tabHidden
    /// El arte de la pieza enfocada del mosaico: el fondo de toda la pantalla toma su tono (nil en el ambiente o en Listas).
    @State private var focusedArt: String?
    /// La sugerencia enfocada del mosaico (su información va bajo él).
    @State private var focused: Suggestion?
    /// Una ficha abierta desde la franja del mosaico («Ver la serie»).
    @State private var openTitle: TitleRoute?
    /// «Decide por mí» abierto desde su puerta en Listas (la de Inicio abre la misma hoja sobre Inicio; adentro, «Tres que
    /// caben» y «Desliza y guarda»).
    @State private var deciding = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// El mosaico a pantalla completa en el iPhone (Fer, 11 dic 2026: «una pantalla completa de todos los pósters, donde el
    /// único botón es para darle para atrás»): sin barra de pestañas, sin «Actualizar» ni perfil; los pósters de orilla a orilla.
    /// Es lo que el muro de Explorar alcanza al enderezarse: así el cambio no se nota. En el iPad ancho y la Mac sigue con su barra.
    private func immersive(_ m: ParaTiModel) -> Bool { m.mode == .mosaic && !TopRow.tabsInLogoRow }   // también el Duo abierto y el iPad (Fer, 11 dic 2026); la Mac y el iPad ancho llevan las pestañas arriba

    /// El mismo `ParaTiModel` de toda la app (`env.paraTi`): «Decide por mí» lo usa también desde Inicio.
    init(onOpenDirectory: @escaping (ExploreDestination) -> Void) {
        self.onOpenDirectory = onOpenDirectory
        _model = State(wrappedValue: AppEnvironment.shared.paraTi)
    }

    /// El mosaico con su pie (la pieza elegida). Aparte del cuerpo: el compilador de la CI (Xcode 26.3) no alcanzaba a revisarlo.
    private func mosaicPart(_ m: ParaTiModel) -> some View {
        Mosaic(items: m.mosaic, watchlistKeys: m.watchlistKeys, demoFocus: demoFocusImdb, onDismiss: { s in Task { await m.dismiss(s) } },
               onFocusChange: { new in
                   // Sin nada elegido (al abrir, o al pasar de largo) no hay pie; elegir una lo muestra.
                   focused = new
                   if let new { focusedArt = new.wide }
               }, onOpen: { openTitle = $0.route }, loading: m.isLoading, retry: { Task { await m.refresh() } })
        // Deslizar de lado (a cualquier lado: el mosaico solo sube y baja) regresa a Explorar, como la flecha.
        .simultaneousGesture(DragGesture(minimumDistance: DS.Gesture.axisThreshold).onEnded { value in
            let dx = value.translation.width, dy = value.translation.height
            if abs(dx) > DS.Mosaic.swipeBack, abs(dx) > abs(dy) * 2 { m.mode = .lists }
        })
        // La pieza elegida, contada sobre el pie del mosaico (flota: el mosaico no cambia de alto al elegir o soltar).
        .overlay(alignment: .bottom) {
            if DS.Mosaic.uniform, let item = focused {
                // Como la TV: el motivo tal cual, y una serie sugerida abre su ficha («Ver la serie»), no un episodio al azar.
                MosaicCaption(reason: Text(badgeKey(item.reason)), title: titleName(item.title, id: item.imdb, kind: item.kind), logo: titleName.logo(item.logo, for: item.title, id: item.imdb, kind: item.kind),
                              data: (factStrings(item, language: env.language).first ?? "").components(separatedBy: " · "), isSeries: item.kind == "series",
                              open: { openTitle = item.route },
                              watch: { if item.kind == "series" { openTitle = item.route } else { Task { await env.play(item) } } }) {
                    JourneyLinks(anchor: item.motorID, menu: true) { openTitle = $0 }
                    SuggestionActions(suggestion: item, includeWatch: false) { s in Task { await m.dismiss(s) } }
                }
                .padding(DS.Space.s4)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous))
                .padding(.horizontal, DS.Space.gutter).padding(.bottom, DS.Space.s16)
                // Los avisos («En la TV») salen encima del pie, no sobre sus botones.
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if !tabHidden { env.ui.noticeLift = $0 } }   // armada escondida (la baraja de la Mac la prepara antes): no mueve los avisos de otra pestaña
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(item.imdb)
            }
        }
        .onChange(of: focused == nil) { _, none in if none, env.ui.noticeLift != 0 { env.ui.noticeLift = 0 } }
        .onDisappear { if env.ui.noticeLift != 0 { env.ui.noticeLift = 0 } }
        .onTabHidden { hidden in if hidden, env.ui.noticeLift != 0 { env.ui.noticeLift = 0 } }
    }

    /// Las listas (con la puerta de «Decide por mí»).
    private var listsPart: some View {
        ListsView(observer: model, onOpenDirectory: onOpenDirectory, onDecide: { deciding = true }, onOpen: { openTitle = $0 })
            .onAppear { if !tabHidden, env.ui.noticeLift != 0 { env.ui.noticeLift = 0 } }
    }

    var body: some View {
        let m = model.model
        VStack(spacing: DS.Space.s2) {
            if let error = m.error, m.mosaic.isEmpty, m.lists.isEmpty { DSNotice(verbatim: env.message(error)).padding(.horizontal, DS.Space.gutter) }
            switch m.mode {
            case .mosaic:
                // MO1: el mosaico crece desde la portada (arriba) y al salir regresa a ella, mientras la portada se inclina otra vez.
                mosaicPart(m)
                    .ignoresSafeArea(edges: immersive(m) ? .all : [])
                    // MT4-A (Fernando, 25 nov 2026, captura): entre las columnas se veía el muro de Explorar todavía detrás (una
                    // copia corrida del mosaico) al soltar; el mosaico lleva su propio fondo y va encima de todo.
                    .background(Backdrop(tint: tint.colors).ignoresSafeArea())
                    .zIndex(2)   // ds-exception: el mosaico tapa el muro de Explorar mientras entra (MT4-A)
                    .transition(MosaicCover.mosaicTransition(reduceMotion))
                    // La Mac: el logo y las pestañas en su renglón, con «Actualizar» y la ✕ del mosaico (en Listas lo pone `ListsView`).
                    .macOwnTopRow {
                        HStack(spacing: DS.Space.s4) {
                            Button { Task { await m.refresh() } } label: { Image(systemName: "arrow.clockwise") }   // ds-exception: renglón de arriba de la Mac (se usa con puntero)
                                .disabled(m.isLoading).accessibilityLabel(Text("Actualizar"))
                            mosaicBack(m)
                        }
                    }
            case .lists: listsPart.transition(MosaicCover.listsTransition(reduceMotion))
            }
        }
        // El mismo aire bajo el título que Inicio. En listas va adentro de la lista: afuera la despegaba de la orilla y iOS
        // ya no la pasaba detrás de la barra (el mosaico se cortaba en seco bajo el título).
        .padding(.top, m.mode == .lists || immersive(m) ? 0 : DS.Space.s2)
        // El cambio entre Explorar y el mosaico, animado: sin esto su transición (crecer desde la portada) nunca corría y el
        // mosaico aparecía de golpe (Fernando, 22 nov 2026: «hacer más suave la transición a mosaico desde Explorar»).
        .animation(MosaicCover.doorAnimation(reduceMotion), value: m.mode)
        // La barra de pestañas la esconde la pila de Explorar (su `toolbarVisibility` manda sobre la de aquí).
        .onChange(of: immersive(m), initial: true) { _, full in
            if env.ui.mosaicFullScreen != full { withAnimation(MosaicCover.doorAnimation(reduceMotion)) { env.ui.mosaicFullScreen = full } }
            // Las barras ya venían apagadas desde la puerta (`DoorBars`): en el mosaico solo vuelve la de arriba, con su ‹, cuando
            // ya se fueron los botones de Explorar; al volver a Explorar regresan las dos.
            if full { DoorBars.restoreTop(after: DS.ParaTiB.barsBack, duration: DS.ParaTiB.barsFade) }
            else { DoorBars.restore(duration: DS.ParaTiB.barsFade) }
        }
        .onDisappear { if env.ui.mosaicFullScreen { env.ui.mosaicFullScreen = false }; DoorBars.set(1) }
        // Texto sobre arte, siempre con velo: en el mosaico a pantalla completa, la hora y «‹» van encima de los pósters.
        .overlay(alignment: .top) {
            if immersive(m) {
                ArtVeil(kind: .top, at: 1, strength: .deep)
                    .frame(height: DS.Mosaic.barVeil).frame(maxWidth: .infinity).ignoresSafeArea().allowsHitTesting(false)
            }
        }
        .background(Backdrop(tint: m.mode == .mosaic ? tint.colors : nil))
        .task(id: m.mode == .mosaic ? focusedArt : nil) { await tint.load(m.mode == .mosaic ? focusedArt : nil) }
        // El mismo encabezado que Inicio (Fernando, 31 oct 2026): «Para ti» a la izquierda, donde va el logo, y los pósters debajo.
        // En el iPad y la Mac, el título del sistema como Biblioteca: de pie la barra de pestañas va en ese renglón y iOS lo
        // oculta; con el título a mano quedaba encimado a la hora y a la barra (4 nov 2026).
        // HB1 (Fernando, 23 nov 2026: «que los tres sean iguales… que también Explorar se haga chiquito en medio»): en el iPhone y
        // el iPad, el título del sistema como Biblioteca y Buscar, grande arriba y chico al centro al deslizar. En la Mac sin
        // título (su lugar es de las pestañas; con él se iban a «More»); en el mosaico tampoco (va la flecha de regresar).
        .dsTabTitle(!TopRow.tabsInLogoRow && m.mode == .lists ? "Explorar" : "")   // en el Duo, a la izquierda (no en el pliegue)
        .toolbarTitleDisplayMode(!TopRow.tabsInLogoRow && m.mode == .lists ? .inlineLarge : .inline)
        // Solo en el mosaico: en las listas no hay pósters que acercar.
        .learnCoach(.explore, title: "Explorar", detail: "Un toque acerca un póster; el segundo abre su ficha.", active: m.mode == .mosaic)
        .toolbar {
            // En el mosaico, regresar a las listas a la izquierda (antes solo el botón de la derecha, que no se entendía);
            // en las listas, el logo.
            if m.mode == .mosaic, !TopRow.tabsInLogoRow {
                ToolbarItem(placement: .topBarLeading) { mosaicBack(m) }
            }
            // «Decide por mí» ya no está en la barra: tiene una sola puerta, en Listas y en Inicio (DE2, 13 nov 2026).
            // Sin botón de mosaico ↔ listas (Fernando, 31 oct 2026): al mosaico se entra con «Pasear por el mosaico» de la
            // portada y se sale con la flecha de la izquierda o deslizando de lado.
            // «Actualizar»: en Listas, deslizando hacia abajo; el mosaico no se desliza, así que ahí es un botón.
            if m.mode == .mosaic, !immersive(m) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await m.refresh() } } label: { Image(systemName: "arrow.clockwise") }   // ds-exception: en la barra de arriba el sistema le da los 44 pt
                        .disabled(m.isLoading).accessibilityLabel(Text("Actualizar"))
                }
                .dropsFirst()   // si no cabe, se va al «…» antes que regresar o el perfil
            }
            // Sin separar el perfil: en una sola pastilla los botones caben junto al título aun en un SE («Para…» se cortaba).
            // En Listas, `ListsView` pone el índice de secciones y luego el perfil: así el perfil es siempre el último botón.
            // F1: en el iPad y la Mac el perfil no va en el mosaico (está en Explorar, Inicio y Buscar): con él no cabía la flecha
            // de regresar y la barra la escondía en «⋯».
            if m.mode == .mosaic, !TopRow.tabsInLogoRow, !immersive(m) { HeaderActionsToolbar() }
            else if m.mode == .mosaic, TopRow.tabsInLogoRow { ToolbarItem(placement: .topBarTrailing) { mosaicBack(m) } }
        }
        .titleDestinations()
        .navigationDestination(for: SettingsRoute.self) { _ in SettingsView() }
        .openingTitles(item: $openTitle)   // en el iPad y la Mac, en el panel de la derecha
        .onChange(of: env.ui.returnedToApp) { Task { await m.loadIfStale() } }   // de vuelta a la app: al día
        // La baraja de la Mac no vuelve a correr `.task` al regresar a la pestaña: aquí, lo mismo que hacía (solo si ya caducó).
        .onTabHidden { hidden in if !hidden { Task { await m.loadIfStale() } } }
        .task {
            #if DEBUG
            if Demo.isOn, Demo.open == "lists" || Demo.mode == "lists" { m.mode = .lists }
            if Demo.isOn, Demo.mode == "mosaic" { m.mode = .mosaic }
            if Demo.isOn, Demo.open == "decide" { Task { _ = await Task.nap(for: .seconds(4)); deciding = true } }   // cuando ya cargó lo que se sugiere
            if Demo.isOn, Demo.open == "match" { Task { _ = await Task.nap(for: .seconds(4)); deciding = true } }   // con -demo-decide-tab deck, el mazo
            if let start = Demo.startMode { m.mode = start == "lists" ? .lists : .mosaic }
            #endif
            // De vuelta a la pestaña: primero termina el salto de la barra y luego, si hace falta, se refresca.
            if !m.lists.isEmpty || !m.mosaic.isEmpty {
                _ = await Task.nap(for: DS.Motion.tabSettle)
                guard !Task.isCancelled else { return }
            }
            await m.loadIfStale()
        }
        // El widget «Mosaico de una lista»: tus listas de Explorar con sus pósters (cuando cambian los estantes que se ven).
        // MP3 (25 nov 2026, «el mosaico se sigue tardando mucho»): sus pósters se piden en cuanto llega la lista, todos a la vez,
        // no columna por columna mientras se arma el muro (`coverColumnStep`). Misma imagen y mismo tamaño que pinta el mosaico.
        // Lo que depende del turno se vuelve a acomodar al cambiar el turno, también con la app abierta (`turnOver` de la TV):
        // a las 12:00 o a las 19:00 la banda y el mosaico pasan al turno nuevo sin tener que salir y volver.
        .task(id: m.motorTurn.number) {
            do { try await Task.sleep(for: .seconds(m.secondsToTurnEnd + 1)) } catch { return }
            await m.turnOver()
        }
        // La sesión vive en Explorar. Una fila perezosa puede salir de pantalla antes de que llegue el catálogo.
        .task(id: "\(m.motorTurn.number)-\(m.isLoading)-\(m.kind)-\(m.exploration.revision)-\(deciding)-\(env.watchedSomething)-\(env.collections.watchedGeneration)") {
            guard !deciding else { return }
            await m.prepareJourney(labels: JourneyBand.labels, shelf: env.repisa, collections: env.collections)
        }
        .task(id: m.mosaic.count) { ImagePipeline.shared.prefetchPosters(m.mosaic.map(\.poster), maxPoints: DS.Image.mosaic) }
        // La clave lleva el idioma y los títulos (no solo cuántos): uno que entra y otro que sale, o la app en inglés, se publican.
        .task(id: [env.services.appSettings.uiLanguage] + m.visibleShelves.map { "\($0.id):" + m.items(for: $0).map(\.imdb).joined(separator: ",") }) {
            let lists = WidgetListsPublisher.lists(from: m)
            if lists.contains(where: { !$0.posters.isEmpty }) { WidgetListsPublisher.publish(lists) }
        }
        .appSheet(isPresented: $deciding) { DecideSheet { openTitle = $0 } }
        .animation(MosaicCover.doorAnimation(reduceMotion), value: m.mode)
        .animation(DS.Motion.base(reduceMotion), value: focused?.imdb)
    }

    /// F1 (13 nov 2026): la salida del mosaico, siempre a la vista. En el iPhone, la flecha a la izquierda; en el iPad y la Mac
    /// la barra de pestañas va en ese renglón y mandaba lo de la izquierda a «⋯» (no había salida visible, solo deslizar de
    /// lado): ahí es «Cerrar» (✕) al final de la derecha, en el lugar del perfil.
    private func mosaicBack(_ m: ParaTiModel) -> some View {
        Button { m.mode = .lists } label: { Image(systemName: !TopRow.tabsInLogoRow ? "chevron.backward" : DS.Symbol.close) }   // ds-exception: va en la barra de arriba, donde el sistema le da los 44 pt
            .accessibilityLabel(Text("Regresar a Explorar"))
            .accessibilityIdentifier("paraTi-back")
    }

    /// Modo demostración (`-demo-mosaic-focus N`): qué sugerencia enfocar al abrir, para las capturas de CEN-36.
    private var demoFocusImdb: String? {
        #if DEBUG
        guard Demo.isOn, let index = Demo.mosaicFocus, model.model.mosaic.indices.contains(index) else { return nil }
        return model.model.mosaic[index].imdb
        #else
        return nil
        #endif
    }
}
