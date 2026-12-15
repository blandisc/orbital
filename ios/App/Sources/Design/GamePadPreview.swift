import SwiftUI

/// La vista previa del control de Ajustes › Juegos › Ajustes para jugar: un iPhone acostado con una imagen de juego al fondo y
/// el control de vidrio de Orbital encima, como se ve jugando (4 dic 2026). Acostado es donde cuenta «Qué tanto se ven»: de
/// pie los botones van sobre el cuerpo de la consola, enteros (JC-B, 15 dic 2026). Sigue ese ajuste en vivo, se desvanece si
/// los botones están apagados («Con el mando, sin botones») y, si vibra, tocar un botón se hunde y da un toquecito. Los
/// botones son los de la piel (JC-A): una sombra suave abajo, la cruceta de una sola pieza sin flechas y Start redondo con su
/// nombre abajo. Es un solo elemento para VoiceOver.
struct DSGamePadPreview: View {
    /// «Qué tanto se ven» (`AjustesDeJuego.opacidad`).
    let opacity: Double
    /// «Botones en pantalla».
    let visible: Bool
    /// «Vibrar al tocarlos».
    let vibrates: Bool

    @State private var taps = 0
    @State private var pressed: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { box in
            let scale = box.size.width / DS.Games.previewRefWidth * DS.Games.previewPadShare
            ZStack {
                scene
                pad(scale)
                    .padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s2)
                    .opacity(visible ? opacity : 0)
                    .allowsHitTesting(visible)
                if !visible {
                    Text("Con el mando, sin botones").recipe(.label, color: DS.text)
                        .padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s2)
                        .background(DS.scrim, in: .capsule).transition(.opacity)
                }
            }
            .frame(width: box.size.width, height: box.size.height)
            .clipShape(.rect(cornerRadius: DS.Radius.xl, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous).strokeBorder(DS.textMuted, lineWidth: DS.Stroke.selected) }
        }
        .aspectRatio(DS.Games.previewAspect, contentMode: .fit)
        .animation(DS.Motion.base(reduceMotion), value: visible)
        .dsFeedback(.impact(flexibility: .soft), trigger: taps)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Vista previa del control"))
        .accessibilityValue(visible ? Text("Botones al \(Int((opacity * 100).rounded())) por ciento") : Text("Sin botones"))
        .accessibilityIdentifier("pad-preview")
    }

    /// Un cielo, un sol y dos lomas: una escena de juego sin red ni imagen que cargar.
    private var scene: some View {
        GeometryReader { box in
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [DS.orbitalBlue, DS.bg], startPoint: .top, endPoint: .bottom)
                Circle().fill(DS.paper.opacity(DS.Opacity.faint)).frame(width: box.size.height * 0.28)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(box.size.height * 0.16)
                Ellipse().fill(DS.fillStrong).frame(width: box.size.width * 0.9, height: box.size.height * 0.5).offset(x: -box.size.width * 0.2, y: box.size.height * 0.2)
                Ellipse().fill(DS.fill).frame(width: box.size.width * 0.8, height: box.size.height * 0.4).offset(x: box.size.width * 0.3, y: box.size.height * 0.2)
            }
        }
    }

    // MARK: El control, a escala

    private func pad(_ s: CGFloat) -> some View {
        HStack(alignment: .center) {
            VStack(spacing: DS.Space.s1) {
                HStack(spacing: DS.Space.s1) { shoulder("LT", s); shoulder("LB", s) }
                stick("LS", s)
                dpad(s)
                pill("Orbital", s, verbatim: true)
            }
            Spacer(minLength: 0)
            VStack(spacing: DS.Space.s1) {
                HStack(spacing: DS.Space.s1) { shoulder("RB", s); shoulder("RT", s) }
                faces(s)
                stick("RS", s)
                round("Start", s)
            }
        }
    }

    private func shoulder(_ name: String, _ s: CGFloat) -> some View {
        key(name, in: .rect(cornerRadius: DS.Radius.sm, style: .continuous), width: DS.Games.padShoulder.width * s, height: DS.Games.padShoulder.height * s) {
            Text(verbatim: name).recipe(.caption, color: DS.text).minimumScaleFactor(DS.Games.previewMinText).lineLimit(1)
        }
    }

    private func pill(_ name: String, _ s: CGFloat, verbatim: Bool) -> some View {
        key(name, in: .capsule, width: DS.Games.previewPill.width * s, height: DS.Games.previewPill.height * s) {
            Text(verbatim: name).recipe(.caption, color: DS.text).minimumScaleFactor(DS.Games.previewMinText).lineLimit(1)
        }
    }

    private func stick(_ name: String, _ s: CGFloat) -> some View {
        key(name, in: Circle(), width: DS.Games.padStick * s, height: DS.Games.padStick * s) {
            Circle().fill(DS.fillStrong).padding(DS.Games.padStick * s * 0.25)
        }
    }

    /// La cruceta: una sola pieza de vidrio en cruz con el centro hundido, sin flechas (como en la piel).
    private func dpad(_ s: CGFloat) -> some View {
        let side = DS.Games.padDpad * s
        return key("dpad", in: PadCross(), width: side, height: side) {
            Circle().fill(DS.scrim).frame(width: side * PadCross.arm * 0.56)
        }
    }

    /// Start: un botón redondo y chico con su nombre abajo, como en la piel.
    private func round(_ name: String, _ s: CGFloat) -> some View {
        VStack(spacing: DS.Space.s1) {
            key(name, in: Circle(), width: DS.Games.previewPill.height * s, height: DS.Games.previewPill.height * s) { EmptyView() }
            Text(verbatim: name).recipe(.caption, color: DS.textMuted).minimumScaleFactor(DS.Games.previewMinText).lineLimit(1)
        }
    }

    private func faces(_ s: CGFloat) -> some View {
        let gap = DS.Games.padButton * s * (DS.Games.previewFaceSpread - 1)
        return VStack(spacing: gap) {
            face("Y", s)
            HStack(spacing: DS.Games.padButton * s + gap * 2) { face("X", s); face("B", s) }
            face("A", s)
        }
    }

    private func face(_ name: String, _ s: CGFloat) -> some View {
        key(name, in: Circle(), width: DS.Games.padButton * s, height: DS.Games.padButton * s) {
            Text(verbatim: name).recipe(.caption, color: DS.text)
        }
    }

    /// Una pieza de vidrio que se hunde mientras la tocas. Con «Vibrar al tocarlos» además da el toquecito al tocar.
    private func key<S: Shape, Label: View>(_ name: String, in shape: S, width: CGFloat, height: CGFloat, @ViewBuilder label: () -> Label) -> some View {
        GlassEffectContainer(spacing: 0) { label().frame(width: width, height: height).glassEffect(.regular, in: shape) }   // sin fundirse con el de al lado
            .shadow(DS.Elevation.low)   // el relieve de la piel: sale de la consola
            .scaleEffect(pressed == name ? DS.Games.previewPressed : 1)
            .animation(DS.Motion.base(reduceMotion), value: pressed)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if pressed != name { pressed = name; if vibrates { taps += 1 } } }
                .onEnded { _ in pressed = nil })
    }
}

/// La cruz de la cruceta: dos brazos de `arm` del lado, con las puntas redondeadas.
private struct PadCross: Shape {
    static let arm: CGFloat = 0.34
    func path(in r: CGRect) -> Path {
        let b = min(r.width, r.height) * Self.arm, radius = b * 0.32
        var p = Path()
        p.addRoundedRect(in: CGRect(x: r.minX, y: r.midY - b / 2, width: r.width, height: b), cornerSize: CGSize(width: radius, height: radius))
        p.addRoundedRect(in: CGRect(x: r.midX - b / 2, y: r.minY, width: b, height: r.height), cornerSize: CGSize(width: radius, height: radius))
        return p
    }
}
