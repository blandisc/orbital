import SwiftUI
import UIKit

/// El tamaño de la ventana de la app (con las áreas seguras incluidas): lo que las pantallas usan en vez del de la pantalla.
/// En el iPhone la ventana ocupa la pantalla entera y mide lo mismo; en el iPad (Split View, Stage Manager) y en la Mac la
/// ventana es más chica y cambia de tamaño. La raíz lo actualiza (`.tracksWindowSize()`); quien lo lee dentro de un `body`
/// se vuelve a pintar cuando cambia (Observation). También lo compila la extensión de widgets (por `Tokens.swift`).
@MainActor @Observable
final class WindowMetrics {
    static let shared = WindowMetrics()

    /// Arranca con el tamaño de la pantalla: en el iPhone es el de la ventana desde el primer cuadro (nada brinca al medir).
    private(set) var size: CGSize = WindowMetrics.initialSize

    /// El tamaño de la pantalla de la ventana de la app (`UIScreen.main` quedó en desuso en iOS 26). La extensión de widgets no
    /// tiene ventana ni `UIApplication`: arranca con el mínimo (sus tamaños los da la familia del widget, no estos tokens).
    private static var initialSize: CGSize {
        #if WIDGET_EXTENSION
        return minimum
        #else
        return AppWindows.scene?.screen.bounds.size ?? minimum
        #endif
    }

    /// Para los tokens (`DS`), que no están atados al hilo principal: solo se leen al pintar, que siempre es en él.
    nonisolated static var size: CGSize { MainActor.assumeIsolated { shared.size } }

    /// Lo más chico que puede quedar la ventana en la Mac y en el iPad (Stage Manager, ventanas de iPadOS 26): el iPhone SE,
    /// el tamaño más chico en el que la app está probada. Así ningún acomodo se rompe al achicar la ventana. En la Mac, 560 de
    /// ancho: más angosta, la barra de arriba (logo, «Buscar», pestañas, «Todo» y tu foto) no cabía y se salía por los dos
    /// lados (17 nov 2026, `MacSelfCheck.tour`).
    static let minimum = CGSize(width: ProcessInfo.onMac ? 560 : 375, height: 667)

    /// Pantalla con espacio: la Mac, o una columna desde `roomyWidth` (el iPad de 13" de pie, cualquier iPad acostado). Lo que
    /// en la Mac crece hasta llenar el renglón (tarjetas, canales, la tira de «Decide por mí», el muro de Buscar) crece igual
    /// aquí: en el iPad dejaba media pantalla vacía (Fernando, 17 nov 2026: «tráete de Mac a iPad lo que haga sentido»). Lo del
    /// puntero y la ventana de la Mac (pestañas en el renglón del logo, buscador propio) sigue siendo solo de la Mac.
    nonisolated static var roomy: Bool { column.width >= roomyWidth }   // por el ancho, también en la Mac (espacio, no aparato)
    nonisolated static let roomyWidth: CGFloat = 900

    /// Pantalla grande: 600 puntos o más por su lado corto. La de adentro del iPhone Duo (≈ 669 × 951) lo es; la de afuera
    /// (≈ 466 × 678) y todos los demás iPhone (el más ancho, 440) no. Ahí el iPhone se porta como el iPad: gira libre
    /// (`Orientation.isControlled`) y los controles del reproductor crecen (`DS.PlayerPanel.big`). El lado corto no cambia
    /// al girar, así que la respuesta es la misma de pie y acostado. En el iPad y la Mac no se usa (ya son grandes).
    nonisolated static let largeSide: CGFloat = 600
    nonisolated static func isLarge(_ size: CGSize) -> Bool { min(size.width, size.height) >= largeSide }
    nonisolated static var large: Bool { isLarge(size) }

    /// El pliegue que estorba, en coordenadas de la ventana, como lo da el sistema (`reservedRegions(kind: .division)`, iOS
    /// 27.1; `tracksWindowSize`): solo a medio abrir. `nil` abierto del todo, cerrado, en iOS 26, el iPad y la Mac.
    /// Es lo que manda (espacio, no aparato: docs/producto/espacio-no-aparato/plan.md); las medidas a mano de abajo solo
    /// valen mientras el sistema no ha contestado.
    private(set) var fold: CGRect?
    /// Solo si cae dentro de la ventana: al cerrar el Duo, el sistema da un instante el pliegue viejo fuera de la pantalla de
    /// afuera (y = −203 en 678 × 466, medido el 1 dic 2026) y la pantalla de afuera parpadeaba como abierta.
    nonisolated static var fold: CGRect? {
        MainActor.assumeIsolated {
            guard let f = shared.fold, CGRect(origin: .zero, size: shared.size).insetBy(dx: -1, dy: -1).contains(f) else { return nil }
            return f
        }
    }
    /// El aire que el sistema pide a cada lado del pliegue (`ReservedRegion.margins`, iOS 27.1); nil sin pliegue o antes de 27.1.
    private(set) var foldAir: CGFloat?
    nonisolated static var foldAir: CGFloat? { fold == nil ? nil : MainActor.assumeIsolated { shared.foldAir } }
    func updateFoldAir(_ new: CGFloat?) { let r = new?.rounded(); if r != foldAir { foldAir = r } }
    func updateFold(_ new: CGRect?) {
        let rounded = new.map { CGRect(x: $0.minX.rounded(), y: $0.minY.rounded(), width: $0.width.rounded(), height: $0.height.rounded()) }
        if rounded != fold { fold = rounded }
    }

    /// La pantalla de adentro del Duo (951 × 669 acostado, 669 × 951 de pie): la pantalla grande de un iPhone. Decide lo que
    /// no es el pliegue (el encabezado en el renglón de la hora, el control en la mitad derecha). Para dejar aire al pliegue se
    /// pregunta `foldActive`, nunca esto.
    nonisolated static var duoInner: Bool {
        #if os(iOS) && !WIDGET_EXTENSION
        if fold != nil { return true }
        return !ProcessInfo.onMac && isLarge(size) && MainActor.assumeIsolated { UIDevice.current.userInterfaceIdiom == .phone }
        #else
        return false
        #endif
    }
    /// La pantalla de adentro del Duo, acostada.
    nonisolated static var duoBook: Bool { duoInner && size.width > size.height }
    /// El pliegue estorba (a medio abrir): lo dice el sistema o, mientras no contesta, la bisagra (`halfOpen`). Solo entonces
    /// se le deja aire. Abierto del todo, nada se aparta del pliegue (1 dic 2026).
    nonisolated static var foldActive: Bool { fold != nil || (halfOpen && duoInner) }
    /// A medio abrir con el pliegue vertical (como una laptop de lado): una mitad a cada lado.
    nonisolated static var foldSideways: Bool {
        guard foldActive else { return false }
        if let fold { return fold.height > fold.width }
        return duoBook
    }
    /// A medio abrir con el pliegue horizontal (sobre la mesa): lo que se ve arriba, lo que se toca abajo.
    nonisolated static var foldAcross: Bool { foldActive && !foldSideways }
    /// El ancho del pliegue: el que da el sistema; sin él, el medido en el simulador (x ≈ 455–495 de 951).
    nonisolated static var foldWidth: CGFloat {
        guard let fold else { return measuredFoldWidth }
        return fold.height > fold.width ? fold.width : fold.height
    }
    nonisolated static let measuredFoldWidth: CGFloat = 40
    /// Las dos mitades, sin el pliegue (en coordenadas de la ventana): izquierda y derecha acostado, arriba y abajo de pie.
    nonisolated static var halves: (first: CGRect, second: CGRect)? {
        guard duoInner else { return nil }
        let s = size
        if let f = fold {
            return f.height > f.width
                ? (CGRect(x: 0, y: 0, width: f.minX, height: s.height), CGRect(x: f.maxX, y: 0, width: s.width - f.maxX, height: s.height))
                : (CGRect(x: 0, y: 0, width: s.width, height: f.minY), CGRect(x: 0, y: f.maxY, width: s.width, height: s.height - f.maxY))
        }
        return halves(of: s, book: duoBook, foldWidth: measuredFoldWidth)
    }
    /// Las mitades con el pliegue al centro (lo que se suponía antes de iOS 27.1). Pura, para las pruebas.
    nonisolated static func halves(of s: CGSize, book: Bool, foldWidth w: CGFloat) -> (first: CGRect, second: CGRect) {
        if book {
            let half = ((s.width - w) / 2).rounded(.down)
            return (CGRect(x: 0, y: 0, width: half, height: s.height), CGRect(x: s.width - half, y: 0, width: half, height: s.height))
        }
        let half = ((s.height - w) / 2).rounded(.down)
        return (CGRect(x: 0, y: 0, width: s.width, height: half), CGRect(x: 0, y: s.height - half, width: s.width, height: half))
    }
    /// Una mitad del Duo abierto y acostado, sin el pliegue: la más angosta de las dos (lo que cabe de un lado).
    nonisolated static var duoHalf: CGFloat {
        guard let h = halves, duoBook else { return ((size.width - measuredFoldWidth) / 2).rounded(.down) }
        return min(h.first.width, h.second.width).rounded(.down)
    }
    /// De pie (o a medio abrir sobre la mesa), donde empieza el pliegue, desde arriba.
    nonisolated static var duoFoldTop: CGFloat {
        guard let h = halves, !duoBook else { return ((size.height - measuredFoldWidth) / 2).rounded(.down) }
        return h.first.height.rounded(.down)
    }

    /// Acomodo de teléfono: la ventana es chica por su lado corto (menos de `largeSide`) o tiene pliegue. Todo iPhone, el Duo
    /// (cerrado o abierto) y un iPad angosto (Split View, Slide Over, una ventana chica); el iPad y la Mac con espacio, no. Lo
    /// que antes preguntaba «¿es iPhone?» pregunta esto (espacio, no aparato; 1 dic 2026). La Mac nunca: su barra y su puntero
    /// son suyos (EN2-B).
    nonisolated static var phoneLayout: Bool {
        #if WIDGET_EXTENSION
        return true
        #else
        return !ThisDevice.isMac && (!isLarge(size) || duoInner)
        #endif
    }

    /// iPhone de pie más ancho que lo común (la pantalla de afuera del Duo, 466 × 678, proporción 0,69; los demás iPhone
    /// andan en 0,46): ahí falta alto, así que Inicio junta su encabezado con la hora en un solo renglón (LD2-B, 27 nov
    /// 2026). En el 17 Pro y el resto de iPhone no cambia nada.
    nonisolated static var shortPhone: Bool {
        #if os(iOS) && !WIDGET_EXTENSION
        let s = size
        // Por la forma de la ventana, no por el aparato: una ventana de iPad así de chica y así de ancha se acomoda igual.
        guard !ProcessInfo.onMac, !isLarge(s), s.height > s.width else { return false }
        return s.width / s.height > 0.6
        #else
        return false
        #endif
    }

    /// El título de una pestaña comparte el renglón de la hora y no cabe grande arriba (la ventana baja y ancha de `shortPhone`).
    nonisolated static var titleBesideClock: Bool { shortPhone }

    /// El margen de abajo de la ventana (la barrita de inicio), sin contar el teclado: lo que iOS le suma a una hoja.
    nonisolated static var homeIndicator: CGFloat {
        #if os(iOS) && !WIDGET_EXTENSION
        MainActor.assumeIsolated {
            AppWindows.keyWindow?.safeAreaInsets.bottom ?? 0
        }
        #else
        return 0
        #endif
    }

    /// Las barras al costado (el Duo cerrado, DU1-A): iOS pone la hora y las pestañas en una franja a la derecha, de pie. Abajo
    /// ya no hay barra de pestañas: lo que flota abajo (avisos, «¿Qué tal…?») baja a la orilla en vez de apartarle su lugar.
    /// Se reconoce por el margen seguro del costado, de pie: el de un iPhone acostado (la isla, ~60) no cuenta porque ahí
    /// la ventana es más ancha que alta.
    private(set) var sideBars = false
    nonisolated static var sideBars: Bool { MainActor.assumeIsolated { shared.sideBars } }
    nonisolated static let sideBarInset: CGFloat = 70

    func updateSideBars(_ now: Bool) { if now != sideBars { sideBars = now } }

    /// El Duo a medio abrir (la bisagra, `tracksDuoHalfOpen` en la raíz): el reproductor pone el video en la mitad que queda de
    /// pie (DU5-A, «cine de mesa»). En los demás aparatos siempre es falso.
    private(set) var halfOpen = false
    nonisolated static var halfOpen: Bool { MainActor.assumeIsolated { shared.halfOpen } }
    func updateHalfOpen(_ now: Bool) { if now != halfOpen { halfOpen = now } }

    func update(_ new: CGSize) {
        guard new.width > 0, new.height > 0, new != size else { return }
        let wasLarge = Self.isLarge(size)
        size = new
        #if !WIDGET_EXTENSION
        // iPhone Duo: abrirlo suelta el giro y cerrarlo lo vuelve a fijar; UIKit vuelve a preguntar las orientaciones.
        if Self.isLarge(new) != wasLarge { if Self.isLarge(new) { Orientation.release() } else { Orientation.refreshSupported() } }
        #endif
    }

    /// Lo que de verdad queda para las pantallas: la ventana menos el panel de la derecha (el control de la TV en el iPad
    /// acostado o la Mac). Sin panel, o antes de medir, es la ventana. Lo miden las pestañas (`.tracksColumnSize()`); lo
    /// usan la portada de Inicio y el ancho de las tiras, que con el panel abierto se calculaban con la ventana entera.
    private(set) var measuredColumn: CGSize?
    nonisolated static var column: CGSize { MainActor.assumeIsolated { shared.measuredColumn ?? shared.size } }

    func updateColumn(_ new: CGSize) {
        guard new.width > 0, new.height > 0, new != measuredColumn else { return }
        measuredColumn = new
    }
}

extension View {
    /// Pone al día `WindowMetrics` con el tamaño completo de la ventana: lo que mide la raíz más sus márgenes seguros (barra
    /// de estado, notch, barra de inicio, teclado). Con `ignoresSafeArea` en un fondo la medida seguía sin la barra de estado
    /// y el control completo quedaba ~50 pt más bajo en los iPhone con notch. Una vez, en la raíz.
    func tracksWindowSize() -> some View {
        onGeometryChange(for: CGSize.self) { proxy in
            let inset = proxy.safeAreaInsets
            return CGSize(width: proxy.size.width + inset.leading + inset.trailing, height: proxy.size.height + inset.top + inset.bottom)
        } action: { WindowMetrics.shared.update($0) }
        .tracksFold()
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.height > proxy.size.width
                && max(proxy.safeAreaInsets.leading, proxy.safeAreaInsets.trailing) >= WindowMetrics.sideBarInset
        } action: { WindowMetrics.shared.updateSideBars($0) }
    }

    /// Pone al día `WindowMetrics.column`: lo que miden las pestañas, sin el panel de la derecha. El panel (`.inspector`) les llega
    /// como margen seguro a la derecha: el ancho va sin los márgenes de los lados (con ellos volvía a ser la ventana entera) y el
    /// alto con los de arriba y abajo. Una vez, en las pestañas, antes del `.inspector`. Redondeado al punto.
    func tracksColumnSize() -> some View {
        onGeometryChange(for: CGSize.self) { proxy in
            let inset = proxy.safeAreaInsets
            return CGSize(width: proxy.size.width.rounded(),
                          height: (proxy.size.height + inset.top + inset.bottom).rounded())
        } action: { WindowMetrics.shared.updateColumn($0) }
    }
}

extension View {
    /// El pliegue que da el sistema (iOS 27.1), en coordenadas de la ventana. Antes de 27.1 (y con el Xcode 26.3 de la CI) no
    /// hace nada: `WindowMetrics.fold` se queda en `nil` y valen las medidas de siempre (EN1-A, 1 dic 2026).
    @ViewBuilder func tracksFold() -> some View {
        #if compiler(>=6.4) && os(iOS) && !WIDGET_EXTENSION
        if #available(iOS 27.1, *) {
            onGeometryChange(for: FoldReading?.self) { proxy in
                let inset = proxy.safeAreaInsets
                // Solo el pliegue activo (a medio abrir). Abierto del todo no estorba: la pantalla se usa entera, como un iPad
                // (la guía de Apple del Duo; Fernando, 1 dic 2026: «no metas el espacio del pliegue»).
                guard let region = proxy.reservedRegions(kind: .division, layoutDirectionBehavior: .fixed).first(where: \.isActive)
                else { return nil }
                let m = region.margins, sideways = region.frame.height > region.frame.width
                // El aire lo dice el sistema (1 dic 2026); antes era una medida nuestra (`DS.Fold.air`).
                let air = sideways ? max(m.leading, m.trailing) : max(m.top, m.bottom)
                return FoldReading(frame: region.frame.offsetBy(dx: inset.leading, dy: inset.top), air: air > 0 ? air : nil)
            } action: { WindowMetrics.shared.updateFold($0?.frame); WindowMetrics.shared.updateFoldAir($0?.air) }
        } else { self }
        #else
        self
        #endif
    }
}

/// Lo que se lee del pliegue del sistema: dónde está y cuánto aire pide a cada lado.
struct FoldReading: Equatable { var frame: CGRect; var air: CGFloat? }
