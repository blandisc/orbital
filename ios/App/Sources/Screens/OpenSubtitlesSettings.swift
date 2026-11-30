import SwiftUI
import OrbitalCore
import OrbitalModels

/// Ajustes › Cuentas › OpenSubtitles: tu cuenta gratuita para tener muchos más subtítulos (y los de tu copia exacta).
/// La contraseña solo viaja al conectar; en el iPhone queda tu usuario y un token, en el llavero.
struct OpenSubtitlesSettings: View {
    @Environment(AppEnvironment.self) private var env
    @State private var confirmDisconnect = false

    var body: some View {
        let model = env.openSubtitles
        let _ = model.track()
        Form {
            Section {
                if let account = model.account {
                    OpenSubtitlesConnected(account: account)
                } else {
                    OpenSubtitlesForm(model: model) { env.notify("OpenSubtitles conectado", detail: "Ya salen muchos más subtítulos", tone: .success) }
                }
            } header: { Text("Tu cuenta") } footer: {
                Text("Más subtítulos y de tu copia exacta. La cuenta es gratis y da unos 20 subtítulos al día.")
            }
            if model.connected, model.hasTV {
                Section {
                    Button("Pasar a tu TV", systemImage: "tv") {
                        Task {
                            if let why = await model.sendToTV() { env.notify(why, tone: .warn) }
                            else { env.notify("Tu TV ya tiene tu cuenta de OpenSubtitles", tone: .success) }
                        }
                    }
                    .accessibilityIdentifier("opensubtitles-to-tv")
                } footer: { Text("Tu TV usa la misma cuenta, sin escribir la contraseña con el control.") }
            }
            if model.connected {
                Section {
                    Button("Desconectar OpenSubtitles", role: .destructive) { confirmDisconnect = true }
                } footer: {
                    if env.services.capabilities.instantStreams { Text("Sin tu cuenta, los subtítulos vuelven a salir del complemento de siempre (menos opciones).") }   // edición: solo con instantStreams
                    else { Text("Sin tu cuenta, los subtítulos vuelven a salir de los de siempre (menos opciones).") }
                }
            }
        }
        .tint(DS.accent)
        .scrollContentBackground(.hidden).background(Backdrop())
        .dsInlineTitle(Text(verbatim: "OpenSubtitles"))
        .readableListWidth()
        .task { await model.refresh() }
        .confirmationDialog("¿Desconectar OpenSubtitles?", isPresented: $confirmDisconnect, titleVisibility: .visible) {   // ds-exception: confirmación de desconectar (sí o no)
            Button("Desconectar", role: .destructive) { model.disconnect() }
            Button("Dejarla conectada", role: .cancel) {}
        }
    }
}

/// Conectado: tu usuario y lo que te queda hoy.
struct OpenSubtitlesConnected: View {
    let account: OpenSubtitlesAccount
    var body: some View {
        LabeledContent {
            if let left = account.remaining { Text("\(left) hoy").foregroundStyle(left > 0 ? DS.textMuted : DS.warning) }
        } label: {
            Label { Text(verbatim: account.username).foregroundStyle(DS.text) } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(DS.success)
            }
        }
        .accessibilityIdentifier("opensubtitles-connected")
    }
}

/// Usuario, contraseña y «Conectar» (Ajustes y la bienvenida usan el mismo).
/// Usuario y contraseña de OpenSubtitles. En Ajustes trae su botón «Conectar»; en la guía (C42-A, Fernando, 29 nov 2026)
/// lo que escribes sube a la página y «Conectar» es el botón de abajo, como en el paso de Trakt.
struct OpenSubtitlesCredentials: Equatable {
    var user = ""
    var password = ""
    var ready: Bool { !user.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty }
    /// Un espacio solo no cuenta como «ya escribiste» (no cambia los botones de la guía sin razón).
    var typing: Bool { !user.trimmingCharacters(in: .whitespaces).isEmpty || !password.isEmpty }
}

struct OpenSubtitlesForm: View {
    @Environment(AppEnvironment.self) private var env
    let model: OpenSubtitlesModel
    var connected: () -> Void = {}
    /// En la guía: los campos son de la página (su botón de abajo conecta), con borde para verse sobre el fondo oscuro.
    var shared: Binding<OpenSubtitlesCredentials>?
    @State private var own = OpenSubtitlesCredentials()

    private var credentials: Binding<OpenSubtitlesCredentials> { shared ?? $own }

    var body: some View {
        let _ = model.track()
        field(TextField(text: credentials.user, prompt: Text("Tu usuario").foregroundStyle(DS.textMuted)) { Text("Tu usuario") }
            .textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
            .accessibilityIdentifier("opensubtitles-user"))
        field(SecureField(text: credentials.password, prompt: Text("Tu contraseña").foregroundStyle(DS.textMuted)) { Text("Tu contraseña") }
            .textContentType(.password).submitLabel(.go).onSubmit(connect)
            .accessibilityIdentifier("opensubtitles-password"))
            .onChange(of: credentials.wrappedValue) { model.clearError() }
        if shared == nil {
            Button(action: connect) {
                if model.loading { ProgressView() } else { Text("Conectar") }   // ds-exception: la ruedita en el lugar del botón mientras revisa
            }
            .disabled(!credentials.wrappedValue.ready || model.loading)
            .accessibilityIdentifier("opensubtitles-connect")
        }
        if shared != nil, model.loading { DSInlineProgress(text: Text("Conectando…")) }   // en la guía el botón de abajo solo se apaga
        if let error = model.error { Text(verbatim: env.message(error)).recipe(.footnote, color: DS.danger) }
        Link(destination: OpenSubtitlesAPI.signUp) { Label("Crear una cuenta gratis", systemImage: "arrow.up.right") }
    }

    /// En la guía, cada campo en su tarjeta (como la clave de Real-Debrid): en oscuro ya no queda negro sobre negro.
    @ViewBuilder private func field(_ content: some View) -> some View {
        if shared != nil { content.padding(DS.Space.s2).dsCard(translucent: true) } else { content }
    }

    func connect() { Self.connect(model, credentials, then: connected) }

    static func connect(_ model: OpenSubtitlesModel, _ credentials: Binding<OpenSubtitlesCredentials>, then connected: @escaping () -> Void) {
        let (u, p) = (credentials.wrappedValue.user, credentials.wrappedValue.password)
        guard !model.loading, credentials.wrappedValue.ready else { return }   // la tecla «Ir» tampoco conecta sin usuario
        Task { @MainActor in
            if await model.connect(username: u, password: p) == nil { credentials.wrappedValue.password = ""; connected() }
        }
    }
}
