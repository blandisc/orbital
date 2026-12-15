import CoreGraphics

/// Dónde va el video del reproductor, en un solo cálculo puro (sin pantalla) y probado en iPhone SE, mini y Pro Max: el video en
/// vertical (su alto según la proporción, hasta dónde sube y baja), y el ancho del panel de la derecha en horizontal. Antes vivía
/// dentro de la pantalla, sin pruebas. Las medidas vienen de los tokens de diseño de la app (`PlayerLayout.app`).
public struct PlayerLayout: Sendable {
    /// Lo más arriba que abre el video (debajo de ✕ y el nombre) y lo que deja libre abajo para los controles.
    public var topClearance: CGFloat
    public var controlsReserve: CGFloat
    /// Lo más cuadrado que se le da espacio (4:3) y la proporción ancha de siempre (16:9).
    public var minAspect: Double
    public var wideAspect: CGFloat
    /// El centro por omisión (parte del alto) cuando aún no se sabe el tamaño.
    public var defaultCenter: Double
    /// El panel de la derecha en horizontal: su ancho y lo más que ocupa del ancho total.
    public var panelWidth: CGFloat
    public var panelShare: CGFloat

    public init(topClearance: CGFloat, controlsReserve: CGFloat, minAspect: Double, wideAspect: CGFloat, defaultCenter: Double,
                panelWidth: CGFloat, panelShare: CGFloat) {
        self.topClearance = topClearance; self.controlsReserve = controlsReserve; self.minAspect = minAspect
        self.wideAspect = wideAspect; self.defaultCenter = defaultCenter; self.panelWidth = panelWidth; self.panelShare = panelShare
    }

    /// El alto del video en vertical: de orilla a orilla en la proporción del cuadro. Un video más cuadrado que 16:9 (Los Simpson
    /// en 4:3) crece a lo alto en vez de quedar con franjas a los lados; uno más ancho se queda en la banda 16:9. Nunca invade el
    /// lugar de los controles. En una pantalla bajita (el Duo cerrado) un 4:3 bajo ✕ no crecería nada: ahí usa también la franja
    /// de ✕ (esa barra pasa abajo, como al subir el video) y las franjas negras de los lados se achican.
    public func portraitHeight(in size: CGSize, aspect: Double) -> CGFloat {
        // Una proporción rara del motor (no es número, infinita, cero) cuenta como 16:9: con un NaN el video ocupaba toda la
        // pantalla y empujaba los controles fuera de ella.
        let safe = aspect.isFinite && aspect > 0 ? aspect : Double(wideAspect)
        let ratio = CGFloat(min(max(safe, minAspect), Double(wideAspect)))
        let room = max(portraitBand(in: size), size.height - controlsReserve)
        return min(size.width / ratio, room, size.height)
    }

    /// SI-D1 + SI-D3: lo que queda en vertical para «Audio y subtítulos» bajo el video, medido siempre con la banda 16:9 (no con
    /// el video puesto): un 4:3 (Los Simpson) no vuelve compacta la tarjeta en el 17 Pro, y la medida al cargar, las rayas o
    /// cambiar de versión no la hacen brincar de un modo a otro (revisión de f4d32c4c7).
    public func subtitleDockRoom(in size: CGSize, margins: CGFloat) -> CGFloat {
        size.height - portraitHeight(in: size, aspect: Double(wideAspect)) - margins
    }

    /// La tarjeta va compacta si en ese lugar no cabe completa (`fullHeight`: su alto a tu tamaño de letra).
    public func compactSubtitleDock(in size: CGSize, margins: CGFloat, fullHeight: CGFloat) -> Bool {
        subtitleDockRoom(in: size, margins: margins) < fullHeight
    }

    /// Lo que cabe bajo ✕ y arriba de los controles (nunca menos que la banda 16:9).
    func portraitBand(in size: CGSize) -> CGFloat { max(size.width / wideAspect, size.height - topClearance - controlsReserve) }

    /// Lo más abajo que va el video: arriba de los controles y, si cabe, bajo ✕; el que creció sobre la franja de ✕, hasta arriba.
    func portraitLowest(in size: CGSize, height: CGFloat) -> CGFloat {
        let free = size.height - controlsReserve - height
        return height > portraitBand(in: size) + 0.5 ? max(0, free) : max(topClearance, free)
    }

    /// Lo más abajo que lo puedes arrastrar: hasta la orilla de abajo de la pantalla. Los controles, al salir, van encima del
    /// video con su sombra, como acostado (Fernando, 10 dic 2026, Duo cerrado: «no puedo bajar casi nada»; antes el video se
    /// detenía arriba del lugar de los controles y en una pantalla bajita apenas bajaba).
    func portraitDragLowest(in size: CGSize, height: CGFloat) -> CGFloat {
        max(portraitLowest(in: size, height: height), size.height - height)
    }

    /// El video en vertical a la altura `center` (parte del alto). Sin mover (`center` negativo) abre bajo ✕ y el nombre;
    /// arrastrado, sube hasta la orilla. Abajo siempre deja el lugar de los controles.
    public func portraitRect(in size: CGSize, center: Double, aspect: Double) -> CGRect {
        let height = portraitHeight(in: size, aspect: aspect)
        let lowest = portraitLowest(in: size, height: height)
        let y = center < 0 ? min(topClearance, lowest) : min(max(0, size.height * center - height / 2), portraitDragLowest(in: size, height: height))
        return CGRect(x: 0, y: y, width: size.width, height: height)
    }

    /// Lo más arriba y lo más abajo que puede ir el centro del video (parte del alto).
    public func portraitLimits(in size: CGSize, aspect: Double) -> ClosedRange<Double> {
        guard size.height > 0 else { return defaultCenter...defaultCenter }
        let height = portraitHeight(in: size, aspect: aspect)
        let lowest = portraitDragLowest(in: size, height: height)
        return Double((height / 2) / size.height)...Double((lowest + height / 2) / size.height)
    }

    /// El centro guardado, o (negativo: sin mover) el de donde abre. Arrastrar o mover con VoiceOver parte de aquí.
    public func resolvedCenter(_ stored: Double, in size: CGSize, aspect: Double) -> Double {
        if stored >= 0 || size.height <= 0 { return stored }
        return Double(portraitRect(in: size, center: -1, aspect: aspect).midY / size.height)
    }

    /// El panel de la derecha en horizontal: su ancho, pero nunca más de `panelShare` del total (en un SE o mini quedaba poco video).
    public func sidePanelWidth(in total: CGFloat) -> CGFloat { min(panelWidth, total * panelShare) }

    /// Vertical con un panel pegado abajo («Audio y subtítulos», que mide `panel` con su aire de abajo): el video justo arriba
    /// de él, a `gap`, sin hueco negro entre los dos (antes se quedaba arriba y, con el panel chico, sobraban ~200 pt de negro).
    /// Si el panel no deja lugar, el video sube hasta la orilla de arriba (y el panel se desplaza por dentro); nunca sale de
    /// la pantalla.
    public func portraitRect(abovePanel panel: CGFloat, gap: CGFloat, in size: CGSize, aspect: Double) -> CGRect {
        let height = portraitHeight(in: size, aspect: aspect)
        let y = min(max(0, size.height - panel - gap - height), max(0, size.height - height))
        return CGRect(x: 0, y: y, width: size.width, height: height)
    }

    /// Las orillas que no se tapan (el área segura de la ventana).
    public struct Insets: Sendable, Equatable {
        public var top: CGFloat, left: CGFloat, bottom: CGFloat, right: CGFloat
        public init(top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0) {
            self.top = top; self.left = left; self.bottom = bottom; self.right = right
        }
    }

    /// Horizontal con el panel a la derecha: dónde va el panel y dónde el video.
    public struct SideDock: Sendable, Equatable {
        public let panel: CGRect
        public let video: CGRect
    }

    /// Horizontal con el panel: el panel a la derecha, de arriba abajo dentro del área segura (a `margin` de cada orilla), y
    /// el video en su proporción, centrado en lo que queda a la izquierda y a `margin` del panel. Los dos salen del mismo
    /// cálculo y del mismo tamaño (la pantalla entera): antes el panel medía su ancho sin el área segura, el video con ella,
    /// y el panel tapaba la orilla derecha del video y se cortaba abajo.
    public func sideDock(in size: CGSize, insets: Insets, margin: CGFloat, aspect: CGFloat) -> SideDock {
        let width = sidePanelWidth(in: size.width)
        let top = max(insets.top, margin), bottom = max(insets.bottom, margin)
        let panel = CGRect(x: size.width - max(insets.right, margin) - width, y: top, width: width, height: max(0, size.height - top - bottom))
        let left = max(insets.left, margin)
        let free = CGRect(x: left, y: 0, width: max(0, panel.minX - margin - left), height: size.height)
        let ratio = aspect.isFinite && aspect > 0 ? aspect : wideAspect
        let width2 = min(free.width, free.height * ratio)
        let height = width2 / ratio
        return SideDock(panel: panel, video: CGRect(x: free.midX - width2 / 2, y: free.midY - height / 2, width: width2, height: height))
    }
}

/// PO-B (6 dic 2026), dónde va el aviso del ×2: una sola regla en todas las pantallas y posturas (iPhone, Duo cerrado y abierto,
/// iPad, Mac; de pie y acostado; con o sin controles; con «Recortar»). Centrado a lo ancho de la parte del video que se ve y con
/// su borde de arriba a `inset` del borde de arriba de esa parte. Si ahí tocaría un botón de la hilera de arriba (✕, subtítulos,
/// «⋯», se vea o no la hilera), baja justo debajo de ella, a `belowRow`. Nunca se sale de la parte visible del video.
/// Antes cada postura tenía su cálculo y en el Duo abierto de pie quedaba arriba, lejos de la imagen (Fernando, 6 dic 2026).
/// X2-D (Fernando, 15 dic 2026: «vamos con tus sugerencias»): de pie, si bajo el video hay negro donde cabe, va ahí, fuera de
/// la imagen, centrado bajo el video y con su borde de arriba a `gap` de la orilla de abajo del video (donde va la agarradera).
/// Cabe si deja `gap` de aire también con lo de abajo (`under`, de `under(…)`: el final de lo visible, o nil). Si no cabe
/// (video que llena la pantalla) o `under` es nil (acostado, controles, panel, «Saltar intro») va adentro como antes.
public enum SpeedPillPlacement {
    /// X2-D: de pie, hasta dónde llega el negro bajo el video para el aviso (`under` de `frame`); nil, adentro. Revisión final
    /// (15 dic 2026): con el panel abierto (no fijo) va adentro, porque bajo el video el panel lo tapaba y el ×2 corría sin aviso;
    /// con los controles, o con «Saltar intro» o «Siguiente episodio» solos bajo el video, también (sin depender de una medida
    /// vieja del nombre, que daba dos fundidos seguidos); con el dedo puesto se queda donde estaba al poner el dedo (`held`),
    /// porque cambiar de lugar rehace el aviso: repetía el «1×→2×» y el líquido se volvía a llenar.
    /// Acostado (y el Duo abierto, que es acostado) siempre nil.
    public static func under(portrait: Bool, panelOpen: Bool, controls: Bool, floatsBelow: Bool, held: Bool?,
                             visibleMaxY: CGFloat) -> CGFloat? {
        guard portrait, !panelOpen else { return nil }
        if let held { return held ? visibleMaxY : nil }
        return controls || floatsBelow ? nil : visibleMaxY
    }

    /// - Parameters:
    ///   - video: el recuadro del video (puede ser más grande que la pantalla con el zoom).
    ///   - visible: lo que se ve de la pantalla sin la isla ni el indicador de inicio (el área segura), en las mismas coordenadas.
    ///   - pill: lo que mide el aviso.
    ///   - buttons: los botones de la hilera de arriba, en las mismas coordenadas (vacío si no se han medido).
    ///   - under: de pie, dónde empieza lo que va bajo el video; nil acostado (ahí nunca va fuera).
    ///   - gap: el aire entre el aviso y el video, y entre el aviso y lo de abajo, cuando va fuera.
    public static func frame(video: CGRect, visible: CGRect, pill: CGSize, buttons: [CGRect], inset: CGFloat, belowRow: CGFloat,
                             under: CGFloat? = nil, gap: CGFloat = 0) -> CGRect {
        let shown = video.intersection(visible).isNull ? visible : video.intersection(visible)
        if let under, video.maxY < visible.maxY, video.maxY + gap + pill.height + gap <= min(under, visible.maxY) {
            return CGRect(x: shown.midX - pill.width / 2, y: video.maxY + gap, width: pill.width, height: pill.height)
        }
        var frame = CGRect(x: shown.midX - pill.width / 2, y: shown.minY + inset, width: pill.width, height: pill.height)
        let hit = buttons.filter { !$0.isEmpty && $0.intersects(frame) }
        if let bottom = hit.map(\.maxY).max() { frame.origin.y = bottom + belowRow }
        return frame
    }
}

public extension PlayerLayout {
    /// ¿El reproductor está acostado? Con alto compacto, sí. En un teléfono (o con ancho regular, como el iPad), lo dice la forma
    /// de la ventana: más ancha que alta. La pantalla de afuera del Duo acostada (562 × 466) no tiene alto compacto ni ancho
    /// regular, y sin esto el video no llenaba la pantalla ni se podía pellizcar (8 dic 2026).
    static func isLandscape(verticalCompact: Bool, horizontalRegular: Bool, phone: Bool, window: CGSize) -> Bool {
        verticalCompact || ((horizontalRegular || phone) && window.width > window.height)
    }
}
