import SwiftUI
import OrbitalCore
import OrbitalModels

/// Una lección de Aprende a tu ritmo (AF1-B · AF3-B, Fernando, 19 nov 2026; prototipo en
/// docs/producto/aprende-a-fondo-2026-11-19/prototipo/). Arriba, el arco de la guía con la luna en tu pantalla, «Atrás» y
/// «Cerrar»; en medio, la escena grande con pósters de verdad; abajo, de qué lección es (en turquesa), el titular y dos
/// líneas, que llegan justo después de que la escena arranca. Nada avanza solo: «Siguiente», o deslizar. La última pantalla
/// es «Pruébalo»: la escena se toca de verdad, de práctica (nada se pide, se manda ni se guarda) y, al lograrlo, «¡Eso es!»
/// con un toque en la mano. Al final, el botón a la función de verdad («Conectar mi nube») si aún no la tienes, y «Listo».
/// Desde un «?» (AF2-B) empieza en la pantalla que contesta tu duda y «Cerrar» te regresa adonde estabas.
struct LessonView: View {
    let lesson: Lesson
    var startAt = 0
    /// Ya tienes lo que ofrece el botón del final (tu nube conectada, Trakt, tu TV): entonces solo «Listo».
    var connected = false
    let finish: (_ seen: Bool) -> Void
    let act: (LearnStory.Destination) -> Void
    @State private var step = 0
    @State private var forward = true
    @State private var start = Date()
    @State private var art = LessonArt()
    @State private var tried = false
    @State private var shown = false
    /// Lo que se ve entre la barra de arriba y los botones, y lo que mide el texto: con eso la escena se achica en pantallas
    /// bajas (el SE, el Duo cerrado) para que el texto no quede debajo de los botones (27 nov 2026).
    @State private var room = CGFloat.infinity
    @State private var textHeight: CGFloat = 0
    @Environment(AppEnvironment.self) private var env
    @Environment(\.titleName) private var titleName
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var current: Lesson.Step { lesson.steps[min(step, lesson.steps.count - 1)] }
    private var last: Bool { step >= lesson.steps.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            top
            ScrollView {
                page.id(step)
                    // Entra de lado (hacia donde avanzas) y la que se va solo se apaga: un movimiento, no tres.
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: forward ? DS.Lesson.pageShift : -DS.Lesson.pageShift)),
                                            removal: .opacity))
                    .padding(.horizontal, split ? DS.Space.gutter : 0)   // las dos mitades, con el margen de la app
                    .frame(maxWidth: split ? .infinity : DS.Guide.readable)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height - $0.contentInsets.top }   // ya sin la barra de los botones
                action: { _, visible in room = visible }
        }
        .safeAreaBar(edge: .bottom) { buttons }
        .background(Backdrop())
        .tint(DS.accent)
        .contentShape(Rectangle())
        .gesture(current.practice ? nil : DragGesture(minimumDistance: DS.Space.s8).onEnded { g in
            guard abs(g.translation.width) > abs(g.translation.height) * 2 else { return }
            if g.translation.width < -DS.Space.s16 { next() } else if g.translation.width > DS.Space.s16 { back() }
        })
        .onKeyPress(.rightArrow) { next(); return .handled }
        .onKeyPress(.leftArrow) { back(); return .handled }
        .onKeyPress(.escape) { finish(false); return .handled }
        .dsFeedback(.success, trigger: tried)
        .accessibilityAction(.escape) { finish(false) }
        .onAppear { step = min(max(startAt, 0), lesson.steps.count - 1); restart() }
        .task {
            let name = titleName
            art = await LessonArt.load(env.services) { name($0, id: $1, kind: $2) }
            // La escena arranca cuando ya están los pósters (no se anima sobre cuadros vacíos); «Pruébalo» no se reinicia.
            if !current.practice { start = Date() }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("lesson-\(lesson.id)")
    }

    private var top: some View {
        // Acostado en el Duo, los pasos sobre la escena (mitad izquierda) y «Cerrar» en la derecha: la línea de los pasos cruzaba
        // el pliegue con uno de sus puntos encima (30 nov 2026).
        Group {
            if split {
                FoldHalves(splits: true, system: true) { steps } trailing: { HStack { Spacer(minLength: 0); close } }
            } else {
                HStack(spacing: DS.Space.s4) { steps; close }
            }
        }
        .padding(.horizontal, split ? DS.Space.gutter : DS.Space.s6).padding(.top, DS.Space.s2)
        .frame(maxWidth: split ? nil : DS.Guide.readable).frame(maxWidth: .infinity)
    }

    private var steps: some View {
        HStack(spacing: DS.Space.s4) {
            DSIconButton(symbol: "chevron.backward", label: "Atrás", size: .regular, action: back)
                .opacity(step > 0 ? 1 : 0).disabled(step == 0)
                .accessibilityHidden(step == 0)
                .accessibilityIdentifier("lesson-back")
            GuideSteps(current: step, total: lesson.steps.count)
        }
    }

    private var close: some View {
        Button { finish(false) } label: { Text("Cerrar") }
            .buttonStyle(.borderless).foregroundStyle(DS.textMuted).frame(minHeight: DS.Size.touchTarget)
            .accessibilityIdentifier("lesson-close")
    }

    /// El Duo abierto y acostado: la escena en la mitad izquierda y el texto y los botones en la derecha; nada cruza el pliegue
    /// (revisión de producto, 30 nov 2026: el texto centrado y «Ver el siguiente paso» caían encima).
    private var split: Bool { DS.Fold.splits && !typeSize.isAccessibilitySize }

    private var page: some View {
        FoldHalves(splits: split, stacked: DS.Space.s6) {
            LessonScene(id: current.scene, art: art, start: start) { tried = true }
                .frame(maxWidth: DS.Lesson.sceneMax, maxHeight: split ? room : sceneRoom)
                .opacity(room.isFinite && textHeight > 0 ? 1 : 0)   // hasta medir: sin un primer cuadro grande que luego se achica
                .frame(maxWidth: .infinity)
        } trailing: {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                eyebrow.id(tried).opacity(shown ? 1 : 0).offset(y: shown ? 0 : DS.Lesson.textRise)
                    .animation(DS.Motion.enter(reduceMotion)?.delay(DS.Lesson.textAt), value: shown)
                Text(current.title, cloud: art.cloud, locale: locale)   // no-es-título: el titular de la pantalla de la lección
                    .recipe(.display, color: DS.text).fixedSize(horizontal: false, vertical: true)
                    .opacity(shown ? 1 : 0).offset(y: shown ? 0 : DS.Lesson.textRise)
                    .animation(DS.Motion.enter(reduceMotion)?.delay(DS.Lesson.textAt + DS.Lesson.textStep), value: shown)
                    .accessibilityAddTraits(.isHeader)
                Text(current.line, cloud: art.cloud, locale: locale)
                    .font(DS.Welcome.lead).foregroundStyle(DS.textMuted).fixedSize(horizontal: false, vertical: true)
                    .opacity(shown ? 1 : 0).offset(y: shown ? 0 : DS.Lesson.textRise)
                    .animation(DS.Motion.enter(reduceMotion)?.delay(DS.Lesson.textAt + 2 * DS.Lesson.textStep), value: shown)
            }
            .padding(.horizontal, split ? 0 : DS.Space.s6)
            .overlay(alignment: .top) { textSizer }
            .animation(DS.Motion.spring(reduceMotion), value: tried)
        }
        .padding(.top, DS.Space.s2)
        .accessibilityElement(children: .contain)
    }

    /// Lo que puede medir de alto la escena: lo que sobra después del texto (su espacio, el aire de arriba y un respiro antes de
    /// los botones), nunca menos de `sceneFloor` (con letra grande el texto ya no cabe y la página se desliza). Donde todo
    /// cabe (el 17 Pro), la escena mide lo de siempre.
    /// Con letra de accesibilidad el texto ya no cabe de todos modos: la escena se queda de su tamaño y la página se desliza.
    private var sceneRoom: CGFloat {
        if typeSize.isAccessibilitySize { return .infinity }
        return max(DS.Lesson.sceneFloor, room - textHeight - DS.Space.s6 - DS.Space.s2 - DS.Space.s4)
    }

    /// El texto más alto de toda la lección, medido sin verse: así la escena mide lo mismo en cada paso y no salta al cambiar
    /// de pantalla ni al lograr «Pruébalo» (el renglón de arriba se hace «¡Eso es!», un poco más alto).
    private var textSizer: some View {
        ZStack {
            ForEach(lesson.steps.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Label("¡Eso es! Así de fácil.", systemImage: "checkmark.circle.fill").font(DS.TextRecipe.labelLarge.font)
                    Text(lesson.steps[i].title, cloud: art.cloud, locale: locale)   // no-es-título: solo mide
                        .recipe(.display, color: DS.text).fixedSize(horizontal: false, vertical: true)
                    Text(lesson.steps[i].line, cloud: art.cloud, locale: locale)
                        .font(DS.Welcome.lead).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, DS.Space.s6)
        .fixedSize(horizontal: false, vertical: true)
        .hidden()
        .accessibilityHidden(true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textHeight = $0 }
    }

    /// El renglón turquesa de arriba: de qué lección es; en «Pruébalo», que es de práctica y, al lograrlo, «¡Eso es!» justo
    /// bajo la escena, donde está la vista (no más abajo).
    @ViewBuilder private var eyebrow: some View {
        if current.practice && tried {
            Label("¡Eso es! Así de fácil.", systemImage: "checkmark.circle.fill")
                .font(DS.TextRecipe.labelLarge.font).foregroundStyle(DS.fresh)
                .contentTransition(.symbolEffect(.replace))
                .transition(.opacity.combined(with: .scale(scale: DS.Scene.pressed)))
                .accessibilityIdentifier("lesson-tried")
        } else if current.practice {
            Label("Pruébalo", systemImage: "hand.tap.fill")
                .font(DS.TextRecipe.label.font).foregroundStyle(DS.eyebrow)
                .accessibilityLabel(Text("Pruébalo, de práctica"))
        } else {
            Label { Text(lesson.title) } icon: { Image(systemName: lesson.symbol) }   // no-es-título: de qué lección es
                .font(DS.TextRecipe.label.font).foregroundStyle(DS.eyebrow)
        }
    }

    private var buttons: some View {
        VStack(spacing: DS.Space.s2) {
            if last, let done = lesson.done, !connected {
                // Mientras practicas, la práctica manda: el botón a la función de verdad se enciende cuando lo logras.
                Button { act(done.destination); finish(true) } label: { Text(LocalizedStringKey(done.title)).frame(maxWidth: .infinity) }
                    .modifier(LessonActStyle(lit: tried || !current.practice))
                    .accessibilityIdentifier("lesson-act")
                Button { finish(true) } label: { Text("Listo").frame(maxWidth: .infinity, minHeight: DS.Size.touchTarget) }
                    .buttonStyle(.plain).foregroundStyle(DS.textMuted)
                    .accessibilityIdentifier("lesson-done")
            } else {
                Button { last ? finish(true) : next() } label: { Text(last ? "Listo" : "Ver el siguiente paso").frame(maxWidth: .infinity) }
                    .dsPrimaryButton().dsControlSize(.large)
                    .accessibilityIdentifier(last ? "lesson-done" : "lesson-next")
            }
        }
        .animation(DS.Motion.base(reduceMotion), value: tried)
        .frame(maxWidth: split ? DS.Fold.half : DS.Welcome.buttonWidth)
        .padding(.horizontal, split ? 0 : DS.Space.s6).padding(.bottom, DS.Space.s2)
        .frame(maxWidth: .infinity, alignment: split ? .trailing : .center)
        .padding(.trailing, split ? DS.Space.gutter : 0)   // en el Duo, bajo el texto de la mitad derecha
    }

    private func next() {
        guard !last else { return }
        go(step + 1, forward: true)
    }

    private func back() {
        guard step > 0 else { return }
        go(step - 1, forward: false)
    }

    private func go(_ to: Int, forward: Bool) {
        self.forward = forward
        withAnimation(DS.Motion.enter(reduceMotion) ?? DS.Motion.fade) { step = to }
        restart()
    }

    /// La escena empieza de cero y el texto vuelve a llegar después de ella.
    private func restart() {
        start = Date(); tried = false; shown = false
        Task { @MainActor in shown = true }
    }
}

extension LessonArt {
    /// Lo popular de ahora (películas y series aparte), como la bienvenida; sin red, el último mosaico guardado.
    @MainActor static func load(_ services: Services, name: (String, String, String) -> String) async -> LessonArt {
        let forYou = services.forYou
        async let movies = (try? await forYou.items(listID: "trend", kind: "movie")) ?? []
        async let series = (try? await forYou.items(listID: "trend", kind: "series")) ?? []
        var (m, s) = await (movies, series)
        if m.isEmpty && s.isEmpty {
            let cached = await forYou.cachedMosaic()
            m = cached.filter { $0.kind == "movie" }; s = cached.filter { $0.kind != "movie" }
        }
        let item = { (x: Suggestion) in Item(url: x.poster.isEmpty ? nil : x.poster, title: name(x.title, x.imdb, x.kind), imdb: x.imdb,
                                         wide: x.wide.isEmpty ? nil : x.wide) }
        return LessonArt(movies: m.filter { !$0.poster.isEmpty }.prefix(12).map(item),
                         series: s.filter { !$0.poster.isEmpty }.prefix(8).map(item),
                         cloud: services.debrid.service)
    }
}

/// El botón del final de una lección: en segundo plano mientras practicas; principal cuando ya lo lograste.
private struct LessonActStyle: ViewModifier {
    let lit: Bool
    func body(content: Content) -> some View {
        if lit { content.dsPrimaryButton().dsControlSize(.large) } else { content.dsSecondaryButton().dsControlSize(.large) }
    }
}
