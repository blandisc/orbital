import SwiftUI
import UIKit
import CoreImage
import OrbitalCore
import OrbitalModels
import OrbitalAddons

// Las piezas del catálogo de Orbital para iPhone. Una pantalla se arma con estas; si falta una, se agrega aquí.
// Equivalencias con la TV: Chip, Badge, Progress, SectionHead, Card (PosterCard), FeatureTile (HeroCard), Mosaic (`Design/Mosaic.swift` ↔ `foryou-mosaic`), Button, Sheet.


/// Lo que le dice la app a quien la usa: el aviso en línea, el selector segmentado y el estado vacío.
/// Un aviso corto con su color (sin conexión, error).
struct DSNotice: View {
    /// El tono es el de los avisos del paquete (`NoticeTone`): la cola de avisos no conoce SwiftUI.
    typealias Tone = NoticeTone
    let text: Text
    var tone: Tone = .info

    init(text: LocalizedStringKey, tone: Tone = .info) { self.text = Text(text); self.tone = tone }
    /// Un texto ya en el idioma de la app (un error o aviso traducido con `Strings.message`): tal cual, sin buscarlo otra vez.
    init(verbatim: String, tone: Tone = .info) { self.text = Text(verbatim: verbatim); self.tone = tone }

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            Image(systemName: symbol)
            text.font(DS.TextRecipe.footnote.font).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .foregroundStyle(color)
        .padding(DS.Space.s2)
        .dsCard(translucent: true)
    }

    private var symbol: String {
        switch tone { case .info: "info.circle"; case .success: "checkmark.circle.fill"; case .warn: "exclamationmark.triangle"; case .error: "exclamationmark.triangle.fill" }
    }

    private var color: Color {
        switch tone { case .info: DS.textMuted; case .success: DS.good; case .warn: DS.warning; case .error: DS.danger }
    }
}

/// Un problema siempre trae su arreglo (Fernando, 3 nov 2026: P3-B, P5-A, P6-A). Qué pasa (ámbar, con su ícono), por qué
/// (gris) y, debajo, el arreglo de un toque: el primero es el principal (blanco), los demás de vidrio. Va arriba de la
/// página, donde se ve al abrirla, y solo cuando pasa: si todo va bien, la página no cambia. Los arreglos no son opcionales
/// (`fixes` es obligatorio): un problema sin salida es un aviso de una línea (`DSNotice`).
struct DSProblem<Fixes: View>: View {
    let title: Text
    var detail: Text?
    var symbol = "exclamationmark.triangle"
    @ViewBuilder let fixes: Fixes

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            IconBeside(symbol: symbol, color: DS.warning) {
                title.recipe(.labelLarge, color: DS.text)
                if let detail { detail.recipe(.footnote, color: DS.textMuted).fixedSize(horizontal: false, vertical: true) }
            }
            VStack(spacing: DS.Space.s2) { fixes }
        }
        .padding(.vertical, DS.Space.s2)
        .accessibilityElement(children: .contain)
    }
}

/// Los arreglos de un `DSProblem`: el primero, el principal en blanco; los demás, de vidrio (su texto va a lo ancho).
extension View {
    @ViewBuilder func dsProblemFix(primary: Bool) -> some View {
        if primary { dsPrimaryButton(size: .large) } else { dsSecondaryButton().dsControlSize(.large) }
    }
}

/// Cuando algo no llegó: la causa de verdad (sin internet, un servicio que no contesta, algo sin conectar), qué sigue
/// funcionando y la salida («Tus descargas», «Reintentar», «Abrir Ajustes»). Es el aviso del modo degradado
/// (`docs/producto/modo-degradado.md`); `DSNotice` queda para avisos de una línea sin salida.
struct DSDegradedNotice: View {
    let state: Degraded
    /// El texto en el idioma de la app (`env.message`): la pieza no lee el estado de la app.
    let text: (String) -> String
    /// La salida principal («Tus descargas», «Reintentar», «Abrir Ajustes»).
    let act: () -> Void
    /// «Reintentar» al lado, cuando la salida principal es otra; nil: no se ofrece.
    var retry: (() -> Void)?
    /// «Descartar» al final: quita el aviso por esta vez; nil: no se ofrece.
    var dismiss: (() -> Void)?
    /// La nube que se nombra («TorBox no contesta»).
    var service: DebridService = .realDebrid

    /// «Reintentar» recién tocado: la ruedita en su lugar un momento, para que se note que fue a buscar (antes no pasaba nada
    /// visible; si contesta, el aviso se va solo).
    @State private var retrying = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            // NC-A (Fer, 11 dic 2026: «pule el aviso de que tu Orbital no contesta»): el ícono en su círculo de color, el título
            // como título (antes una etiqueta chica de color) y «Descartar» como ✕ en la esquina, no una cápsula más.
            HStack(alignment: .top, spacing: DS.Space.s2) {
                Image(systemName: state.symbol).font(DS.TextRecipe.label.font).foregroundStyle(color)
                    .frame(width: DS.Notice.badge, height: DS.Notice.badge)
                    .background(Circle().fill(color.opacity(DS.Notice.badgeTint)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(verbatim: state.title(text, service: service)).recipe(.cardTitle)
                    Text(verbatim: state.detail(text, service: service)).recipe(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let dismiss {
                    DSIconButton(symbol: "xmark", label: "Descartar", size: .small, action: dismiss).accessibilityIdentifier("degraded-dismiss")
                }
            }
            HStack(spacing: DS.Space.s2) {
                Button { tapped(act, isRetry: state.action == .retry) } label: {
                    if retrying, state.action == .retry { Label { Text(verbatim: text("Buscando…")) } icon: { DSSpinner(small: true) } }
                    else { Label(text(state.actionTitle), systemImage: actionSymbol) }
                }
                .accessibilityIdentifier("degraded-action")
                // Sin internet la salida es Descargas; reintentar va al lado (la red pudo volver).
                if state.action != .retry, let retry {
                    Button { tapped(retry, isRetry: true) } label: {
                        if retrying { Label { Text(verbatim: text("Buscando…")) } icon: { DSSpinner(small: true) } }
                        else { Label(text("Reintentar"), systemImage: "arrow.clockwise") }
                    }
                    .accessibilityIdentifier("degraded-retry")
                }
            }
            .disabled(retrying)
            .dsGlassButton().dsControlSize(.small)
            .padding(.leading, DS.Notice.badge + DS.Space.s2)   // bajo el texto, no bajo el ícono
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.s4)
        .dsCard(translucent: true)
        // El Duo abierto y acostado: la tarjeta en la mitad izquierda; su texto ya no cruza el pliegue (30 nov 2026).
        .frame(maxWidth: DS.Fold.splits ? DS.Fold.half : .infinity, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("degraded-notice")
    }

    private func tapped(_ action: () -> Void, isRetry: Bool) {
        action()
        guard isRetry else { return }
        retrying = true
        Task { try? await Task.sleep(for: DS.Notice.retryFeedback); retrying = false }
    }

    private var actionSymbol: String {
        switch state.action { case .retry: "arrow.clockwise"; case .settings: "gearshape"; case .downloads: "arrow.down.circle" }
    }

    private var color: Color {
        switch state { case .notConnected: DS.accent; case .offline, .down: DS.warning }
    }
}

/// Los cuatro estados de un área (lenguaje de diseño): vacía → `DSEmptyState`; cargando → el esqueleto de su forma
/// (`FeedSkeleton`, `ShelfSkeleton`, `CheckRowSkeleton`) o, si no es una lista, `DSLoadingState`; sin conexión o con error →
/// `DSErrorState` con «Reintentar». Dentro de una sección, un aviso → `DSNotice` y lo que espera junto a un botón, el
/// `ProgressView` chico con su texto («Conectando…»).
/// Un área vacía (Descargas vacía, sin resultados, nada con estos filtros): el vacío nativo de iOS con un ícono, qué pasa y,
/// si lo hay, qué hacer. Va arriba, donde empezaría la lista, nunca al centro de la pantalla: igual en las partes de la
/// Biblioteca (I13, revisión del 10 nov). En la Mac sí va al centro de su área (RB2, 16 nov 2026).
struct DSEmptyState<Actions: View>: View {
    let symbol: String
    let title: Text
    var message: Text?
    /// En la Mac y el iPad ancho, el aviso llena casi todo lo visible (RB2). `false` cuando es una de varias partes de la
    /// pantalla (las dos de Descargas): ahí, estirado dentro de su renglón, el ícono se cortaba y el botón no se veía
    /// (revisión de la Mac, 22 nov 2026).
    var fills = true
    @ViewBuilder var actions: Actions

    var body: some View {
        ContentUnavailableView {
            Label { title } icon: { Image(systemName: symbol) }
        } description: {
            if let message { message }
        } actions: {
            actions.dsGlassButton().dsControlSize(.large)
        }
        // Arriba, donde empezaría la lista (regla de bordes, §4): sin esto el vacío del sistema se estira y queda al centro
        // aunque lo pongan arriba (revisión del 11 nov: Descargas vacía seguía al centro).
        .fixedSize(horizontal: false, vertical: true)
        // El Duo abierto y acostado: en la mitad izquierda, no centrado encima del pliegue (revisión del 30 nov 2026).
        .frame(maxWidth: DS.Fold.splits ? DS.Fold.half : .infinity)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(MacEmptyHeight(on: fills))
    }
}

/// Un filtro que dejó todo fuera (Todo · Películas · Series, «Sin ver»): lo dice y regresa a «Todo» con un toque; nunca la
/// pantalla en blanco (revisión del 29 nov 2026: Mi media con «Sin ver» y todo visto quedaba vacía). El mismo en Buscar,
/// Mi media, Guardado y las listas.
extension DSEmptyState where Actions == Button<Text> {
    static func filteredOut(_ title: Text? = nil, fills: Bool = true, showAll: @escaping () -> Void) -> Self {
        DSEmptyState(symbol: DS.Symbol.sortFilter, title: title ?? Text("Nada de ese tipo"), message: Text("Prueba con «Todo»."),
                     fills: fills) { Button("Ver todo", action: showAll) }
    }
}

/// RB2 (Fernando, 16 nov 2026): en la Mac, con la ventana grande, arriba y chico parecía que la pantalla no había cargado. Ahí
/// el aviso ocupa casi todo el alto de lo que lo contiene (`DS.Mac.emptyShare` de lo visible del desplazamiento, o de la
/// hoja), no de la ventana entera: en una hoja chica no se sale. También el iPad con espacio (17 nov 2026: en el de 13" el
/// aviso de Biblioteca quedaba arriba y el resto vacío); el iPhone, arriba.
private struct MacEmptyHeight: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on, WindowMetrics.roomy {
            content.containerRelativeFrame(.vertical) { length, _ in length * DS.Mac.emptyShare }   // ds-exception: el alto (no el ancho) de lo visible, para centrar el aviso
        } else {
            content
        }
    }
}

extension DSEmptyState where Actions == EmptyView {
    init(symbol: String, title: Text, message: Text? = nil, fills: Bool = true) {
        self.init(symbol: symbol, title: title, message: message, fills: fills) { EmptyView() }
    }
}

/// Un área que está cargando y no es una lista (una persona, una colección, el calendario): el indicador de iOS al centro, con
/// el mismo aire en toda la app. Las listas y filas cargan con el esqueleto de su forma.
struct DSLoadingState: View {
    /// `area`: la ruedita de un área que carga. `player`: el botón grande del reproductor con la carga dentro (con o sin
    /// controles se ve igual y en el mismo punto). Una sola pieza para cargar: ninguna pantalla arma su propia ruedita
    /// (`DesignRulesTests.testLoadingUsesTheCatalog`).
    enum Size { case area, player }
    var size: Size = .area

    var body: some View {
        switch size {
        case .area:
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Space.s12)
                .accessibilityLabel(Text("Cargando"))
        case .player:
            PlayPauseButton(playing: false, loading: true) {}
                .accessibilityIdentifier("player-loading")
        }
    }
}

/// Un área que no pudo cargar: sin conexión («Sin conexión») o porque el servicio no contestó («No se pudo cargar»), con
/// «Reintentar». Nunca un vacío que diga «nada» cuando lo que pasó es que no llegó.
struct DSErrorState: View {
    var offline = false
    /// En falso: al final de una lista que ya tiene algo (la página siguiente no llegó), sin ocupar toda la pantalla.
    var fills = true
    let retry: () -> Void

    var body: some View {
        DSEmptyState(symbol: offline ? "wifi.slash" : "exclamationmark.triangle",
                     title: offline ? Text("Sin conexión") : Text("No se pudo cargar"),
                     message: offline ? Text("Revisa tu internet e intenta de nuevo.") : Text("Intenta de nuevo en un momento."), fills: fills) {
            Button("Reintentar", systemImage: "arrow.clockwise", action: retry)
        }
    }
}

