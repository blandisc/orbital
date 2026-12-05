import SwiftUI

/// La vista previa del control de Ajustes › Juegos › Ajustes para jugar: un iPhone acostado con una imagen de juego al fondo y
/// el control de vidrio de Orbital encima, como se ve jugando (4 dic 2026). Sigue «Qué tanto se ven» en vivo, se desvanece si
/// los botones están apagados («Con el mando, sin botones») y, si vibra, tocar un botón se hunde y da un toquecito. Es un solo
/// elemento para VoiceOver.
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
                pill("Start", s, verbatim: true)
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

    private func dpad(_ s: CGFloat) -> some View {
        let side = DS.Games.padDpad * s
        return key("dpad", in: Circle(), width: side, height: side) {
            Image(systemName: "plus").font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.text)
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
            .scaleEffect(pressed == name ? DS.Games.previewPressed : 1)
            .animation(DS.Motion.base(reduceMotion), value: pressed)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if pressed != name { pressed = name; if vibrates { taps += 1 } } }
                .onEnded { _ in pressed = nil })
    }
}
