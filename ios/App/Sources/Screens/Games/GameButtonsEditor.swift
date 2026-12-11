import OrbitalCore
import UIKit
import OrbitalPiel
import SwiftUI

/// JC2-A (Fernando, 10 dic 2026): «Acomodar botones», desde la pausa. Tocas un botón, lo arrastras a donde te quede la
/// mano y con «Tamaño» lo agrandas o achicas; vale para todos los juegos de esta consola, en la postura en la que estás
/// (de pie o acostado). Al guardar, la piel se vuelve a dibujar con el mismo vidrio, así lo que ves y lo que tocas nunca
/// se separan. Si un botón queda encima de otro, fuera o tapando el juego, lo dice y no guarda.
struct GameButtonsEditor: View {
    let model: InsideSkinsModel
    let landscape: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var original: PielAcomodada.Postura?
    @State private var postura: PielAcomodada.Postura?
    @State private var selected: Int?
    @State private var dragStart: CGRect?
    @State private var problem: LocalizedStringResource?
    @State private var saving = false

    var body: some View {
        NavigationStack {
            VStack(spacing: DS.Space.s4) {
                if let postura {
                    canvas(postura)
                    controls(postura)
                } else if let problem {
                    DSEmptyState(symbol: "gamecontroller", title: Text("No se puede acomodar"), message: Text(problem))
                } else {
                    DSLoadingState().frame(maxHeight: .infinity)
                }
            }
            .padding(DS.Space.gutter)
            .background(DS.video.ignoresSafeArea())
            .dsNavigationTitle("Acomodar botones").navigationBarTitleDisplayMode(.inline)   // hoja con botón de salir: al centro
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Dejarlos como están") { dismiss() } }   // SB-1: dice lo que protege
                ToolbarItem(placement: .confirmationAction) {
                    if saving { DSSpinner().accessibilityLabel(Text("Guardando")) } else {   // se ve mientras redibuja la piel
                        Button("Guardar") { save() }.disabled(postura == nil || postura == original || live != nil)
                            .accessibilityIdentifier("buttons-save")
                    }
                }
            }
        }
        .task { load() }
    }

    /// Lo que está mal ahora mismo (se ve mientras acomodas, antes de guardar).
    private var live: PielAcomodada.Falla? { postura.flatMap(PielAcomodada.problema) }

    /// La pantalla que usa el juego en este iPhone: de orilla a orilla con barra de inicio, «standard» con botón (el SE). Antes
    /// siempre se editaba la de orilla a orilla y en el SE lo guardado no cambiaba nada en el juego (11 dic 2026).
    static var pantalla: String {
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        return (window?.safeAreaInsets.bottom ?? 0) > 0 ? "edgeToEdge" : "standard"
    }

    private func load() {
        guard let source = model.arrangeSource else { problem = "No encontré la piel de esta consola"; return }
        do {
            let info = try PielAcomodada.info(de: source)
            let p = try PielAcomodada.postura(info, pantalla: Self.pantalla, orientacion: landscape ? "landscape" : "portrait")
            original = p; postura = p
        } catch { problem = "Esta piel no trae acomodo para esta postura" }
    }

    // MARK: El lienzo

    private func canvas(_ p: PielAcomodada.Postura) -> some View {
        GeometryReader { box in
            let scale = min(box.size.width / p.tamano.width, box.size.height / p.tamano.height)
            let size = CGSize(width: p.tamano.width * scale, height: p.tamano.height * scale)
            ZStack(alignment: .topLeading) {
                Color.clear.dsCard(.card, fill: DS.surface)
                ForEach(p.juego, id: \.debugDescription) { r in
                    RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous).fill(DS.fill)
                        .overlay(Text("Juego").recipe(.caption, color: DS.textMuted))
                        .frame(width: r.width * scale, height: r.height * scale)
                        .offset(x: r.minX * scale, y: r.minY * scale)
                        .accessibilityHidden(true)
                }
                if let f = p.fijo {
                    Capsule().strokeBorder(DS.hairline, style: StrokeStyle(lineWidth: DS.Size.hairline, dash: [4, 3]))
                        .overlay(Text(verbatim: "Orbital").recipe(.caption, color: DS.textMuted).minimumScaleFactor(DS.Games.editorTextShrink).lineLimit(1))
                        .frame(width: f.width * scale, height: f.height * scale)
                        .offset(x: f.minX * scale, y: f.minY * scale)
                        .accessibilityHidden(true)
                }
                ForEach(p.botones) { b in button(b, scale: scale) }
            }
            .frame(width: size.width, height: size.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { selected = nil }
        }
    }

    private func button(_ b: PielAcomodada.Boton, scale: CGFloat) -> some View {
        let on = selected == b.id
        let wrong = live.map { bad($0, b.nombre) } ?? false
        let shape = RoundedRectangle(cornerRadius: b.nombre == "Cruz" ? DS.Radius.md : min(b.marco.width, b.marco.height) * scale / 2, style: .continuous)
        return shape.fill(on ? DS.accent.opacity(DesignTokens.Opacity.track) : DS.fillStrong)
            .overlay(shape.strokeBorder(wrong ? DS.danger : on ? DS.accent : DS.hairline, lineWidth: on || wrong ? DS.Size.focusRing : DS.Size.hairline))
            .overlay(Text(verbatim: b.nombre).recipe(.label, color: DS.text).minimumScaleFactor(DS.Games.editorTextShrink).lineLimit(1).padding(DS.Space.s1))
            .frame(width: b.marco.width * scale, height: b.marco.height * scale)
            // Start, Select, L y R miden menos de un dedo en el lienzo: el área para agarrarlos llega a 44 pt sin cambiar el dibujo.
            .contentShape(Rectangle().inset(by: -max(0, (DesignTokens.Size.touchTarget - min(b.marco.width, b.marco.height) * scale) / 2)))
            .offset(x: b.marco.minX * scale, y: b.marco.minY * scale)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    if dragStart == nil { dragStart = b.marco; selected = b.id }
                    guard let start = dragStart else { return }
                    update(b.id) { $0.origin = CGPoint(x: start.minX + g.translation.width / scale, y: start.minY + g.translation.height / scale) }
                }
                .onEnded { _ in dragStart = nil })
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: b.nombre))
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { selected = b.id }
            .accessibilityIdentifier("buttons-\(b.nombre)")
    }

    private func bad(_ falla: PielAcomodada.Falla, _ nombre: String) -> Bool {
        switch falla {
        case .fuera(let n), .sobreJuego(let n): n == nombre
        case .encima(let ns): ns.hasPrefix(nombre + " y") || ns.hasSuffix("y " + nombre)
        default: false
        }
    }

    private func update(_ id: Int, _ change: (inout CGRect) -> Void) {
        guard var p = postura, let n = p.botones.firstIndex(where: { $0.id == id }) else { return }
        change(&p.botones[n].marco)
        postura = p
    }

    // MARK: Abajo

    @ViewBuilder private func controls(_ p: PielAcomodada.Postura) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if let live { Label { Text(InsideSkinsModel.text(live)) } icon: { Image(systemName: "exclamationmark.triangle.fill") }.recipe(.label, color: DS.danger) }
            else if let problem { Text(problem).recipe(.label, color: DS.danger) }
            if let id = selected, let b = p.botones.first(where: { $0.id == id }), let o = original?.botones.first(where: { $0.id == id }) {
                HStack(spacing: DS.Space.s2) {
                    Text("Tamaño").recipe(.label, color: DS.textMuted)
                    Slider(value: Binding(get: { b.marco.width / o.marco.width }, set: { k in
                        update(id) { r in
                            let c = CGPoint(x: r.midX, y: r.midY), w = o.marco.width * k, h = o.marco.height * k
                            r = CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
                        }
                    }), in: DS.Games.editorScale)
                    .tint(DS.accent)
                    .accessibilityLabel(Text("Tamaño de \(b.nombre)"))
                    .accessibilityIdentifier("buttons-size")
                }
            } else {
                Text("Toca un botón y arrástralo. Vale para todos los juegos de esta consola, \(landscape ? Text("acostado") : Text("de pie")).")
                    .recipe(.label, color: DS.textMuted)
            }
            HStack {
                Button("Como venía") { postura = original; selected = nil }.disabled(postura == original)
                Spacer()
                if model.hasArranged {
                    Button("Volver a los de Orbital", role: .destructive) { model.resetArranged(); dismiss() }
                        .accessibilityIdentifier("buttons-reset")
                }
            }
            .font(DS.TextRecipe.label.font).tint(DS.accent)
        }
        .animation(DS.Motion.base(reduceMotion), value: selected)
    }

    private func save() {
        guard let postura else { return }
        saving = true
        Task {
            problem = await model.saveArranged(postura)
            saving = false
            if problem == nil { dismiss() }
        }
    }
}
