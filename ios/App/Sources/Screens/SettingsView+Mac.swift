import SwiftUI
import OrbitalCore
import OrbitalModels

/// MA1 (Fernando, 16 nov 2026): en la Mac, Ajustes es lista y detalle, como Ajustes del Sistema. La lista a la izquierda y la
/// página elegida a la derecha: cambias varias cosas sin ir y volver (antes, una columna angosta al centro con dos tercios
/// vacíos). Lo que se abre desde una página (Probar la velocidad, Lo que recuerda cada título…) se empuja como siempre.
/// AJ-A (22 nov 2026): la lista es una barra lateral angosta (un renglón por página, sin su valor) y la página llena lo
/// demás; igual en el iPad ancho (donde la barra de arriba también va en el renglón del logo). iPhone e iPad angosto, la lista.
extension SettingsView {
    @ViewBuilder func macSplit(_ list: some View, _ model: SettingsModel) -> some View {
        // El Duo abierto y acostado también (revisión de producto, 30 nov 2026): la lista en la mitad izquierda y la página en la
        // derecha, con la pieza común del pliegue; antes una sola columna cruzaba el pliegue.
        if DS.Fold.splits {
            // La página trae su propio margen: llega hasta la orilla y su contenido empieza en el aire del pliegue.
            FoldHalves(splits: true, alignment: .top) { listColumn(list) } trailing: { pane(model).padding(.horizontal, -DS.Space.gutter) }
                .padding(.horizontal, DS.Space.gutter)
                .settingsSplitChrome(macPage: macPage, depth: macStack.count)
        } else if TopRow.tabsInLogoRow {
            // Medidas exactas desde la ventana (10 dic 2026, estándar A4): dentro de una pila, SwiftUI le preguntaba a cada
            // lista cuánto medía completa y para contestar armaba todos sus renglones (~0.7–1 s al abrir Ajustes en la Mac).
            GeometryReader { geo in
                let listWidth = min(DS.Mac.settingsListWidth, geo.size.width * DS.Mac.settingsListShare)
                let paneWidth = max(0, geo.size.width - listWidth - DS.Space.gutter)
                listColumn(list)
                    .frame(width: listWidth, height: geo.size.height)
                    // PU3-A (26 nov 2026): la lista deja el margen de la app como las demás pantallas (iba pegada a la orilla).
                    .overlay(alignment: .trailing) { Rectangle().fill(DS.hairline).frame(width: DS.Stroke.hairline) }
                    .offset(x: DS.Space.gutter)
                pane(model)
                    .frame(width: paneWidth, height: geo.size.height)
                    .offset(x: DS.Space.gutter + listWidth)
            }
            .settingsSplitChrome(macPage: macPage, depth: macStack.count)
        } else {
            list
        }
    }

    private func listColumn(_ list: some View) -> some View {
        list.environment(\.settingsPane, SettingsPane(current: macPage, open: { macPage = $0; macStack = [] }))
    }

    /// MA2: su nombre arriba y, si vino de otra página, «‹» para volver; lo que abre se queda aquí (`PaneLink`).
    private func pane(_ model: SettingsModel) -> some View {
        // El encabezado va como franja de arriba (no en una pila con la página): así la lista de la página recibe su alto
        // exacto y no se mide completa.
        Group {
            if let top = macStack.last {
                top.make().id(top.id)
            } else {
                destination(macPage, model).id(macPage)   // cada página empieza arriba y con su propio estado
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .listSectionSpacing(DS.Mac.settingsSectionGap)   // cada grupo con su aire: su explicación no se pega al siguiente
        .safeAreaInset(edge: .top, spacing: 0) {
            SettingsPaneHeader(title: macStack.last?.title ?? macPage.title,
                               back: macStack.isEmpty ? nil : { macStack.removeLast() })
        }
        .environment(\.settingsSubPane, SettingsSubPane { title, make in macStack.append(SettingsSubPage(title: title, make: make)) })
        .environment(\.readableWidth, DS.Mac.settingsPageWidth)   // AJ-A: la página llena el ancho, no una columna de 720
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private extension View {
    /// Solo en la Mac: en el iPad ancho manda el tamaño de letra que eligió la persona.
    @ViewBuilder func macSettingsType() -> some View {
        if ThisDevice.isMac { font(DS.styled(DS.Mac.settingsBody)).dynamicTypeSize(DS.Mac.settingsType) } else { self }   // ds-exception: Ajustes en la Mac, un paso arriba
    }

    func settingsSplitChrome<P: Hashable>(macPage: P, depth: Int) -> some View {
        macSettingsType()
            .background(Backdrop())
            .dsFeedback(.selection, trigger: macPage)
            .dsFeedback(.selection, trigger: depth)
    }
}
