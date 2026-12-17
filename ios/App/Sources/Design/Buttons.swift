import SwiftUI
import UIKit
import CoreImage
import OrbitalCore
import OrbitalModels

// Las piezas del catálogo de Orbital para iPhone. Una pantalla se arma con estas; si falta una, se agrega aquí.
// Equivalencias con la TV: Chip, Badge, Progress, SectionHead, Card (PosterCard), FeatureTile (HeroCard), Mosaic (`Design/Mosaic.swift` ↔ `foryou-mosaic`), Button, Sheet.


/// Botones del catálogo: sobre arte, de ícono, el menú «Más» y el botón que pide confirmar.
extension View {
    /// El tamaño de un control. Toda la app lo pide así (nunca `.controlSize` directo): en la Mac sube un tamaño
    /// (`DS.Mac.control`), en iPhone y iPad es el mismo. `DesignRulesTests` lo cuida.
    func dsControlSize(_ size: ControlSize) -> some View { controlSize(DS.Mac.control(size)) }

    /// El botón principal (A3 · BP-A, Fernando, 7 dic 2026): una sola receta en toda la app, claro y sólido (`DS.primary`,
    /// el papel casi blanco) con la letra oscura (`DS.onPrimary`), en cápsula: «Ver», «Jugar», «Reproducir», «Listo». Nunca toma
    /// el color del arte (la TV lo prohíbe: el tono pálido del arte dejaba el botón deslavado y distinto en cada título). Antes
    /// había cuatro (vidrio, vidrio chico, sólido negro y el del arte). `size` lo pone igual que `dsControlSize`; `shape`, para
    /// el ▶ redondo de una fila de íconos o el botón partido de la ficha. `DesignRulesTests · testThereIsOnePrimaryButton` lo cuida.
    func dsPrimaryButton(size: ControlSize? = nil, shape: ButtonBorderShape = .capsule) -> some View {
        modifier(PrimaryButton(size: size, shape: shape))
    }

    /// El botón secundario: con borde, en cápsula y del color del texto (Corregir, Más recientes, Desde el principio). Uno solo
    /// en toda la app; el tamaño lo pone `controlSize`.
    func dsSecondaryButton() -> some View {
        buttonStyle(.bordered).buttonBorderShape(.capsule).tint(DS.text)
    }

    /// El botón de vidrio sin tinte (Reintentar, Conectar, una acción junto a un aviso): el secundario sobre arte o sobre una
    /// superficie de vidrio. Antes cada pantalla escribía `.buttonStyle(.glass)`. La letra, del color del texto: en la Mac el
    /// vidrio la ponía oscura sobre el fondo oscuro y «Conectar OneDrive» o «Buscar qué ver» casi no se veían (22 nov 2026).
    func dsGlassButton() -> some View { buttonStyle(.glass).foregroundStyle(DS.text) }

    /// Los botones dentro de un aviso pintado en el papel sólido (`DS.solidPrimary`: «¿Van a tiempo los subtítulos?»): el
    /// principal, lleno del color de la letra del aviso; el otro, con su relleno tenue. En cápsula y a tamaño de dedo. Antes
    /// cada aviso los pintaba a mano (D9).
    func dsOnSolidButton(primary: Bool) -> some View { modifier(OnSolidButton(primary: primary)) }
}

private struct OnSolidButton: ViewModifier {
    let primary: Bool
    func body(content: Content) -> some View {
        Group {
            if primary { content.buttonStyle(.borderedProminent).tint(DS.onSolidPrimary).foregroundStyle(DS.solidPrimary) }
            else { content.buttonStyle(.bordered).tint(DS.onSolidPrimary) }
        }
        .buttonBorderShape(.capsule).dsControlSize(.large)
    }
}

/// Botones sólidos (sin vidrio) donde el vidrio no se lleva bien (lo que se gira o se deforma en 3D).
private struct SolidButtonsKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var solidButtons: Bool {
        get { self[SolidButtonsKey.self] }
        set { self[SolidButtonsKey.self] = newValue }
    }
}

/// La única receta del botón principal (ver `dsPrimaryButton`). Sólido siempre: el vidrio dejaba pasar el arte y el botón se
/// veía deslavado.
private struct PrimaryButton: ViewModifier {
    let size: ControlSize?
    let shape: ButtonBorderShape
    /// En la Mac, con la ventana atrás, el sistema apaga el relleno a gris oscuro y la letra oscura casi desaparecía («Ver»,
    /// «Empezar»; 10 dic 2026): atrás, la letra va del color del texto, tenue como en la Mac pero legible.
    @Environment(\.appearsActive) private var active
    func body(content: Content) -> some View {
        let letter = ThisDevice.isMac && !active ? DS.text : DS.onPrimary
        let look = content.buttonStyle(.borderedProminent).buttonBorderShape(shape).tint(DS.primary).foregroundStyle(letter)
        if let size { look.dsControlSize(size) } else { look }
    }
}

/// El botón de ícono secundario: de vidrio; sólido donde el vidrio no se lleva bien (`solidButtons`).
private struct IconButtonLook: ViewModifier {
    @Environment(\.solidButtons) private var solid
    func body(content: Content) -> some View {
        if solid { content.buttonStyle(.bordered).tint(DS.paper) } else { content.buttonStyle(.glass) }
    }
}

extension View {
    func dsIconButtonLook() -> some View { modifier(IconButtonLook()) }
}

/// «Más»: el mismo menú en toda la app, un círculo con «…» (vidrio; sólido donde el vidrio no se lleva bien). Antes había cuatro
/// (con texto, borde, otro ícono…).
struct DSMoreMenu<Content: View>: View {
    /// TC-B: en una fila de teclas del control, «Más» es otra tecla (la misma `ActionTileLabel` de las teclas), no un círculo.
    var key = false
    /// Entre las tarjetas de acción de una ficha (la de un juego, 4 dic 2026): otra tarjeta, no un círculo.
    var tile = false
    var selector = false
    @ViewBuilder var content: Content

    var body: some View {
        if key || tile {
            Menu { content } label: { ActionTileLabel(style: key ? .key : .title, title: Text("Más"), symbol: "ellipsis") }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Más"))
        } else if selector {
            Menu { content } label: {
                Image(systemName: "ellipsis").font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.text)
                    .frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: Circle())
            .macPillBase(Circle())
            .accessibilityLabel(Text("Más"))
        } else {
            // Marco fijo: «···» es un símbolo bajito y su círculo salía más chico que el ♥ o ⇄ de al lado (pulido de Juegos,
            // 1 dic 2026). Sus vecinos de renglón van con `steady: true` (`testRoundButtonsInARowMatch`).
            Menu { content } label: { Image(systemName: "ellipsis").frame(width: DS.IconButton.steadyGlyph, height: DS.IconButton.steadyGlyph) }
                .dsIconButtonLook().buttonBorderShape(.circle).dsControlSize(.large)
                .accessibilityLabel(Text("Más"))
        }
    }
}

/// Un botón redondo con un ícono (más, descargar, cerrar): el botón nativo con vidrio de iOS 26. El único círculo de vidrio
/// de la app (D7): cerrar una hoja, el ✕ y el ♥ del mazo, una flecha. Tres tamaños: `small` (junto a un texto chico),
/// `regular` (cerrar una hoja) y `large` (lo de siempre); el ícono crece con él. Los tres responden en 44 × 44 pt.
struct DSIconButton: View {
    enum Size {
        case small, regular, large
        /// SZ1 (23 nov 2026): junto al título de una sección (calendario, Canales), el círculo de 44 de los selectores, del
        /// mismo vidrio y tamaño que la pastilla de tipo (el nativo `large` salía de 57 y `regular` se veía chico).
        case selector
        var control: ControlSize { switch self { case .small: .small; case .regular: .regular; case .large, .selector: .large } }
        /// El lado de un dibujo del catálogo en este tamaño (`asset:`).
        var assetGlyph: CGFloat { switch self { case .small: DS.IconButton.assetSmall; case .regular, .selector: DS.IconButton.assetRegular; case .large: DS.IconButton.assetLarge } }
    }
    let symbol: String
    let label: LocalizedStringKey
    var prominent = false
    var size: Size = .large
    /// Marco fijo: el símbolo en una caja cuadrada (`DS.IconButton.steadyGlyph`), para que «−» y «+» (o ‹ ›) midan lo mismo.
    /// Lo llevan los pares que van juntos (los pasos de «Audio y subtítulos»); `DesignRulesTests+Subtitles` lo cuida.
    var steady = false
    /// Mantenerlo presionado repite la acción (los pasos de sincronía y tamaño).
    var repeats = false
    /// Lo que pidió aún no llega («Barajar»): la ruedita en lugar del ícono, en el mismo círculo.
    var busy = false
    /// Cada vez que cambia, el símbolo da un saltito (al barajar, al mandar una carta): dice «ya lo hice» sin palabras. Nunca
    /// con «Reducir movimiento».
    var kick = 0
    let action: () -> Void
    /// El color del ícono cuando dice un estado (la campana de «Llega pronto» se prende en turquesa: ya te avisamos).
    var tint: Color? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Un dibujo del catálogo en vez de un símbolo (la dona de «Un Simpson al azar»), con sus colores.
    var asset: String?

    init(symbol: String, label: LocalizedStringKey, prominent: Bool = false, size: Size = .large, steady: Bool = false, repeats: Bool = false,
         busy: Bool = false, kick: Int = 0, tint: Color? = nil, action: @escaping () -> Void) {
        self.tint = tint
        self.symbol = symbol; self.label = label; self.prominent = prominent; self.size = size
        self.steady = steady; self.repeats = repeats; self.busy = busy; self.kick = kick; self.action = action
    }

    init(asset: String, label: LocalizedStringKey, size: Size = .large, steady: Bool = false, action: @escaping () -> Void) {
        self.init(symbol: "", label: label, size: size, steady: steady, action: action)
        self.asset = asset
    }

    private var image: some View {
        // El dibujo del catálogo a la medida del botón, como crecería un símbolo: antes iba a sus 24 pt fijos y en el círculo se
        // veía chico y suelto (la dona de Canales, 22 nov 2026).
        Group {
            if let asset { Image(asset).renderingMode(.original).resizable().scaledToFit().frame(width: size.assetGlyph, height: size.assetGlyph) }
            else if let tint { Image(systemName: symbol).foregroundStyle(tint) }
            else { Image(systemName: symbol) }
        }
            .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? 0 : kick)
    }
    @ViewBuilder private var glyph: some View {
        if busy { DSSpinner(small: true).frame(width: DS.IconButton.steadyGlyph, height: DS.IconButton.steadyGlyph) }
        else if steady { image.frame(width: DS.IconButton.steadyGlyph, height: DS.IconButton.steadyGlyph) } else { image }
    }

    var body: some View {
        Group {
            if size == .selector {
                Button(action: action) { glyph.font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.text).frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget).contentShape(Circle()) }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: Circle())
                    .macPillBase(Circle())
            }
            else if prominent { Button(action: action) { glyph }.dsPrimaryButton() }
            else { Button(action: action) { glyph }.dsIconButtonLook() }
        }
        .buttonRepeatBehavior(repeats ? .enabled : .automatic)
        .buttonBorderShape(.circle).dsControlSize(size.control)
        .accessibilityLabel(Text(label))
        // OI-1 (auditoría del 20 nov 2026): todo tamaño se atina con el dedo. El círculo se dibuja igual (chico o mediano), pero
        // la pieza ocupa y responde en 44 × 44: el aire alrededor también es el botón, y como es su lugar en el acomodo, nunca
        // se encima con el control de al lado. `DesignRulesTests+TouchTarget` lo cuida.
        .frame(minWidth: DS.Size.touchTarget, minHeight: DS.Size.touchTarget)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }
}

/// Un botón de ícono que pide confirmación: el primer toque lo abre en una cápsula que dice qué hará («¿Ver en la TV?»),
/// el segundo lo hace; si no lo tocas otra vez, se cierra solo.
struct ConfirmIconButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// En una portada (`HeroActions`, en grande) mide lo que «Ver» junto a ella; en lo demás, 44.
    @Environment(\.controlSize) private var controlSize
    let symbol: String
    let prompt: LocalizedStringKey
    let label: LocalizedStringKey
    let action: () -> Void
    @State private var asking = false
    private var side: CGFloat { controlSize >= .large ? DS.IconButton.largeHeight : DS.Size.touchTarget }

    var body: some View {
        Button {
            if asking { asking = false; action() } else { withAnimation(DS.Motion.base(reduceMotion)) { asking = true } }
        } label: {
            HStack(spacing: DS.Space.s2) {
                Image(systemName: symbol)
                if asking { Text(prompt).lineLimit(1).fixedSize().transition(.opacity.combined(with: .move(edge: .leading))) }
            }
            .font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.text)
            .padding(.horizontal, asking ? DS.Space.s4 : 0)
            .frame(minWidth: side, minHeight: side)   // SZ1: 44, como los demás selectores; en grande, como sus vecinos
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Capsule())
        .macPillBase(Capsule())
        .accessibilityLabel(Text(label))
        .accessibilityHint(asking ? Text("Toca otra vez para confirmar") : Text(prompt))
        .dsFeedback(.selection, trigger: asking)
        .task(id: asking) {
            guard asking else { return }
            guard (await Task.nap(nanoseconds: DS.Timing.confirm)) != nil else { return }
            withAnimation(DS.Motion.base(reduceMotion)) { asking = false }
        }
    }
}

/// Todo interruptor de la app (Fernando, 2 nov 2026, J3): prendido en el turquesa de la marca (`DS.switchOn`), apagado en el
/// gris del sistema. Se pone una vez arriba (`OrbitalApp`) y llega a todas las pantallas y hojas: así ningún interruptor
/// hereda el tinte de la app (casi blanco, con la bolita blanca no se notaba si estaba prendido) ni trae un verde suelto.
/// `Toggle(configuration)` respeta el estilo de su lugar (en un menú sigue siendo palomita; `.button` sigue siendo botón).
struct DSSwitchStyle: ToggleStyle {   // ds-exception: no dibuja nada propio, es el interruptor nativo con el tinte de la marca
    // `.switch` dicho: en la app de Mac de verdad (idioma Mac) el de siempre es una casilla a la izquierda (9 dic 2026).
    func makeBody(configuration: Configuration) -> some View { Toggle(configuration).toggleStyle(.switch).tint(DS.switchOn) }
}

extension ToggleStyle where Self == DSSwitchStyle {
    static var orbital: DSSwitchStyle { DSSwitchStyle() }
}

/// Un interruptor con nombre corto y, si hace falta, su explicación abajo en gris (Fernando, 2 nov 2026, J2: «Bajar el
/// siguiente episodio» y abajo «Cuando acabas de ver uno», en vez de un nombre largo que se parte en dos renglones). El ícono,
/// opcional, como en los renglones de Ajustes.
struct DSToggleRow: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    var symbol: String?
    /// El color del ícono, como `SettingsRow`: en un grupo con renglones de ícono, el interruptor lleva el suyo y queda alineado.
    var tint: Color?
    @Binding var isOn: Bool

    init(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, symbol: String? = nil, tint: Color? = nil, isOn: Binding<Bool>) {
        self.title = title; self.detail = detail; self.symbol = symbol; self.tint = tint; _isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            // Con `tint`, el ícono en su columna y color (como `SettingsRow`); sin él, el del sistema.
            if let symbol, tint == nil { Label { DSRowLabel(title: Text(title), detail: detail.map { Text($0) }) } icon: { Image(systemName: symbol) } }
            else { DSRowLabel(title: Text(title), detail: detail.map { Text($0) }, symbol: symbol, tint: tint ?? DS.textMuted) }
        }
    }
}

/// El «+» de crear algo nuevo, igual en toda la app (Fernando, 22 nov 2026: «que el elemento de más agregar sea el mismo en
/// todos lados»): un círculo con el + en turquesa y su nombre debajo, sin caja detrás, centrado en el alto que le den. Lo usan
/// «Añadir canal» y «Nueva lista»; `DesignRulesTests+Speed` cuida que nadie dibuje otro círculo de +.
struct DSAddTile: View {
    let label: LocalizedStringKey
    /// Sin internet (o sin poder crear): apagado y dice por qué.
    var note: LocalizedStringKey?
    var enabled = true

    var body: some View {
        VStack(spacing: DS.Space.s2) {
            Image(systemName: "plus").font(DS.TextRecipe.section.font).foregroundStyle(enabled ? DS.brandMoon : DS.textMuted)
                .frame(width: DS.AddTile.circle, height: DS.AddTile.circle)
                .background(DS.fill, in: Circle())   // el turquesa es voz: solo el +, nunca el fondo ni la orilla
            Text(label).recipe(.labelLarge, color: DS.textMuted).lineLimit(1)
            if let note { Text(note).recipe(.footnote, color: DS.textMuted).lineLimit(2).multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .pointerHover(.lift)
        .accessibilityElement(children: .combine)
    }
}
