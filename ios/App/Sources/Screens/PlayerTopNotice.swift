import SwiftUI
import OrbitalCore

/// El aviso de texto de arriba del reproductor: uno solo a la vez. Antes cada aviso (la versión, la guía del pellizco, el de
/// subtítulos, el de la imagen y el del zoom) se pintaba por su lado en el mismo lugar y al pellizcar chocaban dos (Fernando,
/// 23 nov 2026). Regla en `docs/ios-interfaz.md` § «Un aviso arriba a la vez»; `DesignRulesTests+TopNotice` la cuida.
enum PlayerTopNotice {
    case notice(PlayerScreen.PlayerNotice), pinch, zoom(VideoZoom), subtitle(String), framed
}

extension PlayerScreen {
    /// Cuál se ve. Primero lo que haces con los dedos (la guía del pellizco, mientras dura), luego el aviso con botones, luego el
    /// resultado de lo que acabas de hacer (el zoom) y al final lo que solo informa. Con el candado, ninguno (lo dice la cápsula).
    /// Los que no caben no se pierden: cada uno tiene su propio reloj y sale si sigue vigente cuando se libera el lugar.
    var topNotice: PlayerTopNotice? {
        guard !padlock.lockNoticeVisible else { return nil }
        // Mientras sale el aviso del ×2 (manteniendo, o los dos segundos al fijarlo), ningún otro: uno a la vez (VX-C). Los
        // demás esperan su turno con su propio reloj. Con los controles a la vista conviven: cada uno en su lugar.
        if drag.isFastForwarding && (drag.fastForwardHolding || drag.fastForwardLinger) && !padlock.locked { return nil }
        if framing.pinching { return .pinch }
        if let notice = notices.notice { return .notice(notice) }
        if let shown = framing.zoomToast { return .zoom(shown) }
        if let text = notices.subtitleToast { return .subtitle(text) }
        if framing.framedToast { return .framed }
        return nil
    }

    /// La píldora de arriba, la misma para todos los avisos breves (sin tocar su forma: `DSToastPill`).
    /// Con `iconAction` (↺ en «Orbital ajustó la imagen»), el aviso solo toma toques en ese botón y VoiceOver lo alcanza.
    func topPill(_ text: LocalizedStringKey, detail: Text? = nil, iconAction: DSToastPill.IconAction? = nil) -> some View {
        noticeSlot(DSToastPill(text: text, detail: detail, iconAction: iconAction), top: DS.Space.s16)
            .transition(.opacity).allowsHitTesting(iconAction != nil).accessibilityHidden(iconAction == nil)
    }

    /// Lo que tapa el panel a la derecha (acostado y abierto): el aviso se corre para quedar sobre el video. Se mide con la
    /// ventana, sin `GeometryReader` (envolver el aviso en uno cerraba la app al copiar su texto).
    private var dockCover: CGFloat {
        guard landscape, dockState.subtitleDock, let screen = AppWindows.keyWindow?.bounds.size else { return 0 }
        return max(0, screen.width - Self.sideDock(in: screen).panel.minX)
    }

    /// El ancho del video del iPod, con lo que mide el reproductor (`layoutSize`, sin `GeometryReader`; la ventana y la pantalla
    /// decían el ancho de la pantalla de adentro con el Duo cerrado).
    private var ipodVideoWidth: CGFloat? {
        // La cápsula llega a la orilla de la pantalla del iPod (el aviso trae su propio margen, `noticeWidth`).
        layoutSize == .zero ? nil : IPodLayout(in: layoutSize, aspect: portraitAspect).screen.width + DS.Space.gutter * 2
    }

    /// Dónde va un aviso: en horizontal (y en el iPod), arriba; en vertical, en el espacio libre de abajo. En vertical,
    /// arriba caía sobre el video y se encimaba con la ruedita de carga y el botón grande (Fernando, 26 nov 2026: «Probando
    /// otra versión» tapaba la carga). Regla: un aviso nunca tapa un botón ni la carga.
    /// Acostado con el panel abierto, el aviso va sobre el video (lo que queda a la izquierda del panel): centrado en toda la
    /// pantalla quedaba debajo del panel y se leía «Subtítulos ajustados a tu c…» (SU-A con una película real, 7 dic 2026).
    @ViewBuilder func noticeSlot(_ content: some View, top: CGFloat) -> some View {
        if ipod != nil, !landscape, !failed(holder.model) {
            // En el iPod, sobre el video y bajo la barra «Reproduciendo»: nunca encima de la barra del aparato.
            // Del ancho del video del iPod: afuera, sobre el cuerpo blanco, no se leía (9 dic 2026).
            VStack { content.frame(maxWidth: ipodVideoWidth); Spacer() }.padding(.top, IPodLayout.videoTop + DS.Space.s2)
        } else if landscape || ipod != nil {
            VStack { content; Spacer() }.padding(.top, top).padding(.trailing, dockCover)
        } else {
            VStack { Spacer(); content }.padding(.bottom, DS.Space.s16)
        }
    }
}
