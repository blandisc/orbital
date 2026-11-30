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
    nonisolated static var roomy: Bool { ProcessInfo.onMac || column.width >= roomyWidth }
    nonisolated static let roomyWidth: CGFloat = 900

    /// Pantalla grande: 600 puntos o más por su lado corto. La de adentro del iPhone Duo (≈ 669 × 951) lo es; la de afuera
    /// (≈ 466 × 678) y todos los demás iPhone (el más ancho, 440) no. Ahí el iPhone se porta como el iPad: gira libre
    /// (`Orientation.isControlled`) y los controles del reproductor crecen (`DS.PlayerPanel.big`). El lado corto no cambia
    /// al girar, así que la respuesta es la misma de pie y acostado. En el iPad y la Mac no se usa (ya son grandes).
    nonisolated static let largeSide: CGFloat = 600
    nonisolated static func isLarge(_ size: CGSize) -> Bool { min(size.width, size.height) >= largeSide }
    nonisolated static var large: Bool { isLarge(size) }

    /// La pantalla de adentro del Duo (951 × 669 acostado, 669 × 951 de pie): el único iPhone grande (`isLarge`). Su pliegue
    /// (≈ `foldWidth` pt) cruza la pantalla por en medio: vertical acostado, horizontal de pie. iOS 27.2 no dice dónde está;
    /// el aparato lo pone siempre al centro.
    nonisolated static var duoInner: Bool {
        #if os(iOS) && !WIDGET_EXTENSION
        return !ProcessInfo.onMac && isLarge(size) && MainActor.assumeIsolated { UIDevice.current.userInterfaceIdiom == .phone }
        #else
        return false
        #endif
    }
    /// El Duo abierto y acostado, como un libro: el pliegue es vertical y parte la pantalla en dos mitades.
    nonisolated static var duoBook: Bool { duoInner && size.width > size.height }
    /// El ancho del pliegue de adentro (medido en el simulador: x ≈ 455–495 de 951).
    nonisolated static let foldWidth: CGFloat = 40
    /// Una mitad del Duo abierto, sin el pliegue: lo que cabe de un lado.
    nonisolated static var duoHalf: CGFloat { ((size.width - foldWidth) / 2).rounded(.down) }
    /// De pie (o a medio abrir sobre la mesa), donde empieza el pliegue, desde arriba: la mitad de arriba sin el pliegue.
    nonisolated static var duoFoldTop: CGFloat { ((size.height - foldWidth) / 2).rounded(.down) }

    /// iPhone de pie más ancho que lo común (la pantalla de afuera del Duo, 466 × 678, proporción 0,69; los demás iPhone
    /// andan en 0,46): ahí falta alto, así que Inicio junta su encabezado con la hora en un solo renglón (LD2-B, 27 nov
    /// 2026). En el 17 Pro y el resto de iPhone no cambia nada.
    nonisolated static var shortPhone: Bool {
        #if os(iOS) && !WIDGET_EXTENSION
        let s = size
        guard !ProcessInfo.onMac, !isLarge(s), s.height > s.width else { return false }
        return MainActor.assumeIsolated { UIDevice.current.userInterfaceIdiom == .phone } && s.width / s.height > 0.6
        #else
        return false
        #endif
    }

    /// El margen de abajo de la ventana (la barrita de inicio), sin contar el teclado: lo que iOS le suma a una hoja.
    nonisolated static var homeIndicator: CGFloat {
        #if os(iOS) && !WIDGET_EXTENSION
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.bottom ?? 0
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
        if Self.isLarge(new) != wasLarge { Orientation.refreshSupported() }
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
