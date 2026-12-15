import SwiftUI

/// El título de la barra de arriba, en el idioma de la app aunque cambie con la pantalla abierta (TN1, 25 nov 2026: «idiomas
/// se llama idiomas» con la app en inglés). Con `navigationTitle("Idiomas")` SwiftUI no vuelve a traducirlo al cambiar el
/// idioma: la clave es la misma y la barra se queda con el texto viejo. Aquí se traduce con el idioma del momento y, al
/// cambiar, el texto es otro y la barra se actualiza. `testNavigationTitlesFollowTheLanguage` lo cuida.
private struct DSNavigationTitle: ViewModifier {
    let key: String
    @Environment(\.locale) private var locale

    func body(content: Content) -> some View {
        content.navigationTitle(Text(verbatim: Strings.tr(key, language: locale.language.languageCode?.identifier ?? "es")))
    }
}

extension View {
    /// Receta: el título de una pantalla (una clave del catálogo, en español).
    func dsNavigationTitle(_ key: String) -> some View { modifier(DSNavigationTitle(key: key)) }
}

/// El título de una pantalla que se abre encima (Ajustes, una lista, una colección): en el iPhone, siempre a la izquierda junto
/// a «‹» (TD1, Fernando, 27 nov 2026: «siempre a la izquierda en todos iPhones… más fácil mantener»). iOS lo centraba si cabía y
/// si no lo mandaba a la izquierda, así que dos páginas seguidas se veían distintas. En el iPad y la Mac, el del sistema.
/// `navigationTitle` se queda para «‹ Atrás», VoiceOver y el menú de pantallas anteriores.
private struct DSInlineTitle: ViewModifier {
    let title: Text
    /// Con una portada que ya lo dice (la vitrina de una consola, PC-A), el nombre espera fuera de la barra hasta que la portada
    /// sale de la pantalla; «‹» y VoiceOver lo tienen siempre.
    var shown = true

    func body(content: Content) -> some View {
        if WindowMetrics.phoneLayout {
            // El del sistema se quita de la barra (queda para «‹» y VoiceOver) y el mismo texto va justo después de «‹».
            content.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar(removing: .title)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        title.recipe(.cardTitle).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
                            .opacity(shown ? 1 : 0).accessibilityHidden(!shown)
                            .animation(DS.Motion.fade, value: shown)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
        } else {
            content.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        }
    }
}

extension View {
    /// Receta: el título de una pantalla que se abre encima, ya traducido (`Text`).
    func dsInlineTitle(_ title: Text) -> some View { modifier(DSInlineTitle(title: title)) }
    /// Lo mismo, con el nombre a la vista solo cuando `shown` (la portada de la página ya no lo enseña).
    func dsInlineTitle(_ title: Text, shown: Bool) -> some View { modifier(DSInlineTitle(title: title, shown: shown)) }
    /// Receta: lo mismo con una clave del catálogo, en el idioma de la app aunque cambie con la pantalla abierta.
    func dsInlineTitle(_ key: String) -> some View { modifier(DSInlineTitleKey(key: key)) }
}

private struct DSInlineTitleKey: ViewModifier {
    let key: String
    @Environment(\.locale) private var locale

    func body(content: Content) -> some View {
        content.dsInlineTitle(Text(verbatim: Strings.tr(key, language: locale.language.languageCode?.identifier ?? "es")))
    }
}

/// El título de una pestaña («Biblioteca», «Buscar»). Con el Duo abierto y acostado, y con el Duo cerrado, se queda a la
/// izquierda, grande, sin achicarse al bajar: el del sistema se encogía al centro de la barra, justo encima del pliegue (30 nov 2026). En los demás
/// aparatos, el del sistema (`inlineLarge`). `key` vacío: sin título.
private struct DSTabTitle: ViewModifier {
    let key: String
    @Environment(\.locale) private var locale

    func body(content: Content) -> some View {
        let text = Strings.tr(key, language: locale.language.languageCode?.identifier ?? "es")
        // El Duo cerrado también (15 dic 2026): ahí la hora comparte el renglón y, con los botones de Explorar, iOS quitaba el
        // título grande de arriba y corría los botones junto a la hora.
        let beside = (DS.Fold.splits || WindowMetrics.titleBesideClock) && !key.isEmpty
        // En el Duo, el del sistema va vacío: `toolbar(removing: .title)` no quita el grande de `inlineLarge` y salía dos veces.
        content.navigationTitle(Text(verbatim: beside ? "" : text))
            .toolbar {
                if beside {
                    ToolbarItem(placement: .topBarLeading) {
                        // En el Duo cerrado, del tamaño del título de barra: más grande no cabía con los botones y la hora (iOS los mandaba a «…»).
                        Text(verbatim: text).recipe(DS.Fold.splits ? .display : .cardTitle).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
    }
}

extension View {
    /// Receta: el título de una pestaña (una clave del catálogo); ver `DSTabTitle`.
    func dsTabTitle(_ key: String) -> some View { modifier(DSTabTitle(key: key)) }
}
