/**
 * Controlador de la app: une estado, API, entrada y componentes.
 * Los componentes solo pintan; aquí vive el "qué pasa cuando…".
 */
import { artEmblem, artHalo } from "./components/collection-card.js";
import { api } from "./core/api.js";
import { markFocus } from "./core/focus-mark.js";
import { layoutFor } from "./core/layout.js";
import { createInput, ERASE_WORD, GLYPHS, usablePad } from "./core/input.js";
import { alternativeRunner, clampFocus, isGame, isWatchable, itemAt, primaryLabel, remindAction, restoreFocus, rowJump, searchLibrary, SECTIONS, sectionRows, visibleSections } from "./core/library.js";
import { capHints, footerHints, gamesHints, homeHints, legendOf, tvHints } from "./core/hints.js";
import { edenBuildMenu, emulatorMenu, playerMenu, playersMenu, playersRestartMenu } from "./core/menus.js";
import { torrentioLanguageAddMenu, torrentioLanguageMenu, torrentioLanguagesMenu, torrentioMenu, torrentioProvidersMenu, torrentioQualitiesMenu } from "./core/menus.js";
import { tokenMs } from "./core/tokens.js";
import { coached, coachFor, COACH_RESET } from "./core/coach.js";
import { createLearner, LEARN_RESET, LEARN_SETTING, retireHints } from "./core/learn.js";
import { failure, retry, serverDetail, triedTitle } from "./core/notices.js";
import { cloudSay, debridConnectMenu, debridForm, debridCancelMenu, debridExpiryNotice, debridRemoteMenu, debridServiceMenu, debridSignupMenu, deviceMenu, deviceRemoveMenu, explainerMenu, moviesSetupMenu } from "./core/menus.js";
import { isEditableList, listEditOptions } from "./core/menus.js";
import { addonMenu, alexaMenu, artConfirmMenu, artMenu, capturesMenu, closeAppConfirmMenu, controlsMenu, debridAccountMenu, debridFlowMenu, debridRequestMenu, debridRequestsMenu, diagnosticsMenu, exitMenu, foldersMenu, forYouMenu, gameMenu, KEY_FORMS, keysMenu, mainMenu, onedriveFolderMenu, onedriveMenu, OPENSUBTITLES_FORM, opensubtitlesMenu, memoryMenu, rememberedMenu, powerConfirmMenu, powerMenu, quickMenu, runnerMenu, setupMenu, stopMenu, tourMenu, traktAccountMenu, updateMenu, windowsMenu, emulatorsMenu, phoneGamesMenu, phoneGameUncarryMenu, switchPrepMenu, switchPrepOf, tvSetupMenu, voiceGroupMenu, voiceHelpMenu, voiceLogMenu, voicePlaceMenu } from "./core/menus.js";
import { sound } from "./core/sound.js";
import { feel } from "./core/feel.js";
import { createBackdrop } from "./components/backdrop.js";
import { decideRowItems } from "./components/decide.js";
import { deckLeft } from "./components/match-deck.js";
import { createForYou } from "./components/foryou.js";
import { createHero } from "./components/hero.js";
import { createHome } from "./components/home.js";
import { consoleGames, gameConsoles } from "./core/games.js";
import { createGamePage } from "./components/game-page.js";
import { createGames } from "./components/games.js";
import { createHints } from "./components/hints.js";
import { createLaunchOverlay } from "./components/launch-overlay.js";
import { createPhoneArrival } from "./components/phone-arrival.js";
import { createSearch } from "./components/search.js";
import { createSheet } from "./components/sheet.js";
import { createSources } from "./components/sources.js";
import { createShelf } from "./components/shelf.js";
import { sagaEntry, sagaName, sagaParts, sagaPhrase, sagaStart, setReminded, tonightEyebrow } from "./components/entradas.js";
import { createStatusBar } from "./components/status-bar.js";
import { onBar } from "./core/bar.js";
import { createLogin } from "./components/login.js";
import { createTitle, titleRef } from "./components/title.js";
import { createToast } from "./components/toast.js";
import { createPhoneLink } from "./components/phone-link.js";
import { createArtPicker } from "./components/art-picker.js";
import { createListScreen, decadeName, ratingName, stateName } from "./components/list-screen.js";
import { createSettings } from "./components/settings.js";
import { createCalendar } from "./components/calendar.js";
import { createTv } from "./components/tv.js";
import { createTraktLink } from "./components/trakt-link.js";
import { createViewer } from "./components/viewer.js";
import { createTouchBack } from "./components/touch-back.js";
import { createBoot } from "./app/boot.js";
import { createLaunching } from "./app/launching.js";
import { altLabel, createHomeScreen } from "./app/home-screen.js";
import { createDecideScreens } from "./app/decide-screens.js";
import { createServerEvents } from "./app/server-events.js";
import { createTvScreen } from "./app/tv-screen.js";
import { systemCommands } from "./app/system-commands.js";
import { accountCommands } from "./app/account-commands.js";
import { libraryCommands } from "./app/library-commands.js";
import { yoursCommands } from "./app/yours-commands.js";
import { listManageOptions, rememberLibraryTab, savedCommands, savedMenuOptions } from "./app/saved-commands.js";
import { viewingsCommands } from "./app/viewings-commands.js";
import { createListEditing } from "./app/list-editing.js";
import { createShowcase } from "./components/showcase.js";
import { createFilterPanel } from "./components/filter-panel.js";
import { createState } from "./core/store.js";
import { createDeferred } from "./core/deferred.js";
import { storage } from "./core/storage.js";
import * as impressions from "./core/impressions.js";
import { curatedItem, GENRE_SHELVES, genreRows, pickArt, spotlightRow, withRankGaps } from "./core/curation.js";
import { namedRows, onNameLearned } from "./core/title-names.js";
import { becauseSeed, FRESH_LEAD, fetchPlan, GROUPS, groupJump, itemsOf, keyOf, unkeyOf, mediaRows, miMediaItem, stageJump, stageSide } from "./core/media-plan.js";
import { genres as genreNames } from "./core/format.js";
import { trimmedLogo } from "./core/foryou.js";
import { sized } from "./core/images.js";
import { onConnected as onPadConnected, onDisconnected as onPadDisconnected, pads as readPads } from "./core/pads.js";
import { captureErrors, createErrorReporter } from "./core/errors.js";

// Un fallo de la interfaz queda en la bitácora de la consola (entrada.log), con freno: lo primero, para no perder ninguno.
const reportError = createErrorReporter({ send: (entries) => api.traceInput(entries) });
captureErrors(window, reportError);

let curationFailed = false; // Para ti no contestó y no había filas: Películas y series enseña el error con «Reintentar»
const state = createState();
// La Gamepad API no enseña el mando hasta la primera pulsación: se arranca con la última forma de
// usarla (o con el mando, que es lo normal en la TV), no con teclas de teclado que nadie tiene.
state.modality = (() => { const m = storage.get("orbital.modality", "gamepad"); return m in GLYPHS ? m : "gamepad"; })();
// Avisos que esperan a que la ventana se vea (Edge la da por oculta cuando un juego la tapa).
const deferred = createDeferred(() => document.hidden);
// BR-C, AR-1, AR-2 (Fernando, 15 dic 2026): los atajos que ya aprendiste se retiran (core/learn.js). La cuenta vive en los
// ajustes; se guarda una vez por ráfaga, cuando dejas de usarlos un rato (sin usos, ningún reloj corre).
const learner = createLearner({
  read: () => state.settings?.[LEARN_SETTING],
  write: (all) => { state.settings = { ...(state.settings || {}), [LEARN_SETTING]: all }; },
  save: (body) => api.setSettings(body).catch(() => {}),
  wait: () => tokenMs("--duration-learn-save"),
  onChange: () => { showLearned(); renderHints(); },
});
/** La barra con lo aprendido: LB/RB invisibles en su hueco y Buscar sin su tecla (status-bar.css dice con qué entrada). */
function showLearned() {
  const ids = learner.ids();
  ui.status.setLearned({ section: ids.has("section"), search: ids.has("search") });
}
/** BR-C: LB/RB asoman (al arrancar, un poco más). `side`: el que apretaste. */
const peekSections = (side = null, { boot: first = false } = {}) => ui.status.peek(
  tokenMs(first ? "--duration-learn-peek-boot" : "--duration-learn-peek"), side, tokenMs("--duration-learn-press"));
// La acción que llegó del mando o del teclado mientras se atiende (null si vino del pie, el dedo, el iPhone o la voz).
let keyAction = null;

// En Inicio lo enfocado es una pieza del Inicio (puede ser una consola: entonces no hay juego).
const inHome = () => state.section === "home" && state.libraryLoaded;
// Juegos tiene su propia vista (consolas + portadas); lo enfocado puede ser un filtro o una consola.
const inGames = () => state.section === "games" && state.libraryLoaded;
// Para ti tiene su propia vista (mosaico o listas): lo enfocado es una sugerencia, no algo de la biblioteca.
const inForYou = () => state.section === "foryou" && state.libraryLoaded;
// TV en vivo tiene su propia vista (categorías + canales): lo enfocado es un canal, no algo de la biblioteca.
const inTv = () => state.section === "tv" && state.libraryLoaded;
const current = () => (inForYou() || inTv() ? null : inHome() ? ui.home.current?.item ?? null
  : inGames() ? ui.games.current?.item ?? null
    : itemAt(state.rows, state.focus.r, state.focus.c));
const glyphs = () => GLYPHS[state.modality];
// ¿Alguien mira Orbital? Con un juego o un video al frente (o la ventana oculta), lo que corre de fondo espera.
const onScreen = () => !document.hidden && !state.running?.front;
// El atajo de Buscar se ve siempre, también tras tocar la pantalla: el del control (o teclado) que usaste antes. Antes, al
// tocar «Películas y series» desaparecía y no volvía hasta picar un botón del mando.
const searchGlyphs = () => ({ ...glyphs(), search: GLYPHS[state.modality === "touch" ? state.lastPhysical || "gamepad" : state.modality].search });

// ---------------------------------------------------------------- componentes
// «Decide por mí», con sus pestañas «Elige entre tres» y «Desliza y guarda» (el mazo): app/decide-screens.js.
const { openMatch, openDecide, ...decideScreens } = createDecideScreens({ ui: () => ui, glyphs, openTitle, renderHints, runCommand,
  watch: (...args) => watch(...args), openMenu: (...args) => openMenu(...args),
  openList: ({ id, title, source }) => openCollection({ collection: { type: "list", source, list: { id, title, meta: source === "trakt" ? "Lo que guardas en «Desliza y guarda»" : "" } } }) });
const ui = {
  backdrop: createBackdrop(),
  status: createStatusBar({ onBrand: () => handleAction("menu"), onSection: (id) => goToSection(id), onSearch: () => openSearch(), onAlexa: () => runCommand({ type: "alexa-menu" }), onPads: () => runCommand({ type: "players" }),
    onResume: () => runCommand({ type: "resume" }) }), // PL-A: lo abierto, en la barra, vuelve a él (como «Volver a …» del menú)
  hero: createHero({ onAction: (action) => handleAction(action), onKind: (value) => runCommand({ type: "media-filter", value }),
    onLayout: () => renderHints(), // sin lugar para sus botones, el pie los dice
    // R2-9 también con el mouse o el dedo (QA 7 dic 2026): al cerrar lo que abrió, el foco regresa a ese ícono (el toque lo
    // había quitado de las pestañas y Esc caía en la fila, cada vez en otro lugar).
    onTool: (id) => { focusTool(id); return runCommand(MEDIA_TOOLS.find((t) => t.id === id).command); } }),
  home: createHome({
    // Buscar, Alexa y los controles (arriba) también se alcanzan con ↑
    outside: () => [ui.status.searchButton, ui.status.runningButton, ui.status.alexaButton, ui.status.padsButton],
    onFocus: (target) => homeFocused(target),
    onPick: (target, id) => (ui.home.focusId === id && !justTouched() ? homeActivate(target) : ui.home.focus(id)),
    onAction: (action, target) => homeActivate(target, action),
  }),
  games: createGames({
    onAction: (action, item) => gamesActivate({ kind: "game", item }, action),
    onFocus: (target) => gamesFocused(target),
    // Al bajar de la primera fila, la barra de arriba se va con el juego (como el Apple TV); al subir, vuelve.
    onChrome: (away) => { document.body.dataset.chrome = away ? "away" : ""; },
    onPick: (target, id) => (ui.games.focusId === id && !justTouched() ? gamesActivate(target) : ui.games.focus(id)),
  }),
  // Clic secundario o mantener el dedo en un póster: sus Opciones (lo mismo que Y).
  shelf: createShelf({ onPick: (r, c) => pick(r, c), onMore: (r, c) => { setFocus(r, c, { silent: true }); handleAction("options"); },
    // EN5: la campana de un estreno, con el clic o el dedo (lo mismo que Y).
    onRemind: (r, c) => { setFocus(r, c, { silent: true }); handleAction("options"); },
    onSwipe: (swipe) => onSwipe(swipe) }),
  hints: createHints({ onAction: (action) => handleAction(action) }),
  sheet: createSheet({
    onCommand: (command, context) => {
      // Mientras una opción del menú espera al servidor (un ajuste, el volumen, un submenú), lo que
      // pulses no se cuela a la pantalla de atrás: un segundo A rápido abría el juego de Inicio.
      const busy = menuBusy = { until: performance.now() + 3000, done: false, stale: false };
      if (context) context.busy = busy; // si tardó tanto que ya hiciste otra cosa, su menú no se abre encima
      // Al terminar (también si falló o era instantánea, como «Cancelar»), un instante más de guardia:
      // un doble A rápido no debe caer en el juego de Inicio.
      return Promise.resolve(runCommand(command, context)).finally(() => {
        busy.done = true;
        busy.until = Math.min(busy.until, performance.now() + 350);
      });
    },
    onMove: () => sound.play("move"),
    onClose: () => renderHints(),
  }),
  search: createSearch({
    // Películas y series: su ficha encima de la búsqueda; un juego se abre (y la búsqueda se cierra).
    // Un género (caja vacía, P4): su lista completa, en lugar de la búsqueda.
    onOpen: (result) => (result.source === "genre" ? (ui.search.close(), openGenre(result))
      : isWatchable(result) || result.kind ? openTitle(result) : (ui.search.close(), launch(result))),
    onAdvanced: () => openFilter(), // PA3-A: la búsqueda avanzada, también desde Buscar (encima: B regresa a Buscar, M10)
    onEdge: () => sound.play("edge"), // la orilla de una fila de resultados en la tele (M3, ronda 3)
    // BL-4: Y (o clic derecho, o el dedo sostenido) sobre un resultado: sus Opciones, como en cualquier cuadrícula.
    onMore: (item) => openMenu(gameMenu(item, { running: state.running, phone: state.phone, switchPrep: state.switchPrep, trakt: traktLinked() })),
    localSearch: (query) => searchLibrary(state.allRows, query),
    // T7: con la caja vacía, también lo que jugaste (A continuación y favoritos), sin repetir.
    played: () => {
      const seen = new Set();
      return ["jump", "favorites"].flatMap((id) => state.allRows?.find((r) => r.id === id)?.items ?? [])
        .filter((item) => isGame(item) && !seen.has(item.id) && seen.add(item.id));
    },
    // P4: con la caja vacía, también lo que estás viendo (Seguir viendo) y los géneros de Películas y series (si ya cargaron).
    watching: () => state.allRows?.find((r) => r.id === "continue")?.items ?? [],
    onMove: () => sound.play("move"),
    onClose: () => { sound.play("back"); renderHints(); },
  }),
  title: createTitle({
    returnTo: () => openingFrom(), // al cerrar, el arte vuelve a la tarjeta de la que salió (continuidad)
    onPlay: (play) => watch(play),
    onTrailer: (play) => trailer(play),
    onSources: (play) => openSources(play),
    onSave: (info) => openSave(info),
    onPerson: (person) => openPerson(person),
    onDownload: (body, job) => downloadTitle(body, job),
    onVersions: (play, versions) => openMenu(versionsMenu(play, versions)),
    onRequest: (hash, instead = null) => runCommand({ type: "rd-request-menu", hash, instead }),
    onFix: (title) => fixTitle(title),
    hasTrakt: () => traktLinked(),
    onRate: (about) => runCommand({ type: "rate", ...about }),
    onWatched: (about) => runCommand({ type: "watched", ...about }),
    // G1-A: sin estado, un toque la guarda en Mi lista; con estado (o X), «¿Cómo vas con…?».
    onStatus: (about, { quick }) => runCommand(quick ? { type: "status-list", ...about } : { type: "status", ...about }),
    // G7-B: terminaste una temporada: si no la has calificado, el aviso lo pregunta (Y › «Calificar»).
    onSeasonDone: (season) => api.seasonRating(season.id, season.season).then(({ stars }) => stars || undoable(`¿Qué tal ${season.title}, temporada ${season.season}?`,
      "La terminaste", () => runCommand({ type: "season-rate", ...season }), { label: "Calificar", rating: true })).catch(() => {}),
    downloadOf: (videoId) => downloadsByVideo.get(videoId) || null,
    canPrefetch: () => state.hasSources,
    canSendPhone: () => state.phone,
    onSendPhone: (send) => sendToPhone(send),
    onNotice: (message) => { sound.play("select"); ui.toast.show(message); },
    onMove: () => { sound.play("move"); renderHints(); },
    onChange: () => renderHints(),
    onClose: () => { sound.play("back"); renderHints(); },
  }),
  sources: createSources({
    glyphs,
    onPlay: (play) => watch(play),
    // T8-A: «Pedir a la nube» justo esa versión (o, si ya está pedida, su hoja con cuánto falta, «Ver …, ya arranca» y
    // «Esperar a que llegue», RX2-A).
    onAsk: (ask) => askCloud(ask),
    requests: () => state.settings?.realdebrid?.requests || [],
    // RX3-A: la primera vez que sale «↓ Por pedir», «Así funciona» encima de «Versión» (se recuerda en la consola).
    onFirstAsk: () => {
      if (!state.settings || state.settings.learn_debrid_flow) return;
      state.settings.learn_debrid_flow = true;
      api.setSettings({ learn_debrid_flow: true }).catch(() => {});
      setTimeout(() => openMenu(debridFlowMenu(state.settings?.realdebrid?.service)), 600); // que se vea primero lo que la trajo
    },
    onMove: () => { sound.play("move"); renderHints(); },
    onChange: () => renderHints(),
    onClose: () => { sound.play("back"); renderHints(); },
  }),
  login: createLogin({
    onDone: (res, form) => {
      if (form.done) return form.done(res.res, res.values); // el nombre de una lista (Guardado)
      if (loginFrom) loginFrom.done = true;
      if (form.id === "realdebrid") return debridSaved(res);
      if (form.id === "opensubtitles") {
        sound.play("select");
        ui.toast.show("OpenSubtitles conectado", { tone: "success", detail: "Ya salen muchos más subtítulos" });
        return applySettings({ ...state.settings, opensubtitles: res });
      }
      if (form.service) return keysSaved(form, res);
    },
    onMove: () => sound.play("move"),
    onClose: () => { sound.play("back"); renderHints(); returnToMenu(loginFrom); },
    onRemote: (event) => { if (loginFrom) loginFrom.done = true; sound.play("open"); openMenu(debridRemoteMenu(event)); },
  }),
  foryou: createForYou({
    onWatch: (play) => watch(play),
    onTitle: (ref) => openTitle(ref), // una serie nueva: su ficha
    onLaunch: (item) => launch(item),
    onMore: (item) => item.command ? null : openMenu(forYouMenu(item, { trakt: traktLinked() })),
    onFocus: (item) => forYouFocused(item),
    onEdge: () => sound.play("edge"),
    covered: () => !!topOverlay() || ui.sheet.isOpen || ui.launch.visible, // con una capa encima, el mosaico no entra en ambiente
    glyphs, onChange: () => renderHints(),
  }),
  tv: createTv({
    onFocus: () => tvFocused(),
    // Una categoría cambia los canales al primer toque (antes el primero solo la marcaba y parecía trabada).
    onPick: (target, id) => (ui.tv.focusId === id || target?.kind === "filter" ? (ui.tv.focus(id), tvActivate(target)) : ui.tv.focus(id)),
    onRefresh: () => tvRefresh(), // el botón «Buscar canales» del vacío (C4), lo mismo que X
    onOptions: () => handleTv("options"), // MT-B: el botón «Opciones» de la tele, lo mismo que Y
    // En la tele, ↑ desde las pestañas sube a Buscar, Alexa y los controles (como desde el destacado del Inicio).
    outside: () => [ui.status.searchButton, ui.status.runningButton, ui.status.alexaButton, ui.status.padsButton],
  }),
  traktLink: createTraktLink({
    glyphs, onChange: () => renderHints(),
    onMove: () => sound.play("move"),
    onClose: () => { sound.play("back"); renderHints(); returnToMenu(traktFrom); },
  }),
  phoneLink: createPhoneLink({
    glyphs, onChange: () => renderHints(),
    onMove: () => sound.play("move"),
    onClose: () => { sound.play("back"); renderHints(); returnToMenu(phoneFrom); },
  }),
  artPicker: createArtPicker({
    glyphs, onChange: () => renderHints(),
    onMove: () => sound.play("move"),
    onPicked: (target, which, url) => {
      sound.play("select");
      ui.toast.show(`Arte nuevo para ${target.title}`, { tone: "success" });
      loadLibrary();
      if (target.metaId) ui.title.artPicked(target.metaId, which, url); // la ficha abierta debajo toma tu elección ya
      // Y los estantes de Películas y series (Recomendadas, En tendencia…): ya cargados, no se vuelven a pedir y seguían con
      // el póster de siempre (regresión S2). El servidor ya lo aplica a lo que pidan después (foryou._with_art).
      const touched = target.metaId ? pickArt(mediaItems, target.metaId, which, url) : [];
      if (touched.length && url) buildCuration();
      else if (touched.length) fetchMany(touched.map(unkeyOf)).then(buildCuration); // «El de siempre»: se vuelven a pedir
    },
    // C5 (JT-7): no se pudo guardar la elegida: dice qué pasó, que se queda la de ahora, y «Reintentar».
    onPickFailed: (target, err, again) => {
      sound.play("error");
      ui.toast.show(`No pude cambiar el arte de ${target.title}`, failure(retry(again), { err, detail: "Se queda la de ahora" }));
    },
    onClose: () => { sound.play("back"); renderHints(); },
  }),
  // Una lista abierta de Películas y series (una tarjeta: plataforma, premio, estudio, año, tu lista, un género).
  listScreen: createListScreen({
    glyphs,
    onMove: () => sound.play("move"),
    onPick: (item) => openListItem(item),
    // Una lista tuya: «Quitar de esta lista» en Opciones (como mantener el dedo en el iPhone).
    onMore: (item) => openMenu(item.file ? looseMenu(item) : gameMenu(item, { running: state.running, phone: state.phone, switchPrep: state.switchPrep, trakt: traktLinked(),
      list: ui.listScreen.sorter.editable?.where !== "saved" && ui.listScreen.sorter.editable && { ...ui.listScreen.sorter.editable, here: true } })),
    onSort: (screen) => openMenu(listSortMenu(screen)),
    onBatch: () => runCommand({ type: "batch-open" }), // G3-A: «Con las elegidas…»
    onReorder: (screen, ids) => saveOrder(screen.editable, ids), // G4-A: ordenar a mano
    onAdd: () => addToList(ui.listScreen.sorter.editable),
    onTool: (command) => runCommand(command), // SG1: el reloj del Historial, ＋ Nueva lista
    onChange: () => { if (ui.listScreen.sorter.id === "saved") rememberLibraryTab(ui.listScreen.sorter.tabId); renderHints(); },
    onClose: (list) => { sound.play("back"); renderHints(); backFromPerson(list); savedTable().backFromLibrary(list); },
    ratings: (items) => api.forYouRatings(items).then((r) => r.ratings || {}),
    watched: () => api.forYouWatched().then((r) => r.ids || []),
  }),
  // Decide por mí y «Desliza y guarda» (app/decide-screens.js).
  decide: decideScreens.decide,
  // Ajustes a pantalla completa (☰ › Ajustes): el riel de categorías y la lámina de la elegida.
  settings: createSettings({
    load: async () => {
      const [settings, voice] = await Promise.all([api.settings(), api.voiceStatus().catch(() => null)]);
      applySettings(settings);
      return { settings: state.settings, voice, canExit: !!state.canExit };
    },
    onCommand: (command) => runCommand(command),
    onMove: () => { sound.play("move"); renderHints(); },
    onClose: () => { sound.play("back"); renderHints(); },
  }),
  // La página de un juego (Opciones › Ver ficha), como la de producto del Apple TV.
  gamePage: createGamePage({
    onAction: (action, item) => gamePageAction(action, item),
    onShow: (item) => ui.backdrop.show(item.hero || item.image || null, { tone: item.art_tone }),
    onMove: () => { sound.play("move"); renderHints(); },
    onClose: () => { delete document.body.dataset.gamePage; sound.play("back"); restoreBackdrop(); renderHints(); },
  }),
  match: decideScreens.match,
  // Colecciones (como la repisa del iPhone): los premios y las listas famosas, con cuánto llevas.
  showcase: createShowcase({
    // SG-E (9 dic 2026): la saga, si le faltan 1 o 2, como entrada de Explorar (ya no en el Inicio).
    load: async (options) => {
      const [res, saga] = await Promise.all([api.forYouCollections(options), api.saga().catch(() => null)]);
      noteEntries({ saga: saga ?? undefined, collections: res }); // EX-M: lo que trajo también sirve a las filas de Películas y series (a la próxima vuelta)
      entriesSeenAt.collections = Date.now(); // C7: Películas y series ya no las vuelve a pedir en esta media hora
      if (saga) entriesSeenAt.saga = Date.now();
      const entry = state.online === false ? null : sagaEntry(saga?.saga);
      return entry ? { ...res, collections: [...(res.collections || []), entry] } : res;
    },
    glyphs, onChange: () => renderHints(),
    onOpen: (c) => openShowcaseItem(c),
    onMove: () => { sound.play("move"); renderHints(); },
    onClose: () => { sound.play("back"); renderHints(); },
  }),
  // La búsqueda avanzada (como la del iPhone, PA3-A): formato, género, tiempo, época, calificación, fama, dónde verla, país y
  // «Ocultar lo que ya vi». Se abre desde Buscar y desde los botones de Películas y series.
  filter: createFilterPanel({
    preview: (f) => api.forYouFilter(f, false), // FA-1: cuántos y los primeros, en vivo
    onResults: (f, label) => openFilterResults(f, label),
    onChange: () => renderHints(), // la cuenta llegó: el pie dice lo que hace A con ella
    onMove: () => { sound.play("move"); renderHints(); },
    onClose: () => { sound.play("back"); renderHints(); },
  }),
  // Próximos estrenos en vista calendario (como «Sale hoy › el mes» del iPhone).
  calendar: createCalendar({
    load: (month) => api.forYouCalendar(month),
    glyphs,
    onPick: (item) => openTitle(item),
    onEdge: () => { sound.play("edge"); ui.toast.show("El calendario llega hasta dos años"); },
    onChange: () => renderHints(),
    onMove: () => { sound.play("move"); renderHints(); },
    onClose: () => { sound.play("back"); renderHints(); },
  }),
  launch: createLaunchOverlay({ backGlyph: () => glyphs().back, onArt: (shown) => api.launchArt(shown).catch(() => {}), onVisible: () => syncTvCovered() }),
  viewer: createViewer({
    // B regresa a la lista de Capturas, en la que estabas viendo (antes saltaba hasta Inicio).
    onClose: (at) => {
      sound.play("back");
      renderHints();
      const from = captureFrom;
      captureFrom = null;
      if (from) setTimeout(() => { if (!ui.sheet.isOpen && !topOverlay()) { ui.sheet.open(capturesMenu(state.captures || [], { legion: state.legion === true }), { ...from.options, index: from.first + at }); renderHints(); } }, 0);
    },
    onOpenVideo: (item) => openCapture(item),
  }),
  // Un error siempre suena (también los del servidor); su arreglo (OT-3) también se hace con Y, como «Deshacer».
  toast: createToast({ onTone: (tone) => tone === "error" && sound.play("error"),
    bindAction: ({ label, run, duration }) => offerToastAction({ label, button: "options", duration, run }) }),
  arrival: createPhoneArrival(), // PA-1: lo que mandas del iPhone llega con su póster
};

// Inicio (app/home-screen.js): «A continuación», Mi lista y Tus consolas, el destacado que sigue al foco y sus botones.
const { renderHome, loadAiring, homeFocused, homeActivate, handleHome } = createHomeScreen({ state, ui, glyphs, inHome, barFocus, searchDetour,
  getLists: () => mediaLists, getItems: () => mediaItems, traktLinked: () => traktLinked(), renderHints, runCommand, goToSection,
  stepSection, openSearch, openTitle, openMenu, launch: (...args) => launch(...args), loadLibrary, wantConsole: (id) => { wantedConsole = id; } });

// Con el dedo no hay botón B ni ☰: «Atrás» sobre las vistas encima y «Menú» en las pantallas de siempre.
const { back: touchBack, menu: touchMenu } = createTouchBack({ onBack: () => handleAction("back"), onMenu: () => handleAction("menu") });
ui.launch.el.addEventListener("click", () => handleAction("back")); // tocar la pantalla de carga = B

// Misma capa (--z-overlay): lo que va después queda encima. La ficha (y «Versión») van
// después de la lista abierta, ¿Qué vemos?, Tu año y el calendario: A en un póster las deja a la vista.
document.getElementById("app").replaceWith(
  touchBack, touchMenu, ui.backdrop.el, ui.status.el, ui.hero.el, ui.foryou.el, ui.tv.el, ui.home.el, ui.games.el, ui.shelf.el, ui.hints.el, ui.settings.el, ui.search.el, ui.decide.el, ui.match.el, ui.showcase.el, ui.filter.el, ui.gamePage.el, ui.listScreen.el, ui.calendar.el, ui.title.el, ui.sources.el, ui.login.el, ui.traktLink.el, ui.phoneLink.el, ui.artPicker.el, ui.sheet.el, ui.launch.el, ui.arrival.el, ui.viewer.el, ui.toast.el,
);
markFocus(document.body); // «lo enfocado lleva aria-current», en todas las piezas

// ---------------------------------------------------------------- render
const LONG_ROW = 7; // a partir de aquí vale la pena enseñar LT/RT

/**
 * Vistas a pantalla completa, de arriba abajo: la primera abierta recibe los botones y pone el pie
 * (un formulario de clave sobre todo; las fuentes sobre la ficha; la ficha sobre la búsqueda). Una vista
 * nueva se agrega aquí con { handle, hints, isOpen } y ya funciona con el mando.
 */
// Una clave o Trakt desde Ajustes › Cuentas: B regresa a Cuentas (antes caías en Inicio).
let loginFrom = null;
let captureFrom = null; // { options, first }: de qué lista de Capturas vienes
let traktFrom = null;
let phoneFrom = null;

/** ¿Hay un iPhone conectado? Solo entonces la ficha y el menú Y ofrecen «Enviar» y «Descargar en el iPhone». */
async function refreshPhone() {
  try {
    state.phone = !!(await api.companionPhone()).ready;
  } catch {
    state.phone = false;
  }
  refreshSwitchPrep();
}

/** Switch sin emulador: qué juegos de Switch convierte tu Mac y en qué va cada pedido (Opciones del juego y su página). */
async function refreshSwitchPrep() {
  try {
    state.switchPrep = await api.switchPrep();
  } catch {
    return; // una TV sin la lista (o sin red un momento): se queda lo último que se supo
  }
  ui.gamePage.refresh();
}

/** «Enviar al iPhone» / «Descargar en el iPhone»: la consola lo deja en su bandeja y dice, en palabras, qué pasará. */
/** Un video de Capturas, en el reproductor. */
function openCapture(item) {
  return api.openCapture(item.path).catch((err) => ui.toast.show("No pude abrir el video", failure(retry(() => openCapture(item)), { err })));
}

async function sendToPhone({ action, kind, metaId, videoId, title }) {
  // R2-8: el botón «Al iPhone» de la ficha abre las dos opciones (antes eran dos botones casi iguales).
  if (action === "choose") {
    const send = (to) => ({ type: "phone-send", action: to, kind, metaId, videoId, title });
    return openMenu({ title: "Al iPhone", subtitle: title, options: [
      { icon: "phoneSend", label: "Enviar al iPhone", hint: "Se abre allá, listo para ver", command: send("open") },
      { icon: "download", label: "Descargar en el iPhone", hint: "Para verlo sin internet", command: send("download") }] });
  }
  try {
    const res = await api.companionSend(action, kind, metaId, videoId);
    sound.play("select");
    ui.toast.show(res.message);
  } catch (err) {
    sound.play("error");
    ui.toast.show(action === "download" ? "No pude pedir la descarga al iPhone" : "No pude mandarlo al iPhone",
      failure(retry(() => sendToPhone({ action, kind, metaId, videoId, title })), { err }));
    refreshPhone(); // si ya no hay iPhone, las opciones se van
  }
}
/** Una clave de Para ti guardada (o quitada): Cuentas al día y Para ti se vuelve a pedir. */
async function keysSaved(form, status, { removed = false } = {}) {
  sound.play("select");
  if (form.service === "onedrive") { // su propio estado (no el de Para ti)
    ui.toast.show(removed ? "Quité la clave de OneDrive" : "Clave de OneDrive guardada · Ahora conéctalo", { tone: "success" });
    applySettings({ ...state.settings, onedrive: status }); // Ajustes › Cuentas se repinta en su lugar
    return renderHints();
  }
  ui.toast.show(removed ? `Quité la clave de ${form.label}` : `${form.label} guardada · Explorar se actualiza`, { tone: "success" });
  applySettings({ ...state.settings, trakt: status.trakt, para_ti: status }); // Ajustes › Cuentas se repinta en su lugar
  ui.foryou.load({ force: true });
  renderHints();
}

/** Real-Debrid conectada (pegada en la TV o desde un celular tras «Usar»): Cuentas se repinta en su lugar. */
function debridSaved(res) {
  sound.play("select");
  ui.toast.show(`${res?.name || "Real-Debrid"} conectada`, { tone: "success", detail: res?.user ? `Cuenta ${res.user}` : "" });
  api.settings().then(applySettings).catch(() => {});
  renderHints();
}

/** Conectar tu nube (la de `service` o la que usas): su formulario y su clave, que la consola prueba antes de guardar.
 *  `change`: ya conectada, «Cambiar la clave de …» (AJ-11). */
const debridLogin = (service, change = false) => {
  const form = debridForm(service || state.settings?.realdebrid?.service, { change });
  return { ...form, submit: (values, signal) => api.debridKey(values.token.trim(), signal, form.remote) };
};

/** Escribir una clave con el teclado en pantalla (o pegarla con Ctrl+V). */
function keysForm(service) {
  const form = KEY_FORMS[service];
  return { ...form, id: service, missing: service === "trakt" ? "Escribe el Client ID." : "Escribe la clave.",
    submit: (values, signal) => (service === "onedrive" ? api.onedriveClient(values.id.trim(), signal)
      : api.forYouKeys(service, form.fields.map((f) => values[f.name].trim()), signal)) };
}

function returnToMenu(from) {
  if (!from?.context) return;
  setTimeout(() => { // onDone llega justo después de cerrar: si conectaste, no se reabre el menú viejo
    if (from.done || ui.sheet.isOpen || topOverlay()) return;
    ui.sheet.open(from.context.menu, { index: from.context.index, stack: from.context.stack });
    renderHints();
  }, 0);
}
let menuBusy = null; // { until }: una opción del menú todavía corriendo (ver sheet.onCommand)
// La ficha va antes que la lista abierta: un título abierto desde una lista queda encima, y B regresa a la lista.
const OVERLAYS = [ui.viewer, ui.login, ui.traktLink, ui.phoneLink, ui.artPicker, ui.sources, ui.title, ui.listScreen, ui.match, ui.decide, ui.showcase, ui.filter, ui.gamePage, ui.calendar, ui.search, ui.settings];
/** De la de más arriba a la de más abajo. Buscar eligiendo una ficha («Agregar» a una lista tuya) va encima de la lista abierta. */
/** I3 (ronda 1): Ajustes abierto desde el menú con otra capa abierta (la ficha) va encima de ella, no detrás: se pone en el
 *  DOM justo después de esa capa y, mientras siga abierto, la precede en el orden. Al cerrarlo regresa a su lugar. */
let settingsOver = null;
const openSettingsView = ui.settings.open;
ui.settings.open = (...args) => {
  const below = topOverlay();
  if (below && below !== ui.settings) { settingsOver = below; below.el.after(ui.settings.el); }
  return openSettingsView(...args);
};
function overlays() {
  let list = ui.search.isPicking ? [ui.search, ...OVERLAYS] : OVERLAYS;
  if (settingsOver && ui.settings.isOpen && list.includes(settingsOver)) {
    list = list.filter((view) => view !== ui.settings);
    list.splice(list.indexOf(settingsOver), 0, ui.settings);
  }
  return list;
}
const topOverlay = () => overlays().find((view) => view.isOpen) ?? null;

/** Qué hay al frente, para el control del iPhone: la pantalla, si hay un campo de texto («Escribir»), la sección y la
 *  leyenda del pie ({acción: texto}, para rotular sus botones como la tele). Solo se manda si cambió. */
let reportedUi = "";
let shownLegend = [];
const renderLegend = ui.hints.render;
// AR-1/AR-2: lo aprendido no se dibuja (offscreen), pero sigue en la leyenda para el control del iPhone.
ui.hints.render = (list) => { list = retireHints(list, glyphs(), learner.ids()); shownLegend = list; return renderLegend(list); };
// Cada pantalla completa o panel, con su nombre para el iPhone. Antes solo se contaban cinco: con Ajustes, una lista, la página
// de un juego o «Versión» encima de la ficha, el control decía la sección (o la ficha) de atrás y su tarjeta enseñaba lo
// enfocado detrás (13 dic 2026: «a veces el control no refleja lo que está en la TV»).
const SCREEN_OF = new Map([[ui.viewer, "viewer"], [ui.login, "login"], [ui.traktLink, "trakt-link"], [ui.phoneLink, "phone-link"],
  [ui.artPicker, "art-picker"], [ui.sources, "sources"], [ui.title, "title"], [ui.listScreen, "list"], [ui.match, "match"],
  [ui.decide, "decide"], [ui.showcase, "showcase"], [ui.filter, "filter"], [ui.gamePage, "game-page"], [ui.calendar, "calendar"],
  [ui.search, "search"], [ui.settings, "settings"]]);
function reportUi() {
  const searching = ui.search.isOpen && !ui.filter.isOpen; // la búsqueda avanzada abierta desde Buscar va encima (M10)
  const textField = searching || ui.login.isOpen;
  const top = topOverlay();
  const screen = ui.login.isOpen ? "login" : searching ? "search" : ui.sheet.isOpen ? "menu"
    : top ? SCREEN_OF.get(top) ?? "overlay" : state.section;
  const body = { screen, text_field: textField, section: SECTIONS.find((s) => s.id === state.section)?.title ?? null,
    legend: legendOf(shownLegend, glyphs()), focus: focusOf(screen) };
  const key = JSON.stringify(body);
  if (key === reportedUi) return;
  reportedUi = key;
  api.uiState(body).catch(() => { reportedUi = ""; });
}

/** Lo enfocado, para la tarjeta del control del iPhone (CT-A, Fernando, 26 nov 2026): nombre, imagen, de qué es y su IMDb.
 *  Con un panel o el menú encima, nada (el control enseña lo de ese panel). */
function focusOf(screen) {
  // Con otra pantalla encima (Ajustes, una lista, «Versión»…), nada: lo enfocado de atrás no es lo que ves.
  const item = screen === "title" ? ui.title.current : topOverlay() || ui.sheet.isOpen ? null
    : inForYou() ? ui.foryou.current ?? null : current();
  const title = item?.title || item?.name;
  if (!title) return null;
  const meta = [item.meta_id, item.imdb, item.id].find((v) => typeof v === "string" && /^tt\d+/.test(v)) ?? null;
  return { title: String(title).slice(0, 80), image: item.poster || item.image || null, kind: item.kind || null, id: meta,
    detail: String(item.subtitle || item.year || "").slice(0, 80) || null, watchable: isWatchable(item) || !!meta };
}

/** «Escribir» del control del iPhone: al campo con foco (un formulario o la búsqueda); sin campo, abre la búsqueda. */
function remoteText(text, submit, replace = false) {
  if (ui.login.isOpen) replace ? ui.login.setText(text) : [...text].forEach((char) => ui.login.type(char));
  else if (ui.search.isOpen) replace ? ui.search.setText(text) : [...text].forEach((char) => ui.search.type(char));
  else if (text) openSearch(text);
  // Enter en un formulario; en la búsqueda solo lleva a los resultados (nunca abre uno: eso lo decide A o el pad).
  if (submit) ui.login.isOpen ? ui.login.type(String.fromCharCode(10)) : ui.search.submit();
  renderHints();
}

// Al control del iPhone le basta saber qué hay al frente con ~300 ms de retraso: se junta lo que cambió en ese rato y se
// manda lo último, no casi en cada tecla (V10, 10 nov 2026; con el mando salía un POST por cada paso que cambiaba la leyenda).
// Sin reiniciar la espera: aunque sigas moviéndote, el iPhone se entera a lo mucho 300 ms tarde.
const REPORT_UI_WAIT = 300;
let reportUiTimer = 0;
function reportUiSoon() {
  if (reportUiTimer) return;
  reportUiTimer = setTimeout(() => { reportUiTimer = 0; reportUi(); }, REPORT_UI_WAIT);
}
/** CC (13 dic 2026: «el control no refleja lo que está en la TV»): tras una tecla del iPhone se cuenta al momento, sin los
 *  300 ms (el iPhone espera esa respuesta en /api/companion/now?since=), y otra vez al asentarse (una ficha que se abre). */
function reportUiNow() {
  clearTimeout(reportUiTimer);
  reportUiTimer = 0;
  reportUi();
  reportUiSoon();
}

// P1 (ronda 1): TV en vivo suelta su señal mientras algo la tapa: una pantalla completa (Ajustes, la ficha, Buscar…), y
// desde la ronda 2 (C2) también un menú (☰, Y) o la pantalla de carga; antes el video seguía decodificándose debajo.
function syncTvCovered(overlay = topOverlay()) {
  ui.tv.setCovered(!!overlay || ui.sheet.isOpen || ui.launch.visible);
}

function renderHints() {
  reportUiSoon(); // después de pintar el pie (con su leyenda) y de que te detengas
  const g = glyphs();
  // Te moviste después de ocultar algo: Y ya no deshace, así que el aviso deja de decirlo.
  if (state.undoHide && !canUndoHide()) { state.undoHide = null; ui.toast.dismiss(); }
  if (settingsOver && !ui.settings.isOpen) { ui.hints.el.after(ui.settings.el); settingsOver = null; } // Ajustes vuelve a su lugar (C6: justo después del pie, como al armar; Buscar puede haberse movido)
  const overlay = topOverlay();
  document.body.dataset.overlay = ui.sheet.isOpen || overlay ? "true" : "false";
  syncTvCovered(overlay);
  // Con el dedo, «Menú» también sobre las vistas que lo usan (una lista: Ordenar y filtrar; la ficha y Fuentes: ☰): antes solo
  // salía «Atrás» y «Filtrar» no tenía camino táctil (regla de las cuatro superficies).
  // I9 (ronda 1): «Versión» es un panel encima de la ficha: ahí «Menú» no va (sistema-de-diseno.md § 5: solo sin nada encima).
  document.body.dataset.overlayMenu = !ui.sheet.isOpen && [ui.listScreen, ui.title].includes(overlay) ? "true" : "false";
  // Lo que va encima también lleva tres pistas como mucho (capHints: deja de dibujar «Atrás» y «Volver a…» primero).
  if (!ui.sheet.isOpen && overlay) return ui.hints.render(capHints(overlay.hints(g), g));
  if (inForYou() && !ui.sheet.isOpen) return ui.hints.render(capHints(ui.foryou.hints(g), g));
  if (inTv() && !ui.sheet.isOpen) {
    return ui.hints.render(tvHints(g, ui.tv.current, {
      empty: ui.tv.empty, failed: ui.tv.failed, categories: ui.tv.categories, atStart: ui.tv.atStart, onAir: ui.tv.onAir,
      running: state.running?.managed && state.running.live ? state.running : null,
      mine: String(ui.tv.current?.channel?.id || "").startsWith("mine:"),
      tv: document.documentElement.dataset.layout === "tv",
      open: state.running?.title ?? null,
    }));
  }
  if (inGames() && !ui.sheet.isOpen) {
    const target = ui.games.current;
    return ui.hints.render(gamesHints(g, target && { ...target, focusId: ui.games.focusId }, { showAll: ui.games.showAll }));
  }
  if (inHome() && !ui.sheet.isOpen) {
    const target = ui.home.current;
    const item = target?.item;
    return ui.hints.render(homeHints(g, target, {
      running: state.running?.managed ? state.running : null,
      primary: item && primaryLabel(item, state.running?.id),
      alt: item && altLabel(item),
      sections: visibleSections(state.allRows).length,
      // El destacado enseña sus botones (A, X, Y) también con un renglón enfocado: enseña ese renglón.
      // Lo de arriba sigue al foco en todas las filas (D4-B) y enseña sus botones: el pie no los repite.
      onScreen: !onBar(ui.home.focusId),
      open: state.running?.title ?? null, // PL-A: «Volver a …» con lo abierto enfocado en la barra
      jump: ui.home.nextRow ?? (ui.home.focusId.split(":")[0] !== "card" ? "Arriba" : null),
      cue: ui.home.cueShown,
    }));
  }
  const { r, c } = state.focus;
  const item = itemAt(state.rows, r, c);
  ui.hints.render(footerHints(glyphs(), {
    primary: item && primaryLabel(item, state.running?.id),
    alt: item && altLabel(item),
    sheetOpen: ui.sheet.isOpen,
    adjustable: ui.sheet.adjustable,
    inert: ui.sheet.inert,
    atHome: !r && !c,
    atTop: !r,
    longRow: (state.rows[r]?.items.length ?? 0) >= LONG_ROW,
    groups: state.section === "media" && state.rows.some((row) => row.group),
    stage: state.section === "media" ? stageSide(state.rows[r], c) : null,
    running: state.running?.managed ? state.running : null,
    rows: state.rows.length,
    heroButtons: !!item && ui.hero.buttonsShown, // el héroe enseña los botones de lo enfocado (si caben enteros; si no, el pie)
    options: !!item && !ui.hero.buttonsShown && item.source !== "genre" && item.source !== "collection" && item.source !== "coming",
    kinds: state.section === "media" ? (kindFocus != null ? "on" : r === 0 ? "above" : null) : null, // T5
    kindAction: kindAction(), // D5-A: «Mostrar» en una pestaña; en un ícono, su nombre («Guardado»)
    status: kindFocus == null && item?.state_big ? item.state_label : null, // T9: el estado de un pedido, con palabras
    remind: item?.source === "coming" && item.coming.imdb ? remindAction(item) : null, // EN5: la campana, con Y
    retry: state.section === "media" && !state.rows.length && curationFailed, // el error de Películas y series: A reintenta
  }));
}

function setFocus(r, c, { silent = false, edge = null, repeat = false } = {}) {
  const next = clampFocus(state.rows, r, c);
  const moved = next.r !== state.focus.r || next.c !== state.focus.c;
  // Al final de la fila: rebota y suena solo en la pulsación, no en cada repetición al mantener.
  if (!moved && edge && !silent && !repeat) {
    ui.shelf.bump(edge);
    sound.play("edge");
  }
  state.focus = next;
  const rowId = state.rows[next.r]?.id;
  const seedFocused = state.rows[next.r]?.items[next.c]?.seed;
  if (seedFocused) chooseBecause(seedFocused); // «Porque viste»: moverte por tus títulos cambia lo relacionado
  if (rowId) state.memory[rowId] = next.c;
  ui.shelf.setFocus(next.r, next.c);
  if (moved || silent) {
    const item = current();
    preloadAround(next.r, next.c);
    ui.hero.update(item, glyphs(), { runningId: state.running?.id });
    // El fondo a pantalla completa, del ancho de la pantalla (el original de metahub o de Steam pesaba hasta ~8 MB ya abierto).
    // Sin el póster desenfocado de respaldo (Fernando, 11 nov 2026: deshace T10; el fondo es el arte horizontal del título).
    ui.backdrop.show(sized(item?.hero || item?.image, innerWidth), { poster: !!item && !item.hero, pixel: !!item?.extra?.hero_lowres,
      tone: item?.art_tone });
    const count = state.rows[next.r]?.items.length ?? 1;
    ui.backdrop.parallax(count > 1 ? next.c / (count - 1) : 0);
  }
  if (moved && !silent) sound.play("move");
  renderHints();
}

/** Diagnóstico de la entrada (entrada.log en la consola): se junta y se manda cada 2 s. Para encontrar de dónde salen
 *  toques repetidos o un stick que «se pega» (lo que llega del mando, las teclas y lo que se disparó, con el foco). */
const traced = [];
function traceInput(entry) {
  if (traced.length < 400) traced.push(entry);
}
setInterval(() => {
  if (!traced.length) return;
  api.traceInput(traced.splice(0)).catch(() => {});
}, 2000);

/** Lo que el héroe enseñará al moverte (logo y fondo de las vecinas y de la fila de abajo), pedido antes: así el título
 *  estilizado ya está cuando llegas (antes se pedía al enfocarlo y una serie nueva tardaba en verse). */
const preloaded = new Set();
const decoded = []; // las últimas imágenes precargadas, ya decodificadas
const DECODED_KEEP = 16;
function preloadAround(r, c) {
  const rows = state.rows || [];
  // Las de adelante, la de atrás (volver un paso también es instantáneo) y el principio de la fila de abajo.
  [...(rows[r]?.items.slice(c + 1, c + 5) || []), ...(rows[r]?.items.slice(Math.max(0, c - 1), c) || []),
    ...(rows[r + 1]?.items.slice(0, 3) || [])].forEach(warmArt);
}

/** El logo y el fondo de un título, descargados y decodificados de antemano (fuera del hilo principal): pintar un fondo
 *  grande sin decodificar lo hacía dentro del cuadro (48 ms al avanzar el carrusel de Destacados). Las últimas imágenes se
 *  conservan para que no se pierda lo decodificado. */
function warmArt(item) {
  for (const url of [item?.extra?.logo && trimmedLogo(item.extra.logo), sized(item?.hero, innerWidth)]) {
    if (!url || preloaded.has(url)) continue;
    if (preloaded.size > 400) preloaded.clear();
    preloaded.add(url);
    const img = new Image();
    img.decoding = "async";
    img.src = url;
    img.decode().catch(() => {});
    decoded.push(img);
    if (decoded.length > DECODED_KEEP) decoded.shift();
  }
}

// El toque que cambia del mando (o el teclado) al dedo solo enfoca: lo enfocado lo eligió el mando, no tú, y tocar el
// destacado abría el juego al instante.
let touchSince = 0;
const justTouched = () => performance.now() - touchSince < 800;

function setModality(modality) {
  if (state.modality === modality) return;
  if (modality === "touch") touchSince = performance.now();
  state.modality = modality;
  if (modality !== "touch") state.lastPhysical = modality;
  document.body.dataset.input = modality;
  storage.set("orbital.modality", modality);
  renderSections();
  if (inHome()) renderHome(); // los botones del destacado y de las consolas cambian de glifo
  if (inGames()) renderGames();
  ui.foryou.setGlyphs(glyphs()); // el selector X · Mosaico | Listas y los botones de la ficha
  ui.tv.setGlyphs(glyphs()); // LB RB a los lados de las categorías
  ui.hero.update(current(), glyphs(), { immediate: true, runningId: state.running?.id });
  renderHints();
}

/** MT-B (Fernando, 11 dic 2026: «cuando tenga un HDMI conectado, que tenga el modo pantalla completa, y cuando no, el modo
 * handheld; y una cosita en Ajustes»): `data-layout` en la raíz (core/layout.js). Al conectar o quitar el HDMI la ventana cambia
 * de tamaño y, en Automático, se vuelve a decidir. */
function applyLayout() {
  const mode = state.settings?.display_mode || storage.get("orbital.display_mode", "auto"); // al arrancar, el último elegido
  const layout = layoutFor(mode, screen.width, screen.height); // la pantalla: una ventana sin pantalla completa cambiaba el modo
  if (document.documentElement.dataset.layout === layout) return;
  document.documentElement.dataset.layout = layout;
  ui.shelf.relayout(); // Películas y series: póster en la mano, panorámica en la tele
  if (state.section === "media" && state.rows?.length) ui.shelf.setRows(state.rows, emptyFor("media"));
  // Los textos que se ajustan a su caja (fitLine), el teclado, las hojas: se vuelven a medir con los tamaños del modo nuevo.
  // No hace bucle: el siguiente applyLayout ve el mismo modo y sale.
  requestAnimationFrame(() => dispatchEvent(new Event("resize")));
  // M1 (ronda 1): las pantallas que se acomodan distinto en cada modo (TV en vivo, la ficha) se enteran y se vuelven a pintar.
  dispatchEvent(new Event("layoutchange"));
  if (state.libraryLoaded && inHome()) renderHome(); // las anchas sin escena: la foto de su consola solo en la tele (card.js)
}
applyLayout(); // al arrancar, antes de que lleguen los ajustes

/** Ajustes que cambian la interfaz: tamaño del texto, márgenes de la TV, movimiento, sonido. */
function applySettings(settings) {
  // Una respuesta ilegible o vacía no regresa todo a los valores de fábrica: se queda lo que había.
  const known = ["audio", "text_size", "safe_area", "sounds", "quality"];
  if (!settings || typeof settings !== "object" || !known.some((key) => key in settings)) return;
  const rowChanged = (state.settings?.cloud_row_hidden || 0) !== (settings.cloud_row_hidden || 0); // «Ocultar esta fila»
  // La cuenta de lo aprendido que todavía no se guarda manda sobre la que trae el servidor (BR-C).
  if (learner.pending && state.settings?.[LEARN_SETTING]) settings = { ...settings, [LEARN_SETTING]: state.settings[LEARN_SETTING] };
  state.settings = settings;
  showLearned();
  const root = document.documentElement;
  root.dataset.textSize = settings.text_size || "normal";
  root.style.setProperty("--safe-area", `${settings.safe_area ?? 4}`);
  root.dataset.motion = settings.reduce_motion ? "reduce" : "full";
  storage.set("orbital.display_mode", settings.display_mode || "auto");
  applyLayoutSoon();
  sound.enabled = settings.sounds !== false;
  if (state.libraryLoaded) ui.hero.update(current(), glyphs(), { immediate: true, runningId: state.running?.id });
  if (inGames()) renderGames(); // los ajustes pueden cambiar glifos y textos
  ui.settings.update({ settings }); // Ajustes abierto: el valor nuevo se ve en su lugar
  warnDebridExpiry(settings);
  if (rowChanged && state.libraryLoaded) buildCuration();
}

/** I9 (ronda 2): «Modo de pantalla» se elige pasando por sus opciones con Enter; cada cambio de modo rearma toda la pantalla, así
 *  que de Tele a Automático se pasaba por «En la mano». Con Ajustes abierto, el modo se aplica cuando dejas de cambiarlo (un
 *  momento quieto); fuera de Ajustes (al arrancar, desde el iPhone), al instante. */
let layoutTimer = 0;
function applyLayoutSoon() {
  clearTimeout(layoutTimer);
  if (!ui.settings?.isOpen) return applyLayout();
  // M·B8 (ronda 3): mientras espera, el renglón de «Modo de pantalla» dice «Se aplica en un momento…».
  const mode = state.settings?.display_mode || "auto";
  ui.settings.update({ layoutPending: layoutFor(mode, screen.width, screen.height) !== document.documentElement.dataset.layout });
  layoutTimer = setTimeout(() => { applyLayout(); ui.settings.update({ layoutPending: false }); }, tokenMs("--duration-layout-settle"));
}

/** Cuando la pantalla de arranque ya se fue (se desvanece un rato después de boot.finish). */
function afterBoot(fn, tries = 40) {
  if (!boot.waiting) return fn();
  if (tries > 0) setTimeout(() => afterBoot(fn, tries - 1), tokenMs("--duration-brand-fade"));
}

/** T8-A: «Pedir a la nube» justo esa versión (o, si ya está pedida, su hoja con cuánto falta, RX2-A). */
async function askCloud(ask) {
  if (ask.known) {
    ui.sources.close();
    return runCommand({ type: "rd-request-menu", hash: ask.known.hash, instead: ask.instead || null });
  }
  try {
    const res = await api.stremioRequest({ kind: ask.kind, id: ask.id, video: ask.video_id || ask.id, title: ask.title, hash: ask.hash });
    sound.play("select");
    ui.toast.show(`Le pedí ${ask.title || "esto"} a la nube`, { tone: "success", detail: res?.availability?.detail || "Te aviso cuando esté" });
    api.settings().then(applySettings).catch(() => {});
    ui.sources.close();
  } catch (err) {
    sound.play("error");
    ui.toast.show(`No pude pedir ${ask.title || "esto"} a la nube`, failure(retry(() => askCloud(ask)), { err }));
  }
}

/** VE1-A: el aviso de que tu Real-Debrid vence (14, 3 y 0 días), una vez por fecha; «Renovar» abre tu cuenta (dice cómo).
 *  El ámbar de Ajustes y Cuentas sigue igual. */
function warnDebridExpiry(settings) {
  // Solo con Orbital a la vista: durante el arranque se iba debajo de la pantalla de inicio, y detrás de un juego o un video
  // nadie lo lee. Se vuelve a intentar al terminar de arrancar y al regresar de lo que estaba abierto.
  if (!settings || boot.waiting || !state.libraryLoaded || state.running || document.hidden) return;
  const notice = debridExpiryNotice(settings.realdebrid, settings.rd_expiry_notice);
  if (!notice) return;
  settings.rd_expiry_notice = notice.key; // ya salió: no se repite aunque lleguen otros ajustes antes de guardarse
  api.setSettings({ rd_expiry_notice: notice.key }).catch(() => {});
  const duration = tokenMs("--duration-notice-long"); // se lee entero
  ui.toast.show(notice.message, { tone: "warn", detail: notice.detail, duration,
    ...offerToastAction({ label: "Renovar", button: "options", duration, run: () => runCommand({ type: "rd-account" }) }) });
}

/** La acción de un aviso, con las cuatro superficies: con el dedo o el mouse se toca; con el mando o el teclado, el botón
 *  que el aviso enseña a su lado (☰ / M) la hace mientras el aviso está a la vista. Antes solo se podía tocar. */
function offerToastAction({ label, button, duration, run }) {
  const action = { button, run, until: Date.now() + duration };
  state.toastAction = action;
  // I3 (ronda 2): mientras el aviso tiene ese botón, el «···» de lo de atrás no enseña el mismo glifo (Y haría lo del aviso).
  const owns = () => { document.body.dataset.toastOwns = state.toastAction === action ? button : ""; };
  owns();
  setTimeout(() => { if (state.toastAction === action) state.toastAction = null; owns(); }, duration);
  const press = () => { if (state.toastAction === action) state.toastAction = null; owns(); run(); };
  return { action: { label, glyph: state.modality === "touch" ? "" : glyphs()[button], onPress: press } };
}

/** F3 · los avisos de la primera vez (como `LearnCoach` del iPhone): espera un momento a que veas la pantalla y, si sigue
 *  ahí (`still`), dice qué hace. «Saltar avisos» con Y (o tocándolo) los apaga todos; se cierra solo. */
function offerCoach(id, still, { used = false } = {}) {
  setTimeout(() => {
    const coach = coachFor(id, state.settings, { used });
    if (!coach || !still() || boot.waiting || state.running || document.hidden || ui.sheet.isOpen) return;
    coached();
    state.settings[coach.key] = true; // ya salió: no se repite aunque lleguen otros ajustes antes de guardarse
    api.setSettings({ [coach.key]: true }).catch(() => {});
    const duration = tokenMs("--duration-notice-long");
    ui.toast.show(coach.title, { tone: "info", detail: coach.detail, duration,
      ...offerToastAction({ label: "Saltar avisos", button: "options", duration, run: () => {
        state.settings.coach_off = true;
        api.setSettings({ coach_off: true }).catch(() => {});
        ui.toast.show("Ya no salen avisos", { detail: "Vuelven en Ajustes › Aprende" });
      } }) });
  }, tokenMs("--duration-coach-wait"));
}

/** BR-C: al subir a la barra de arriba (Buscar, lo abierto, Alexa, los controles) LB/RB asoman; moverse dentro de ella, no. */
let wasOnBar = false;
function barFocus(on) {
  if (on && !wasOnBar) peekSections();
  wasOnBar = on;
}

/** AR-2: llegar a la lupa con las flechas y A es el camino largo: la tecla de Buscar se olvida y vuelve a verse. */
function searchDetour() {
  if (keyAction === "select") learner.forget("search");
}

/** Ajustes › Aprende › «Volver a ver los avisos»: desde cero, como el iPhone. */
function resetCoach() {
  // BR-C/AR: también los atajos aprendidos (LB/RB, B, ↕, la tecla de Buscar) vuelven a verse.
  Object.assign(state.settings, COACH_RESET, LEARN_RESET);
  api.setSettings({ ...COACH_RESET, ...LEARN_RESET }).catch(() => {});
  showLearned();
  renderHints();
  ui.toast.show("Los avisos vuelven a salir", { tone: "success", detail: "Uno a la vez, la primera vez que entres a cada cosa" });
}

/** ¿En la pantalla de la consola (sin tele)? La de la Legion Go es 16:10 y una tele 16:9. Ahí las frases para Alexa junto a
 *  cada título sobran (estás con el mando en la mano): solo queda el botón de Alexa arriba a la derecha. */
function onTheDevice() { return document.documentElement.dataset.layout !== "tv"; } // MT-B: el mismo modo de pantalla
addEventListener("resize", () => { // conectaste (o quitaste) la tele: un solo aviso para el modo y lo que depende de él
  const before = document.documentElement.dataset.layout;
  applyLayout();
  if (document.documentElement.dataset.layout !== before && state.settings) applySettings(state.settings);
});

// ---------------------------------------------------------------- Inicio
/** Para ti, Inicio y Juegos tienen su propia vista; las demás secciones, héroe + filas. */
function renderView() {
  document.body.dataset.view = inForYou() ? "foryou" : inTv() ? "tv" : inHome() ? "home" : inGames() ? "games" : "rows";
  // El héroe y las filas (Películas y series) se estacionan fuera de su sección: conservan su layout y volver a ellas ya no
  // lo arma desde cero dentro del botón (24 ms con 1.253 objetos). base.css · .is-parked
  const rows = document.body.dataset.view === "rows";
  ui.hero.el.classList.toggle("is-parked", !rows);
  ui.shelf.el.classList.toggle("is-parked", !rows);
  if (rows) paintMediaKinds();
  if (inForYou()) {
    ui.foryou.show();
    offerCoach("explore", () => inForYou() && !ui.title.isOpen && !ui.search.isOpen);
  } else ui.foryou.hide();
  if (inTv()) ui.tv.show();
  else ui.tv.hide();
  if (inHome()) {
    ui.home.show();
    renderHome();
  } else {
    ui.home.hide();
  }
  if (inGames()) {
    ui.games.show();
    renderGames();
  } else {
    ui.games.hide();
  }
}

// ---------------------------------------------------------------- Para ti
/** El fondo toma el color de la sugerencia enfocada y su luz se acerca a ella (como en el Inicio). */
function forYouFocused(item) {
  if (!inForYou()) return;
  if (item) ui.backdrop.show(item.hero || item.image || null, { tone: item.art_tone });
  const node = document.querySelector(".foryou-mosaic__tile.is-focused");
  if (node) {
    const r = node.getBoundingClientRect();
    ui.backdrop.light((r.left + r.width / 2) / innerWidth, (r.top + r.height / 2) / innerHeight);
  }
  renderHints();
}

/** Botones en Para ti: la vista se queda con lo suyo (moverse, A, X, Y); lo demás, como en todas. */
function handleForYou(action, { repeat = false } = {}) {
  const handled = ui.foryou.handle(action === "home" ? "back" : action, { repeat });
  if (handled === true) {
    if (["up", "down", "left", "right"].includes(action)) sound.play("move");
    else if (action === "pageleft" || action === "pageright") sound.play("open");
    return renderHints();
  }
  if (handled === "edge") { if (!repeat) sound.play("edge"); return; }
  if (handled === "exit") return goToSection("home", 1);
  switch (action) {
    case "prevsection": return stepSection(-1);
    case "nextsection": return stepSection(1);
    case "search": return openSearch();
    case "menu": return openMenu(mainMenu({ running: state.running, hiddenCount: state.hidden, canExit: state.canExit, alexa: state.alexa, glyphs: glyphs() }));
    case "refresh": return ui.foryou.load({ force: true });
  }
}

// ---------------------------------------------------------------- Juegos
let wantedConsole = null; // desde el Inicio (A sobre una consola): entrar justo a esa

function renderGames() {
  ui.games.render(state.allRows, { glyphs: glyphs(), runningId: state.running?.id, consoleId: wantedConsole });
  wantedConsole = null;
}

/** La ficha (dentro de Juegos) muestra el juego enfocado; el fondo toma su color (luz de ambiente). */
/** Entraste a una consola en Juegos: su tarjeta de Inicio deja de anunciar lo nuevo. */
function consoleOpened(id) {
  const row = id && state.allRows.find((r) => r.id === id);
  if (!row || !row.items.some((i) => i.new && (i.added ?? Infinity) > (row.opened ?? 0))) return;
  row.opened = Date.now() / 1000;
  api.consoleOpened(id).catch(() => {});
}

function gamesFocused(target) {
  if (!inGames()) return;
  consoleOpened(ui.games.console?.id);
  const item = target?.item ?? target?.console?.last ?? null;
  // Al ancho de la pantalla, como el Inicio: entera (hasta 2560 px) tardaba más y su tono se sacaba de ella, no de la copia chica.
  if (item) ui.backdrop.show(sized(item.hero || item.image, innerWidth) || null, { tone: item.art_tone });
  const node = document.querySelector(`.games [data-focus-id="${ui.games.focusId}"]`);
  if (node) {
    const r = node.getBoundingClientRect();
    ui.backdrop.light((r.left + r.width / 2) / innerWidth, (r.top + r.height / 2) / innerHeight);
  }
  renderHints();
}

/** La página de un juego, con los demás de su consola en el orden de Juegos. */
function openGamePage(item) {
  if (!item) return;
  const home = gameConsoles(state.allRows).find((c) => consoleGames(state.allRows, c.id).some((g) => g.id === item.id));
  const list = home ? consoleGames(state.allRows, home.id, "recent") : [item];
  sound.play("open");
  document.body.dataset.gamePage = "true"; // lo de atrás se esconde: solo queda el arte del juego (game-page.css)
  ui.gamePage.open(item, list, { glyphs: glyphs(), runningId: state.running?.id, consoleName: home?.name || "",
    prepOf: (it) => switchPrepOf(it, state.switchPrep) });
  refreshSwitchPrep(); // lo que tu Mac lleva, al día al abrir la página
  renderHints();
}

function gamePageAction(action, item) {
  if (!item) return;
  if (action === "options") return openMenu(gameMenu(item, { running: state.running, phone: state.phone, switchPrep: state.switchPrep, trakt: traktLinked(), page: true }));
  if (action === "alt") {
    const alt = alternativeRunner(item);
    return alt ? launch(item, alt.id) : sound.play("error");
  }
  return launch(item);
}

/** Al cerrar una página encima, el fondo vuelve a lo enfocado de la sección. */
function restoreBackdrop() {
  if (inGames()) gamesFocused(ui.games.current);
  else if (inHome()) homeFocused(ui.home.current);
}

function gamesActivate(target, action = "select") {
  if (!target) return;
  if (target.kind === "filter") { sound.play("select"); return ui.games.setFilter(target.value); }
  // A en una consola: la elige y baja a sus juegos (si ya era la elegida, solo baja).
  if (target.kind === "rail") { if (!ui.games.switchTo(target.console.id)) handleGames("down"); sound.play("open"); return renderHints(); }
  const item = target.item;
  if (action === "options") return openMenu(gameMenu(item, { running: state.running, phone: state.phone, switchPrep: state.switchPrep, trakt: traktLinked() }));
  if (action === "alt") {
    const alt = alternativeRunner(item);
    if (alt) return launch(item, alt.id);
    return sound.play("error");
  }
  return launch(item);
}

/** Botones en Juegos: moverse (spatial), LT/RT cambian de consola, A/X/Y sobre lo enfocado. */
function handleGames(action, { repeat = false } = {}) {
  const moved = ui.games.handle(action === "home" ? "back" : action, { repeat });
  if (moved === true) {
    sound.play(action === "pageleft" || action === "pageright" ? "open" : "move");
    return renderHints();
  }
  if (moved === "edge") return;
  if (moved === "exit") return goToSection("home", -1);
  const target = ui.games.current;
  switch (action) {
    case "select": return gamesActivate(target, "select");
    case "alt": return gamesActivate(target, "alt");
    case "options":
      if (target?.kind === "game") return gamesActivate(target, "options");
      return sound.play("error");
    case "prevsection": return stepSection(-1);
    case "nextsection": return stepSection(1);
    case "search": return openSearch();
    case "menu": return openMenu(mainMenu({ running: state.running, hiddenCount: state.hidden, canExit: state.canExit, alexa: state.alexa, glyphs: glyphs() }));
    case "refresh": return loadLibrary({ refresh: true });
  }
}

// ---------------------------------------------------------------- datos
function renderSections() {
  ui.status.setSections(visibleSections(state.allRows), state.section, searchGlyphs());
  showLearned(); // una semana sin usarlos: se ven otra vez (se mira al cambiar de sección, sin reloj)
}

/** Cambia de sección (LB/RB) recordando dónde estabas en la que dejas. */
/** Qué dice una sección vacía: Películas y series, mientras llega su curaduría, que está cargando. */
function emptyFor(section, fallback = null) {
  // No llegaron (Para ti contestó con error y no había nada guardado): el error del catálogo con «Reintentar» enfocado, como
  // Explorar y TV en vivo (QA 7 dic 2026: antes los esqueletos se quedaban para siempre).
  if (section === "media" && curationFailed) {
    return { error: { title: "No pude traer películas y series", text: "Tu biblioteca y lo que guardaste siguen aquí. Revisa tu internet y vuelve a intentarlo.",
      glyph: glyphs().select, onRetry: () => retryCuration() } };
  }
  if (section === "media") return { emptyTitle: "Cargando películas y series…", emptyText: "La primera vez tarda unos segundos.", loading: true };
  return fallback ?? {};
}

function goToSection(id, direction = 0) {
  if (id === state.section) return;
  const list = visibleSections(state.allRows);
  if (!list.some((s) => s.id === id)) return; // una sección vacía no está en la barra: no se entra
  if (id === "media") wantCuration();
  const from = list.findIndex((s) => s.id === state.section);
  const to = list.findIndex((s) => s.id === id);
  state.sectionFocus[state.section] = { rowId: state.rows[state.focus.r]?.id, itemId: current()?.id };
  state.section = id;
  state.rows = sectionRows(state.allRows, id);
  if (id === "media") ui.backdrop.clear(); // I8 (ronda 2): sin el fondo de la sección anterior mientras llega el suyo
  renderView();
  noteMediaShown(state.rows);
  // Sin internet, al entrar a lo que vive en línea: qué se ve y qué no (una vez por sección hasta que vuelva la conexión).
  if (state.online === false && ["media", "tv"].includes(id) && !state.offlineToldFor?.has(id)) {
    (state.offlineToldFor ??= new Set()).add(id);
    ui.toast.show(id === "tv" ? "Sin internet: la TV en vivo vuelve cuando haya conexión"
      : state.downloaded?.size ? "Sin internet: tus descargas se ven igual; lo demás vuelve con la conexión"
        : "Sin internet: ves lo último que se guardó; para ver algo necesitas conexión (o descárgalo antes)");
  }
  // Las filas solo se arman donde se ven (Películas y series); en Inicio, Juegos, Para ti y TV quedan estacionadas.
  // C4: un vacío dice qué vas a tener ahí y trae su primer paso (Buscar; con el mando, su botón ⧉ o S).
  if (document.body.dataset.view === "rows") ui.shelf.setRows(state.rows, emptyFor(id, { emptyTitle: "Aquí salen tus películas y series",
    emptyText: "Lo que veas y guardes llega solo. Para empezar, busca algo que ver.",
    emptyAction: { label: "Buscar", glyph: searchGlyphs().search, onPress: () => openSearch() } }));
  const saved = state.sectionFocus[id] || {};
  const { r, c } = restoreFocus(state.rows, { rowId: saved.rowId, itemId: saved.itemId, r: 0, c: 0 });
  state.focus = { r: -1, c: -1 }; // fuerza a redibujar héroe y fondo
  if (inHome() || inGames() || inForYou() || inTv()) state.focus = { r, c };
  else setFocus(r, c, { silent: true });
  // Las filas solo entran de lado si se ven: estacionadas (otra sección) la animación corría igual, sin verse.
  if (document.body.dataset.view === "rows") ui.shelf.slide(direction || Math.sign(to - from));
  slideView(direction || Math.sign(to - from));
  renderHints();
  sound.play("move");
  renderSections();
}

/** Inicio, Juegos, Para ti y TV en vivo entran de lado, como las filas de Películas y series (la dirección de LB/RB). */
const sliding = new WeakSet(); // las vistas que ya quitan su clase al terminar la entrada
function slideView(direction) {
  const view = inForYou() ? ui.foryou.el : inTv() ? ui.tv.el : inHome() ? ui.home.el : inGames() ? ui.games.el : null;
  if (!view || !direction) return;
  if (!sliding.has(view)) {
    sliding.add(view);
    view.addEventListener("animationend", (event) => {
      if (event.target === view && event.animationName.startsWith("section-in-")) view.classList.remove("view--from-left", "view--from-right");
    });
  }
  const cls = direction > 0 ? "view--from-right" : "view--from-left";
  const again = view.classList.contains(cls); // la misma entrada todavía corriendo
  view.classList.remove("view--from-left", "view--from-right");
  // Para que vuelva a empezar, el navegador tiene que ver la clase quitada. Al terminar la entrada la clase se quita (arriba),
  // así que casi siempre basta con ponerla; solo si sigue corriendo se le pide ver el cambio con getAnimations(), que
  // actualiza los estilos. Antes `void view.offsetWidth` calculaba además el layout de toda la vista (V2, 10 nov 2026).
  if (again) view.getAnimations?.();
  view.classList.add(cls);
}

function stepSection(delta) {
  const list = visibleSections(state.allRows);
  const i = list.findIndex((s) => s.id === state.section);
  const next = list[i + delta];
  // BR-C: con LB/RB (o Q/E) de verdad, el que apretaste asoma hundido; cambiar de sección con ellos cuenta para aprenderlos.
  const pressed = keyAction === "prevsection" || keyAction === "nextsection";
  if (pressed) peekSections(delta < 0 ? "prev" : "next");
  if (next) {
    if (pressed) learner.use("section");
    goToSection(next.id, delta);
  } else sound.play("edge");
}

let libraryRetry = 0;

// ---------------------------------------------------------------- arranque y regreso
sound.warm(); // abrir el audio cuesta ~200 ms: mientras se ve la entrada, no en el primer botón
const boot = createBoot({ state, applySettings: (settings) => applySettings(settings), openMenu: (menu) => openMenu(menu),
  // T6: la primera vez, «Tu consola» es un aviso que no tapa Inicio; Y (o tocarlo) abre la hoja de siempre. QA 7 dic 2026: antes
  // era ☰ / M y, mientras se veía, M abría su hoja en vez del menú: la acción de un aviso va en Y, como «Reintentar» y
  // «Deshacer» (§ Avisos), y ☰ siempre es el menú.
  notify: ({ heading, message }, open) => {
    const duration = tokenMs("--duration-notice-long");
    ui.toast.show(message, { heading, duration, ...offerToastAction({ label: "Ver", button: "options", duration, run: open }) });
  },
  busy: () => ui.launch.visible || ui.sheet.isOpen || !!topOverlay(),
  onLanded: () => peekSections(null, { boot: true }) }); // BR-C: al arrancar, LB/RB asoman un poco más

async function loadLibrary({ refresh = false, keepId = null } = {}) {
  const before = { ...state.focus };
  const wanted = keepId;
  try {
    if (refresh) ui.toast.show("Buscando juegos nuevos…");
    const data = refresh ? await api.refresh() : await api.library();
    // Una respuesta sin filas no es «biblioteca vacía»: se reintenta como un error de red.
    if (!(data?.scanning && boot.waiting) && !Array.isArray(data?.rows)) throw new Error("La biblioteca llegó incompleta");
    if (data.scanning && boot.waiting) { // primer escaneo: la pantalla de arranque espera su aviso
      boot.status("Preparando tu biblioteca…");
      return;
    }
    // Lo que importa es dónde estás AHORA (pudiste moverte mientras llegaba la respuesta).
    const moved = before.r !== state.focus.r || before.c !== state.focus.c;
    const itemId = moved || !wanted ? current()?.id : wanted;
    const rowId = state.rows[state.focus.r]?.id;
    const countBefore = (state.allRows || []).reduce((n, row) => n + (row.items?.length ?? 0), 0);
    state.allRows = [...namedRows(data.rows), ...curated]; // con la curaduría que ya llegó; R3-8: con los nombres de la ficha
    loadAiring();
    if (!visibleSections(state.allRows).some((s) => s.id === state.section)) state.section = "home";
    state.rows = sectionRows(state.allRows, state.section);
    renderSections();
    state.hidden = data.hidden || 0;
    // Las filas solo se ven en Películas y series; desde otra sección se arman de antemano, estacionadas (shelf.prepare).
    if (state.section === "media") ui.shelf.setRows(state.rows, { ...emptyFor("media"), popId: state.popId });
    prepareMedia();
    state.popId = null;
    if (!state.libraryLoaded) {
      // Los estantes de Películas y series (Top 10, plataformas, tus listas): al entrar ahí o un rato después de abrir,
      // no al arrancar (eran ~70 peticiones compitiendo con el Inicio).
      if (state.section === "media") wantCuration();
      else setTimeout(() => { curationDue = true; if (onScreen()) wantCuration(); }, CURATION_DELAY_MS);
      loadDownloads(); // lo que bajaste para ver sin internet (fila «Descargas»)
      ui.search.refresh(); // abierta antes de que cargara: que salgan tus juegos
      ui.foryou.load(); // en segundo plano: Para ti ya está listo cuando llegas (LB desde el Inicio)
      ui.foryou.prepare(); // y estacionada desde ya (solo layout, sin imágenes): se arma durante la entrada, no en una pausa
      ui.tv.load(); // y la TV en vivo, para que los canales ya estén cuando llegas
    }
    state.libraryLoaded = true;
    libraryRetry = 0;
    const { r, c } = restoreFocus(state.rows, { rowId, itemId, ...state.focus });
    state.focus = { r, c };
    renderView();
    if (inHome() || inGames() || inForYou() || inTv()) renderHints();
    else setFocus(r, c, { silent: true });
    boot.finish();
    afterBoot(() => warnDebridExpiry(state.settings)); // VE1-A: en cuanto se ve Orbital
    if (refresh) {
      const countAfter = state.allRows.reduce((n, row) => n + row.items.length, 0);
      const diff = countAfter - countBefore;
      ui.toast.show(diff > 0 ? `${diff} cosa${diff === 1 ? "" : "s"} nueva${diff === 1 ? "" : "s"} en Tus juegos` : "Tus juegos al día", { tone: "success" });
    }
  } catch (err) {
    // Al arrancar el servidor puede no estar listo: se reintenta solo (y se avisa una vez).
    if (libraryRetry === 0 && !boot.waiting) {
      ui.toast.show("No pude cargar la biblioteca", failure(retry(() => loadLibrary({ refresh, keepId })),
        { detail: `${serverDetail(err)} · Sigo intentando solo` }));
    }
    // Tras varios intentos se dice qué pasa (antes «Conectando…» para siempre, sin pista de nada).
    if (boot.waiting) boot.status(libraryRetry < 3 ? "Conectando con Orbital…" : `No pude cargar tu biblioteca: ${err.message.replace(/\.$/, "")}. Sigo intentando…`);
    libraryRetry++;
    setTimeout(() => loadLibrary({ refresh: false, keepId }), Math.min(15_000, 1000 * 2 ** libraryRetry));
  }
}

// ---------------------------------------------------------------- Películas y series: como Para ti › Listas del iPhone
// El orden, los nombres y las tarjetas del iPhone (core/media-plan.js). Se piden en segundo plano en dos tandas (primero
// lo que se ve arriba, luego las colecciones) y se ponen al día cada media hora; si Para ti no contesta, queda como estaba.
let curated = [];
let curating = null;
/** Para ti y las filas de Películas y series, armadas de antemano mientras no se ven (estacionadas)… pero pasado el arranque
 *  (sus ~150 imágenes competían con el Inicio en los primeros segundos) y en una pausa de lo que estés haciendo. */
const PREPARE_AFTER_MS = 9000;
let preparing = 0;
let lastStir = 0;
function prepareMedia() {
  clearTimeout(preparing);
  const now = performance.now();
  if (now < PREPARE_AFTER_MS || now - lastStir < 1500) { preparing = setTimeout(prepareMedia, 1000); return; }
  // Las filas traen ~200 portadas: con Orbital ya quieta, nunca mientras la usas.
  if (document.body.dataset.still === undefined) { preparing = setTimeout(prepareMedia, 2000); return; }
  if (state.section !== "media") {
    const rows = sectionRows(state.allRows, "media");
    ui.shelf.prepare(rows);
    rows[0]?.items.slice(0, 2).forEach(warmArt); // lo primero que se ve al entrar: ya decodificado
  }
}
let curationAsked = false;
let curationDue = false; // ya pasó la espera del arranque (si nadie miraba, se pide al volver a la ventana)
const CURATION_DELAY_MS = 15_000;
/** La primera vez que hacen falta los estantes (y de ahí, solo cuando algo cambia o cada 30 min con alguien mirando). */
function wantCuration() {
  if (curationAsked) return;
  curationAsked = true;
  loadCuration();
}
let mediaLists = [];
const mediaItems = {}; // keyOf(lista, tipo) → títulos
const mediaGaps = {}; // T10-1 B: keyOf(lista, tipo) → [{rank, title}] (los puestos de un ranking sin póster, con su nombre)
const mediaYears = {}; // year:AAAA → películas de ese año (se piden al verlas)
let mediaGenres = {};
let yearsLoaded = 0;
let mediaFilter = storage.get("orbital.media.filter", "all"); // ☰ › Mostrar: Todo · Series · Películas
const MEDIA_FILTERS = [["all", "Todo"], ["series", "Series"], ["movie", "Películas"]];
/** Todo · Películas · Series a la vista sobre el destacado, solo en Películas y series (el Inicio del iPhone lo lleva arriba). */
// PS-1 (Fernando, 16 nov 2026): cada pestaña con su ícono, los mismos del selector del iPhone (KindGlyph).
const MEDIA_KINDS = [["all", "Todo", "grid"], ["movie", "Películas", "movie"], ["series", "Series", "series"]]; // las pestañas del héroe, en su orden
// T5 (10 nov 2026): con el mando o el teclado, ↑ desde la primera fila entra a «Todo · Películas · Series» (como los filtros de
// Juegos); ◀ ▶ cambian de pestaña, A la elige, ↓ o B regresan a la fila. `kindFocus`: cuál está enfocada (null: ninguna).
let kindFocus = null;
// D5-A (revisión del 10 nov): lo que vivía en ☰ y es de ver, a la vista después de las pestañas, como íconos. Con el mando
// o el teclado, ↑ desde la primera fila y ▶ hasta el ícono; A lo abre. Con el mouse o el dedo, un clic o un toque.
const MEDIA_TOOLS = [
  // NQ-2 (Fernando, 16 nov 2026): «Decide por mí» donde más se duda, con su nombre a la vista (es una puerta, no una herramienta).
  // PS-2 (16 nov): todos con su nombre a la vista, como las pestañas (antes solo el ícono, que se estiraba al enfocarlo).
  { id: "decide", icon: "dice", label: "Decide por mí", command: { type: "decide" } },
  // BI-TV (Fernando, 3 dic 2026): «Biblioteca» como el iPhone: Descargas y lo Guardado (sin Mi media en la TV).
  { id: "saved", icon: "bookmark", label: "Biblioteca", command: { type: "saved" } },
  { id: "collections", icon: "stack", label: "Colecciones", command: { type: "collections" } }, // PS-3: pilas, no el trofeo
  { id: "filter", icon: "sliders", label: "Búsqueda avanzada", command: { type: "filter" } },
];
const kindStops = () => MEDIA_KINDS.length + MEDIA_TOOLS.length; // las pestañas y luego los íconos
/** Lo que hace A donde está el foco de arriba: la pestaña («Mostrar») o el nombre del ícono. */
const kindAction = () => (kindFocus == null ? null : kindFocus < MEDIA_KINDS.length ? "Mostrar" : MEDIA_TOOLS[kindFocus - MEDIA_KINDS.length].label);
const paintMediaKinds = () => {
  ui.hero.setKinds(state.section === "media" ? MEDIA_KINDS : null, mediaFilter, MEDIA_TOOLS);
  if (kindFocus != null) ui.hero.focusKind(kindFocus);
};
function enterKinds() {
  kindFocus = Math.max(0, MEDIA_KINDS.findIndex(([k]) => k === mediaFilter));
  ui.hero.focusKind(kindFocus);
  ui.shelf.rest(true);
  sound.play("move");
  renderHints();
}
function focusTool(id) {
  kindFocus = MEDIA_KINDS.length + MEDIA_TOOLS.findIndex((t) => t.id === id);
  ui.hero.focusKind(kindFocus);
  ui.shelf.rest(true);
}
function leaveKinds() {
  if (kindFocus == null) return;
  kindFocus = null;
  ui.hero.focusKind(null);
  ui.shelf.rest(false);
  renderHints();
}
addEventListener("pointerdown", () => leaveKinds(), true); // con el dedo o el mouse, el foco del mando se va de las pestañas
function handleKinds(action) {
  switch (action) {
    case "left":
    case "right": {
      const to = Math.min(kindStops() - 1, Math.max(0, kindFocus + (action === "right" ? 1 : -1)));
      if (to === kindFocus) return sound.play("edge");
      kindFocus = to;
      ui.hero.focusKind(to);
      sound.play("move");
      return renderHints();
    }
    case "select": {
      if (kindFocus >= MEDIA_KINDS.length) {
        // R2-9: el foco se queda en el ícono que la abrió (Guardado, Colecciones, Filtro): al cerrar, ahí regresas.
        return runCommand(MEDIA_TOOLS[kindFocus - MEDIA_KINDS.length].command);
      }
      return MEDIA_KINDS[kindFocus][0] === mediaFilter ? sound.play("select") : runCommand({ type: "media-filter", value: MEDIA_KINDS[kindFocus][0] });
    }
    case "up": return sound.play("edge");
    case "down":
    case "back": sound.play("move"); return leaveKinds();
    default: leaveKinds(); return handleRows(action);
  }
}

// «Porque viste»: el que elegiste con X se queda hasta mañana (luego vuelve el del día, que ya es otro).
const today = () => new Date().toLocaleDateString("sv");
const becauseChoice = () => { const c = storage.get("orbital.because", null); return c?.day === today() ? c.imdb : null; };
/** «No recomendar por esta» (como el iPhone, foryou-unseeded): los títulos que ya no son semilla de «Porque viste». */
const unseeded = () => storage.get("foryou-unseeded", []);

/** Saca (o regresa, con «Deshacer») un título de las semillas de «Porque viste»; si era el del día, entra el siguiente. */
function setUnseeded(imdb, title, off = true) {
  const now = unseeded().filter((id) => id !== imdb);
  storage.set("foryou-unseeded", off ? [...now, imdb] : now);
  const because = mediaLists.find((l) => l.id === "because");
  const { seed, listId } = becauseSeed(because, becauseChoice(), unseeded());
  sound.play("select");
  // «Deshacer» con Y mientras se ve el aviso (o tocándolo), como ocultar un juego.
  if (off) ui.toast.show("Ya no recomiendo por esta", { detail: title,
    ...offerVoiceAction({ kind: "undo", label: "Deshacer", button: "options", run: () => setUnseeded(imdb, title, false) }) });
  if (seed && listId !== "because" && !mediaItems[keyOf(listId, null)]) {
    fetchList(listId, null).then((items) => { mediaItems[keyOf(listId, null)] = items; refreshBecauseRow(); });
  }
  return refreshBecauseRow();
}

/** «Porque viste»: al enfocar otro de tus títulos en la fila de arriba, las sugerencias de abajo pasan a ser las suyas
 * (un momento después de pararte: recorrer la fila no pide nada por cada uno). */
let becauseTimer = 0;
function chooseBecause(imdb) {
  clearTimeout(becauseTimer);
  if (!imdb || imdb === becauseSeed(mediaLists.find((l) => l.id === "because"), becauseChoice()).seed?.meta_id) return;
  becauseTimer = setTimeout(async () => {
    storage.set("orbital.because", { day: today(), imdb });
    const { listId } = becauseSeed(mediaLists.find((l) => l.id === "because"), imdb);
    if (!mediaItems[keyOf(listId, null)]) mediaItems[keyOf(listId, null)] = await fetchList(listId, null);
    refreshBecauseRow();
  }, 350);
}

/** Solo la fila de «Porque viste»: rehacer toda la biblioteca por cada título que recorrías era lo que volvía lento el carrusel. */
function refreshBecauseRow() {
  const next = mediaRows(mediaLists, mediaItems, { filter: mediaFilter, years: mediaYears, becauseChoice: becauseChoice(), unseeded: unseeded(), gaps: mediaGaps, platforms: state.settings?.platforms || [] })
    .find((row) => row.id === "curated:because");
  const at = state.rows?.findIndex((row) => row.id === "curated:because") ?? -1;
  if (!next || at < 0 || state.section !== "media") return buildCuration();
  const swap = (rows) => rows.map((row) => (row.id === "curated:because" ? next : row));
  curated = swap(curated);
  state.allRows = swap(state.allRows);
  state.rows = swap(state.rows);
  ui.shelf.updateRow(at, next);
  setFocus(state.focus.r, state.focus.c, { silent: true });
  noteMediaShown([next]);
}

/** F0 del motor fresco: con Películas y series a la vista, lo que abre «Porque viste» (sus primeras sugerencias, las que se ven
 * sin moverte) y los tres de «¿No sabes qué ver?» cuentan como mostrados (se juntan y se mandan de vez en cuando). */
function noteMediaShown(rows) {
  if (state.section !== "media") return;
  const because = rows.find((row) => row.id === "curated:because");
  if (because) impressions.shown("because", because.items.slice(because.stage?.seeds ?? 0, (because.stage?.seeds ?? 0) + FRESH_LEAD).map((i) => i.meta_id));
  const decide = rows.find((row) => row.id === "curated:decide");
  if (decide) impressions.shown("decide", decide.items.filter((i) => i.meta_id).map((i) => i.meta_id)); // sin las puertas
  // EX-M: las entradas, ahora filas de aquí, cuentan igual (con sus nombres de siempre: «band» es «Para esta noche»).
  for (const [id, entry] of [["curated:tonight", "band"], ["curated:saga", "saga"], ["curated:moment", "moment"]]) {
    const row = rows.find((r) => r.id === id);
    if (row) impressions.shown(entry, row.items.slice(0, FRESH_LEAD).map((i) => i.meta_id));
  }
}

const mediaHeads = {}; // título de verdad de un género o una temporada (el año puede no ser el de hoy)
const fetchList = async (id, kind) => {
  const res = await api.forYouList(id, kind).catch(() => ({ items: [] }));
  if (res?.title) mediaHeads[id] = { title: res.title, meta: res.meta || "" };
  if (res?.gaps) mediaGaps[keyOf(id, kind)] = res.gaps; // T10-1 B
  return res?.items || [];
};
/** Varias listas en una sola petición (antes, una por estante: ~70 al arrancar). `key` dice dónde va cada una. */
async function fetchMany(wanted, into = mediaItems, key = (l) => keyOf(l.id, l.kind)) {
  if (!wanted.length) return;
  const res = await api.forYouLists(wanted.map(({ id, kind }) => ({ id, kind: kind ?? null }))).catch(() => ({ lists: [] }));
  for (const l of res.lists || []) {
    if (l.title) mediaHeads[l.id] = { title: l.title, meta: l.meta || "" };
    into[key(l)] = l.items || [];
    if (into === mediaItems) mediaGaps[key(l)] = l.gaps || []; // T10-1 B: los puestos del Top 10 sin póster
  }
}
/** Lo de arriba primero (Destacados, lo general, Porque viste, lo nuevo, las plataformas); las colecciones, después. */
const LATER = (w) => /^(award|studio|list|addon|genre|season):/.test(w.id) || ["watchlist", "trakt-favorites", "mine", "mylist", "estrenos"].includes(w.id);

async function loadYears(count = 6) {
  const years = mediaLists.filter((l) => l.collection === "year").slice(yearsLoaded, yearsLoaded + count);
  yearsLoaded += years.length;
  await fetchMany(years.map((l) => ({ id: l.id, kind: "movie" })), mediaYears, (l) => l.id);
  return years.length;
}

/** «Reintentar» del error de Películas y series: vuelve a los esqueletos y lo pide otra vez. */
function retryCuration() {
  sound.play("select");
  curationFailed = false;
  showMediaEmpty();
  loadCuration();
}
/** Películas y series sin filas: lo que dice (cargando o el error), si está a la vista. */
function showMediaEmpty() {
  if (state.section !== "media" || document.body.dataset.view !== "rows" || state.rows?.length) return;
  ui.shelf.setRows(state.rows || [], emptyFor("media"));
  ui.hero.update(null, glyphs(), { immediate: true });
  renderHints();
}
async function loadCuration() {
  if (curating) return curating;
  curating = (async () => {
    try {
      mediaLists = ((await api.forYou()).lists || []).filter((l) => l.group !== "games");
      const wanted = fetchPlan(mediaLists);
      const chosen = becauseSeed(mediaLists.find((l) => l.id === "because"), becauseChoice()).listId;
      if (chosen !== "because") wanted.push({ id: chosen, kind: null }); // el que elegiste hoy con X
      await fetchMany(wanted.filter((w) => !LATER(w)));
      buildCuration();
      await fetchMany(wanted.filter(LATER));
      yearsLoaded = 0;
      await loadYears(8);
      const byGenre = {};
      await Promise.all(GENRE_SHELVES.map(async (g) => {
        byGenre[g.genre] = (await api.genre(g.kind, g.genre).catch(() => ({ items: [] }))).items || [];
      }));
      mediaGenres = byGenre;
      buildCuration();
    } catch { // sin Para ti: la sección sigue con lo que tenía; si no tenía nada, lo dice y ofrece «Reintentar»
      if (!mediaLists.length) { curationFailed = true; showMediaEmpty(); }
    } finally { curating = null; }
  })();
  return curating;
}

/** La fila «¿No sabes qué ver?» (Fernando, 16 nov 2026): la puerta de «Decide por mí» y los tres de hoy, debajo de Destacados.
 * Se piden cada media hora; sin propuestas, no hay fila. */
let mediaDecide = null;
let mediaDecideAt = 0;
let mediaDeck = null; // DS-B: las cartas del mazo de hoy (la puerta «Desliza y guarda» va si queda alguna sin descartar)
function loadMediaDecide() {
  if (Date.now() - mediaDecideAt < 30 * 60_000) return;
  mediaDecideAt = Date.now();
  api.decideToday().then((res) => {
    const picks = (res?.picks || []).slice(0, 3);
    mediaDecide = picks.length ? picks : null;
    if (mediaLists.length) buildCuration();
  }, () => { mediaDecideAt = 0; });
  api.matchDeck().then((res) => {
    mediaDeck = Array.isArray(res?.cards) ? res.cards : null;
    if (mediaDecide && mediaLists.length) buildCuration();
  }, () => { mediaDeck = null; });
}
/** DS-B (ronda 3): sus dos puertas y los tres de hoy (decide.js · decideRowItems); sin cartas en el mazo, sin su puerta. */
function decideRow() {
  if (!mediaDecide || state.online === false) return [];
  return [{ id: "curated:decide", title: "¿No sabes qué ver?", group: "decide", items: decideRowItems(mediaDecide, deckLeft(mediaDeck)) }];
}

/** EX-M (Fernando, 11 dic 2026: «quiero que las nuevas entradas estén dentro de películas y series»): «Para esta noche», la
 * saga para terminar y el momento ya no viven en Explorar (es solo el mosaico): son filas de aquí, debajo de «¿No sabes qué
 * ver?», como cualquier otra (A la ficha, Y Opciones, LT/RT e «Ir a…» por su grupo). Se piden cada media hora, como esa fila;
 * lo que traiga Colecciones al abrirse también las pone al día (`noteEntries`). Sin internet o sin lo suyo, no hay fila. */
const mediaEntries = { tonight: null, saga: null, moment: null };
const ENTRIES_EVERY = 30 * 60_000;
let mediaEntriesAt = 0;
const entriesSeenAt = { saga: 0, collections: 0 }; // C7 (ronda 2): lo que ya trajo Colecciones no se vuelve a pedir
function noteEntries({ tonight, saga, collections } = {}) {
  const before = JSON.stringify(mediaEntries);
  if (tonight !== undefined) mediaEntries.tonight = (tonight?.items?.length ?? 0) >= 2 ? tonight : null; // como la banda: con menos de dos no sale
  if (saga !== undefined) mediaEntries.saga = sagaEntry(saga?.saga) ? saga.saga : null;
  if (collections !== undefined) mediaEntries.moment = (collections?.collections || []).find((c) => c.family === "moment" && c.picks?.length) || null;
  return JSON.stringify(mediaEntries) !== before; // solo si algo cambió se rearma Películas y series
}
function loadMediaEntries() {
  const now = Date.now();
  if (now - mediaEntriesAt < ENTRIES_EVERY) return;
  mediaEntriesAt = now;
  const fresh = (part) => now - entriesSeenAt[part] < ENTRIES_EVERY;
  // C7 (ronda 2): las tres juntas y una sola vuelta de buildCuration (antes, una por cada respuesta, tres en ráfaga), y solo
  // si algo cambió.
  const parts = { tonight: api.tonight(), saga: fresh("saga") ? null : api.saga(),
    collections: fresh("collections") ? null : api.forYouCollections({ counts: false }) };
  const names = Object.keys(parts).filter((k) => parts[k]);
  Promise.allSettled(names.map((k) => parts[k])).then((all) => {
    if (all.every((r) => r.status === "rejected")) { mediaEntriesAt = 0; return; } // ninguna llegó: se vuelve a pedir
    const got = Object.fromEntries(names.map((k, i) => [k, all[i]]).filter(([, r]) => r.status === "fulfilled").map(([k, r]) => [k, r.value]));
    if (noteEntries(got) && mediaLists.length) buildCuration();
  });
}
function entryRows() {
  if (state.online === false) return [];
  const { tonight, saga, moment } = mediaEntries;
  const plain = (item) => ({ ...item, rank: undefined, trend: undefined }); // sin la cifra de su Top, como «¿No sabes qué ver?»
  const rows = [];
  if (tonight) rows.push({ id: "curated:tonight", title: "Para esta noche", reason: tonightEyebrow(tonight), group: "tonight",
    items: tonight.items.map((i) => plain(curatedItem(i, { rowTitle: "Para esta noche" }))) });
  if (saga) {
    const parts = sagaParts(saga);
    // SF-A (ronda 3): la fila abre en la que sigue, no en una que ya viste (como «Lo nuevo de lo tuyo» abre en hoy).
    rows.push({ id: "curated:saga", title: `Para terminar · ${sagaName(saga.name || "")}`, reason: sagaPhrase(saga), group: "saga",
      items: parts, startAt: sagaStart(parts) });
  }
  if (moment) rows.push({ id: "curated:moment", title: moment.title, reason: moment.eyebrow || undefined, group: "moment",
    items: moment.picks.map((p) => plain(curatedItem(p, { rowTitle: moment.title }))) });
  return rows;
}

function buildCuration() {
  loadMediaDecide();
  loadMediaEntries();
  // Destacados, como hoy: el N.º 1 de cada plataforma, con su arte ancho.
  const spot = mediaLists.filter((l) => l.id === "chart:netflix" || l.id.startsWith("jw:") || (l.brand && l.source === "TMDB"));
  const spotlight = spotlightRow(spot, Object.fromEntries(spot.map((l) => [l.id, itemsOf(mediaItems, l)])));
  const genres = genreRows(mediaGenres)[0];
  // Sin la fila «Lo que pediste» (Fernando, 24 nov 2026: «no sirve ahí»); lo pedido sigue en Ajustes › Cuentas › «Tus pedidos».
  applyCuration([...downloadsRow(), ...(spotlight ? [{ ...spotlight, group: "spotlight" }] : []), ...decideRow(), ...entryRows(), ...mediaRows(mediaLists, mediaItems, { filter: mediaFilter, years: mediaYears, becauseChoice: becauseChoice(), unseeded: unseeded(), gaps: mediaGaps, platforms: state.settings?.platforms || [] }),
    ...(genres?.id === "curated:genres" ? [{ ...genres, group: "genres" }] : [])]);
}

// R3-8: la ficha trajo el nombre de un título en tu idioma: las filas que ya se ven lo toman (core/title-names.js).
let renaming = 0;
onNameLearned(() => {
  clearTimeout(renaming);
  renaming = setTimeout(() => {
    if (state.allRows) state.allRows = namedRows(state.allRows); // la biblioteca: «A continuación», «Seguir viendo»
    if (mediaLists.length) buildCuration(); // Películas y series y Mi lista del Inicio (rehace y repinta conservando el foco)
    else applyCuration(curated);
  }, 200);
});

/** Por año: al acercarte al final de lo que ya llegó, se piden los siguientes años. */
let yearsBusy = false;
function moreYears() {
  const row = state.rows?.[state.focus.r];
  if (yearsBusy || row?.group !== "years" || state.focus.c < row.items.length - 4) return;
  yearsBusy = true;
  loadYears(8).then((n) => { if (n) buildCuration(); }).finally(() => { yearsBusy = false; });
}

/** Una tarjeta de colección: su lista completa (list-screen), como en el iPhone. «Porque viste X»: la ficha de X. */
function openCollection(item) {
  const c = item.collection || {};
  if (c.type === "decide") return runCommand({ type: "decide" }); // la puerta de «¿No sabes qué ver?»
  if (c.type === "deck") return runCommand({ type: "match" }); // DS-B: su segunda puerta, el mazo (encima de Decide, D5-A)
  if (c.type === "seed") return openTitle(curatedItem({ meta_id: item.meta_id, kind: item.kind, title: item.title, image: c.posters?.[0] }));
  sound.play("open");
  const cached = (id, kind) => (mediaItems[keyOf(id, kind)] ? Promise.resolve(mediaItems[keyOf(id, kind)]) : fetchList(id, kind));
  if (c.type === "platform") {
    ui.listScreen.open({ id: `platform:${c.brand}`, title: c.name, meta: "Lo más visto de la semana y de hoy", media: { logo: c.logo },
      tabs: c.hub.rankings.map((r) => ({ id: `${r.listId}:${r.kind}`, label: r.label, ranked: r.ranked, brand: c.brand,
        // T10-1 B: un ranking abierto también conserva sus puestos sin póster, con su nombre.
        load: () => cached(r.listId, r.kind).then((items) => (r.ranked
          ? withRankGaps(items.map(curatedItem), mediaGaps[keyOf(r.listId, r.kind)], { kind: r.kind, list: r.listId })
          : items.map(curatedItem))) })) });
    return renderHints();
  }
  const l = c.list || {};
  if (l.id === "estrenos") { ui.calendar.open(); return renderHints(); } // el mes, como el iPhone
  if (c.type === "genre" || c.type === "season") {
    const kind = l.kinds?.[0] ?? null;
    const head = mediaHeads[l.id];
    // LI-A (11 dic 2026: «no había una decoración»): su ícono a color y su color, como su tarjeta (antes, vacío).
    const slug = String(l.id || "").split(":")[1] || "";
    const media = artEmblem(slug) ? { emblem: artEmblem(slug), halo: artHalo(slug) } : {};
    ui.listScreen.open({ id: l.id, title: head?.title || l.headline || l.title, meta: head?.meta ?? l.meta ?? "", media,
      tabs: [{ id: "all", label: "", ranked: c.type === "genre", load: () => cached(l.id, kind).then((items) => {
        const ready = mediaHeads[l.id];
        if (ready?.title) ui.listScreen.setHeading(ready.title, ready.meta);
        return items.map(curatedItem);
      }) }] });
    return renderHints();
  }
  if (l.id === "mimedia") return openMiMedia();
  const kinds = l.split ? (c.type === "year" ? [["movie", "Películas"], ["series", "Series"]] : [["series", "Series"], ["movie", "Películas"]])
    : [[l.kinds?.[0] ?? null, ""]];
  // Un premio: su estatuilla; un estudio: su logo en blanco. Un año: el título ya es el número grande.
  const media = c.type === "award" ? { statue: c.statue } : c.type === "studio" && c.logo ? { logo: c.logo, mono: true } : {};
  ui.listScreen.open({ id: l.id, title: l.title, meta: l.meta || "", source: c.source, media, metal: c.type === "award" ? c.tint || "gold" : null,
    editable: c.type === "list" && traktLinked() && isEditableList(l.id) ? { where: l.id, name: l.id === "watchlist" ? "Mi lista" : l.title } : null,
    // BI3 (3 dic 2026, «hazlo como en el iPhone»): Mi lista, Favoritos y tus listas saben cómo vas con cada título: «Estado».
    states: c.type === "list" && traktLinked() && (isEditableList(l.id) || l.id === "trakt-favorites") ? savedTable().states() : null,
    tabs: kinds.map(([kind, label]) => ({ id: kind || "all", label, load: () => cached(l.id, kind).then((items) => items.map(curatedItem)) })) });
  return renderHints();
}

// ---------------------------------------------------------------- Mi media (tu OneDrive)
let miMedia = null; // { titles, unmatched, sagas, watched, folder }

/** Mi media, como en el iPhone: una pestaña por vista (lo último que subiste, películas, series, sin ver, sagas y lo que
 *  no se reconoció). A abre la ficha (con tu copia primero); lo «Sin ficha» se ve tal cual. ☰ ordena (A–Z). */
function openMiMedia() {
  const lib = miMedia || { titles: [], unmatched: [], sagas: [], watched: [] };
  const all = lib.titles.map((t) => miMediaItem(t));
  const byImdb = new Map(all.map((i) => [i.meta_id, i]));
  const watched = new Set(lib.watched || []);
  const sagas = (lib.sagas || []).flatMap((s) => s.imdbs.map((id) => byImdb.get(id) && { ...byImdb.get(id), day_label: s.name }).filter(Boolean));
  const loose = (lib.unmatched || []).map((f) => ({ id: `onedrive-file:${f.id}`, title: f.name.replace(/\.[a-z0-9]{2,4}$/i, ""), source: "onedrive-file",
    subtitle: "Sin ficha · Y para corregir", file: { id: f.id, name: f.name, kind: f.kind, title: f.title } }));
  const movies = all.filter((i) => i.kind === "movie").length;
  const tab = (id, label, items) => items.length && { id, label, load: () => Promise.resolve(items) };
  sound.play("open");
  ui.listScreen.open({ id: "mimedia", title: "Mi media", source: "orbital", media: {},
    meta: [`${movies} ${movies === 1 ? "película" : "películas"} · ${all.length - movies} ${all.length - movies === 1 ? "serie" : "series"}`, lib.folder && `OneDrive › ${lib.folder}`].filter(Boolean).join(" · "),
    tabs: [tab("recent", "Recién agregado", all), tab("movie", "Películas", all.filter((i) => i.kind === "movie")),
      tab("series", "Series", all.filter((i) => i.kind === "series")), tab("unwatched", "Sin ver", all.filter((i) => !watched.has(i.meta_id))),
      tab("sagas", "Sagas", sagas), tab("loose", "Sin ficha", loose)].filter(Boolean) });
  renderHints();
}

// «Guardar en…» y editar tus listas: app/list-editing.js (se arma junto a UNDO_MS, más abajo).

/** «Versiones en tu carpeta» (como el iPhone): resolución, HDR, audio, idiomas y tamaño; A ve esa. */
function versionsMenu(play, versions) {
  const lang = { es: "Español", en: "Inglés" };
  const gb = (b) => (b >= 1e9 ? `${(b / 1e9).toFixed(1)} GB` : `${Math.round(b / 1e6)} MB`);
  return { title: "Versiones en tu carpeta", subtitle: "La primera es la que pone «Ver»", options: versions.map((v, i) => ({
    icon: i === 0 ? "check" : "play",
    label: [v.resolution || "SD", ...(v.hdr || []).map((t) => (t === "DV" ? "Dolby Vision" : t)), v.audio, ...(v.languages || []).map((l) => lang[l] || l)]
      .filter(Boolean).join(" · "),
    value: v.size ? gb(v.size) : "", hint: v.path || v.name, flags: v.languages || [], // sus audios, con bandera
    command: { type: "own-play", play: { ...play, own: true, file_id: v.id } } })) };
}

/** «Corregir ficha»: buscar el título correcto (del mismo tipo) y elegirlo. Vale para todos los archivos con ese nombre. */
function fixTitle({ kind, imdb = null, title, fileId = null }) {
  if (ui.title.isOpen) ui.title.close();
  sound.play("open");
  let busy = false; // un A de más no la corrige dos veces
  if (ui.listScreen.isOpen) ui.listScreen.el.after(ui.search.el); // desde Mi media › Sin ficha: Buscar encima de la lista
  const pickIt = async (result) => {
    if (busy) return;
    const ref = titleRef(result);
    // No es un error de Orbital: el aviso dice qué elegir (y la búsqueda sigue abierta para elegir otra).
    if (!ref?.meta_id?.startsWith("tt")) { sound.play("error"); return ui.toast.show("Eso no es una película ni una serie", { tone: "warn", detail: "Elige una de la lista" }); }
    busy = true;
    try {
      const res = await api.onedriveFix({ kind: ref.kind, imdb: ref.meta_id, name: result.title, year: Number(result.year || result.extra?.year) || null,
        file_id: fileId, current: imdb });
      sound.play("select");
      ui.toast.show(`${res.changed === 1 ? "Ese archivo es" : `Esos ${res.changed} archivos son`} ${result.title}`, { tone: "success" });
      miMedia = await api.onedriveLibrary().catch(() => miMedia);
      buildCuration();
      openTitle({ ...curatedItem({ meta_id: ref.meta_id, kind: ref.kind, title: result.title, image: result.image }), own: true });
    } catch (err) {
      busy = false; // se puede volver a intentar (antes A se quedaba sin hacer nada)
      sound.play("error");
      ui.toast.show("No pude corregir la ficha", failure(retry(() => pickIt(result)), { err }));
    }
  };
  ui.search.open(title || "", { pick: { kind, onPick: pickIt } });
  renderHints();
}

/** Y sobre uno «Sin ficha»: verlo tal cual o corregir su ficha. */
function looseMenu(item) {
  return { title: item.title, subtitle: "Sin ficha", options: [
    { icon: "play", label: "Ver tal cual", command: { type: "od-play-file", id: item.file.id, name: item.title } },
    { icon: "search", label: "Corregir ficha", hint: "Busca qué es y elígelo", command: { type: "od-fix-loose", id: item.file.id, kind: item.file.kind || "movie", title: item.file.title || item.title } },
  ] };
}

/** Ver carpetas: tu OneDrive tal cual (carpetas y videos), en una hoja; B sube a la de antes. */
async function folderMenu(path) {
  try {
    const res = await api.onedriveListing(path);
    const options = [...res.folders.map((f) => ({ icon: "folder", label: f.name, value: f.count ? String(f.count) : "",
      command: { type: "od-folder", path: f.path } })),
    ...res.videos.map((v) => ({ icon: "play", label: v.name.replace(/\.[a-z0-9]{2,4}$/i, ""), hint: v.size ? `${(v.size / 1e9).toFixed(1)} GB` : "",
      command: { type: "od-play-file", id: v.id, name: v.name } }))];
    return { title: res.path.split("/").pop() || "OneDrive", crumb: res.path, subtitle: `OneDrive › ${res.path || "inicio"}`,
      options: options.length ? options : [{ icon: "info", label: "Esta carpeta no tiene videos", command: { type: "stay" } }] };
  } catch (err) {
    return { title: "Ver carpetas", options: [{ icon: "info", label: err.message || "No pude abrir tu OneDrive", command: { type: "stay" } }] };
  }
}

// ---------------------------------------------------------------- descargas (ver sin internet)
let downloadsList = [];
let downloadsByVideo = new Map();
let downloadsShape = ""; // qué hay y en qué estado: si cambia, la fila «Descargas» se vuelve a armar
let downloadsTimer = 0;

/** Una descarga como portada de la fila: el póster, su avance y cómo va. Se ve y se pone como lo de Seguir viendo. */
function downloadItem(job) {
  const pct = job.progress != null ? Math.floor(job.progress * 100) : null;
  const status = job.status === "done" ? "Lista sin internet" : job.status === "failed" ? "No se pudo descargar"
    : pct != null ? `Descargando ${pct} %` : "En espera";
  return { id: `download:${job.id}`, title: job.title, source: "stremio", category: "downloads", kind: job.kind, meta_id: job.meta_id,
    image: job.poster || `https://images.metahub.space/poster/medium/${job.meta_id}/img`,
    subtitle: [job.detail, status].filter(Boolean).join(" · "), progress: job.status === "done" ? null : job.progress, download: job,
    extra: { kind: job.kind, meta_id: job.meta_id, video_id: job.video_id, eyebrow: "Descargas", description: status } };
}

/** La fila de arriba en Películas y series (y lo que queda sin internet). */
const downloadsRow = () => (downloadsList.length
  ? [{ id: "curated:downloads", title: "Descargas", seal: "orbital", group: "downloads", items: downloadsList.map(downloadItem) }] : []);

async function loadDownloads() {
  try {
    downloadsList = (await api.downloads()).items || [];
  } catch {
    return;
  }
  applyDownloads();
}

function applyDownloads() {
  downloadsByVideo = new Map(downloadsList.map((j) => [j.video_id, j]));
  state.downloaded = new Set(downloadsList.filter((j) => j.status === "done").map((j) => j.video_id));
  const shape = downloadsList.map((j) => `${j.id}:${j.status}`).join(",");
  const changed = shape !== downloadsShape;
  downloadsShape = shape;
  ui.title.downloadsChanged(changed);
  if (changed) buildCuration(); // también sin internet (sin Para ti), la fila «Descargas» queda
}

/** Un aviso de avance (cada segundo y medio): solo ese número; la fila se repinta como mucho cada 5 s. */
function downloadProgress(event) {
  const job = downloadsList.find((j) => j.id === event.id);
  if (!job) return loadDownloads();
  job.done = event.done;
  job.size = event.size;
  job.progress = event.size ? Math.round((event.done / event.size) * 1000) / 1000 : null;
  job.status = "downloading";
  ui.title.downloadsChanged(false);
  if (!downloadsTimer && state.section === "media") {
    downloadsTimer = setTimeout(() => { downloadsTimer = 0; buildCuration(); }, 5000);
  }
}

/** «Descargar» en la ficha: empieza, o dice cómo va (y reintenta si falló). */
async function downloadTitle(body, job) {
  try {
    // FI-2 (24 nov): A en «Descargada» hace lo que dice el pie, «Borrar la descarga», con una hoja que lo confirma (como el
    // iPhone); antes solo avisaba que ya estaba.
    if (job?.status === "done") {
      return openMenu({ title: body.title, subtitle: [body.detail, "Lista para ver sin internet"].filter(Boolean).join(" · "), options: [
        { icon: "close", label: "Borrar la descarga", danger: true, hint: "Libera espacio · «Ver» la pone de internet",
          command: { type: "download-remove", id: job.id, title: job.title || body.title } }] });
    }
    if (job?.status === "failed") {
      await api.downloadRetry(job.id);
      ui.toast.show(`Descargando ${body.title} otra vez`);
    } else if (job) {
      return ui.toast.show(job.progress != null ? `Descargando ${body.title} · ${Math.floor(job.progress * 100)} %` : `${body.title} está en espera`);
    } else {
      await api.downloadAdd(body);
      sound.play("select");
      ui.toast.show(`Descargando ${body.title}${body.detail ? ` · ${body.detail}` : ""} para ver sin internet`);
    }
    loadDownloads();
  } catch (err) {
    sound.play("error");
    ui.toast.show(`No pude descargar ${body.title || "esto"}`, failure(retry(() => downloadTitle(body, job)), { err }));
  }
}

/** Y sobre una descarga: verla, reintentar o quitarla (borra el archivo que bajó Orbital). */
function downloadMenu(item) {
  const job = item.download;
  const options = [];
  if (job.status === "done") options.push({ icon: "play", label: "Ver", command: { type: "download-play", item } });
  if (job.status === "failed") options.push({ icon: "refresh", label: "Reintentar", hint: job.error || "", command: { type: "download-retry", id: job.id, title: job.title } });
  options.push({ icon: "info", label: "Ver la ficha", command: { type: "download-title", item } });
  options.push({ icon: "close", label: job.status === "done" ? "Quitar la descarga" : "Cancelar la descarga", danger: true,
    hint: job.status === "done" ? "Libera espacio" : "", command: { type: "download-remove", id: job.id, title: job.title } });
  return { title: job.title, subtitle: job.detail || (job.status === "done" ? "Lista para ver sin internet" : ""), options };
}

/** «¿Qué vemos?»: tres propuestas que caben en tu tiempo (como el 🎲 del iPhone). */
/** «¿Qué vemos hoy?»: el mazo a pantalla completa. */
const traktLinked = () => !!state.settings?.trakt?.linked;

/** El filtro avanzado, a pantalla completa. */
function openFilter() {
  sound.play("open");
  ui.filter.open({ glyphs: glyphs() });
  renderHints();
}

/** Los resultados del filtro: en cuadrícula, como una lista (A abre la ficha). */
function openFilterResults(f, label) {
  sound.play("open");
  ui.listScreen.open({ id: "filter", title: "Con tu filtro", meta: label, source: "orbital", media: {},
    tabs: [{ id: "all", label: "", load: () => api.forYouFilter(f, false).then((res) => (res.items || []).map(curatedItem)) }] });
  renderHints();
}

/** Colecciones: la vitrina a pantalla completa. */
function openShowcase() {
  sound.play("open");
  ui.showcase.open();
  renderHints();
}

/** Una de Colecciones abierta: sus títulos en cuadrícula, con cuánto llevas arriba (un premio, con su metal). */
function openShowcaseItem(c) {
  // SG-E: la saga abre sus partes, en orden (la que sigue, marcada en la ficha por «Para terminar»); SF-A: el foco, en ella.
  if (c.family === "saga") {
    sound.play("open");
    ui.listScreen.open({ id: c.id, title: c.title, meta: c.eyebrow || "", source: "orbital", media: {}, startAt: sagaStart,
      tabs: [{ id: "all", label: "", load: () => Promise.resolve(sagaParts(c.saga)) }] });
    renderHints();
    return;
  }
  // OE-A: el momento de Colecciones abre sus películas (las mismas que enseña), no una lista guardada.
  if (c.family === "moment") {
    sound.play("open");
    ui.listScreen.open({ id: c.id, title: c.title, meta: c.eyebrow || "", source: "orbital", media: {},
      tabs: [{ id: "all", label: "", load: () => Promise.resolve((c.picks || []).map(curatedItem)) }] });
    renderHints();
    return;
  }
  const cached = (id) => (mediaItems[keyOf(id, null)] ? Promise.resolve(mediaItems[keyOf(id, null)]) : fetchList(id, null));
  sound.play("open");
  ui.listScreen.open({ id: c.id, title: c.title, meta: [c.meta, c.total && c.seen != null ? `${c.seen} de ${c.total} vistas` : ""].filter(Boolean).join(" · "),
    source: "orbital", media: artEmblem(c.art) ? { emblem: artEmblem(c.art), halo: artHalo(c.art) } : {}, metal: c.family === "award" ? c.tint || "gold" : null,
    tabs: [{ id: "all", label: "", ranked: c.family === "list", load: () => cached(c.id).then((items) => items.map(curatedItem)) }] });
  renderHints();
}

/** Una persona del reparto (en la ficha): su foto, biografía y filmografía, como el iPhone. B vuelve a la ficha. */
let personFrom = null;
function openPerson(person) {
  personFrom = { item: ui.title.current, focus: ui.title.focusState };
  ui.title.close();
  sound.play("open");
  ui.listScreen.open({ id: `person:${person.id}`, title: person.name, meta: person.role || "", media: {},
    person: { name: person.name, photo: person.photo },
    tabs: [{ id: "all", label: "", load: () => api.forYouPerson(person.id).then((p) => {
      ui.listScreen.setPerson(p);
      return (p.credits || []).map((c) => ({ id: `tmdb:${c.kind}:${c.tmdb_id}`, title: c.title, image: c.poster, kind: c.kind,
        tmdb_id: c.tmdb_id, year: c.year, subtitle: [c.role, c.year].filter(Boolean).join(" · ") }));
    }) }] });
  renderHints();
}

/** Al cerrar la persona: de vuelta a la ficha de la que venías. */
function backFromPerson(list) {
  if (!String(list?.id || "").startsWith("person:") || !personFrom) return;
  const back = personFrom;
  personFrom = null;
  setTimeout(() => { if (!ui.title.isOpen && !topOverlay()) openTitle(back.item, back.focus); }, 0);
}

/** Un póster de una lista abierta: su ficha. De la filmografía (TMDB) primero se busca su IMDb. */
async function openListItem(item) {
  if (item.command) return runCommand(item.command); // un mosaico de Listas (Guardado): abre la lista o crea una
  if (item.file) { // Mi media › Sin ficha: el archivo tal cual
    try {
      await api.onedrivePlayFile(item.file.id, item.title);
      sound.play("open");
    } catch (err) {
      sound.play("error");
      ui.toast.show(`No pude abrir ${item.title || "el archivo"}`, failure(retry(() => openListItem(item)), { err }));
    }
    return;
  }
  if (item.source === "search") return openSearch(item.query || ""); // T10-1 B: un puesto sin póster busca su nombre
  if (item.meta_id || !item.tmdb_id) return openTitle(item);
  try {
    const { imdb } = await api.forYouTmdbImdb(item.kind, item.tmdb_id);
    openTitle({ ...item, meta_id: imdb, id: `cinemeta:${item.kind}:${imdb}` });
  } catch (err) {
    sound.play("error");
    ui.toast.show("No encontré su ficha", failure(retry(() => openListItem(item)), { err }));
  }
}

/** Un género (Por género): su lista completa, como las demás. */
function openGenre(item) {
  sound.play("open");
  const items = mediaGenres[item.genre] || [];
  ui.listScreen.open({ id: `genre:${item.genre}`, title: item.title, meta: "Lo más visto en el catálogo", media: {},
    tabs: [{ id: "all", label: "", load: () => Promise.resolve(items) }] });
  renderHints();
}

/** «Ordenar y filtrar» de una lista abierta (como el botón del iPhone). Un ranking solo se filtra. Una lista tuya empieza
 *  con «Editar esta lista» (el camino visible de X) y «Agregar a esta lista…». */
function listSortMenu(s) {
  const st = s.settings;
  const check = (on) => (on ? "✓" : "");
  const options = [];
  if (s.editable && !(s.id === "saved" && s.tabId === "lists")) options.push(...listEditOptions(s.editable, s.editing));
  if (s.id === "saved") options.push(...savedMenuOptions(s.tabId, savedTable().lists,
    { online: navigator.onLine !== false, stale: (s.items || []).filter((i) => i.pile === "stale").length, piles: s.piles(), pile: s.pile }));
  if (s.id === "saved" && s.tabId === "lists") return { title: "Guardado", options };
  if (s.id === "saved" && s.tabId === "home") return { title: "Biblioteca", options: [{ icon: "cloudDownload", label: "Tus pedidos", hint: "Ajustes › Cuentas › Tu nube", command: { type: "rd-requests" } },
    { icon: "plus", label: "Nueva lista", command: { type: "list-new" } }, { icon: "clock", label: "Historial", hint: "Cada vez que viste algo", command: { type: "history", page: 1 } }] }; // BT-B: los renglones no se ordenan ni filtran
  if (s.id === "saved" && s.tabId === "downloads") return { title: "Descargas", options: [{ icon: "cloudDownload", label: "Tus pedidos", hint: "Ajustes › Cuentas › Tu nube", command: { type: "rd-requests" } }] }; // los mosaicos de listas no se ordenan ni filtran
  options.push(...listManageOptions(s.editable, { online: navigator.onLine !== false }));
  if (!s.ranked) {
    options.push({ heading: true, label: "Ordenar" },
      ...s.sorts().map((o) => ({ icon: "list", label: o.label, value: check(st.sort === o.id), command: { type: "list-sort", value: o.id } })));
  }
  options.push({ heading: true, label: "Filtrar" });
  // Como el iPhone: Series o Películas siempre (salvo que la lista ya venga partida en esas pestañas), género y lo visto.
  if (!s.kindTabs) {
    options.push(...MEDIA_FILTERS.map(([k, label]) => ({ icon: "trailer", label, value: check(st.kind === k), command: { type: "list-kind", value: k } })));
  }
  if (s.genres().length) options.push({ icon: "tag", label: "Género", value: st.genreLabel || "Todos", command: { type: "list-genre-menu" } });
  // Calificación y década, como el iPhone (ListFilterMenu): en toda lista y colección.
  options.push({ icon: "star", label: "Calificación", value: st.minRating != null ? ratingName(st.minRating) : "Cualquiera", command: { type: "list-rating-menu" } });
  if (s.decades().length > 1) options.push({ icon: "calendar", label: "Década", value: st.decade != null ? decadeName(st.decade) : "Todas", command: { type: "list-decade-menu" } });
  // BI3: donde se sabe cómo vas con cada título, «Estado» (Por ver · Viendo · Vistas) en lugar de «Ocultar lo que ya vi».
  if (s.hasStates) options.push({ icon: "watching", label: "Estado", hint: "Por ver · Viendo · Vistas", value: stateName(st.state) || "Todos", command: { type: "list-state-menu" } });
  else options.push({ icon: "show", label: "Ocultar lo que ya vi", hint: "Según Trakt", value: check(st.hideWatched), command: { type: "list-watched" } });
  if (s.id === "mimedia") { // Mi media: tu OneDrive tal cual y volver a revisar la carpeta
    options.push({ heading: true, label: "Tu OneDrive" },
      { icon: "folder", label: "Ver carpetas", hint: "Tu OneDrive tal cual, para abrir cualquier video", command: { type: "od-folder", path: "" } },
      { icon: "refresh", label: "Buscar de nuevo", hint: "Lo nuevo que subiste", command: { type: "od-rescan" } });
  }
  return { title: "Ordenar y filtrar", options };
}

/** El nombre de un grupo en «Ir a…»: el suyo o, si cambia (el momento de la semana), el título de su fila. */
function groupLabel(g) {
  if (!g) return "";
  return (g.titled && state.rows?.find((row) => row.group === g.id)?.title) || g.label;
}

/** ☰ en Películas y series: «Ir a…» y «Mostrar» (los botones de la barra del iPhone), luego el menú de siempre. */
function mediaMenu() {
  const base = mainMenu({ running: state.running, hiddenCount: state.hidden, canExit: state.canExit, alexa: state.alexa, glyphs: glyphs() });
  const here = state.rows?.[state.focus.r]?.group;
  return { ...base, options: [
    { icon: "list", label: "Ir a…", hint: groupLabel(GROUPS.find((g) => g.id === here)), command: { type: "media-goto" } },
    { icon: "trailer", label: "Mostrar", value: MEDIA_FILTERS.find(([k]) => k === mediaFilter)?.[1], command: { type: "media-show" } },
    ...base.options] };
}

function applyCuration(rows) {
  curated = rows;
  if (!state.allRows) return;
  if (inHome()) renderHome(); // «Mi lista» del Inicio llega con estas listas
  state.allRows = [...state.allRows.filter((row) => !row.id.startsWith("curated:")), ...rows];
  if (state.section !== "media") return prepareMedia(); // listas para cuando entres
  const rowId = state.rows[state.focus.r]?.id;
  const itemId = current()?.id;
  state.rows = sectionRows(state.allRows, state.section);
  ui.shelf.setRows(state.rows);
  const { r, c } = restoreFocus(state.rows, { rowId, itemId, ...state.focus });
  state.focus = { r, c };
  renderView();
  noteMediaShown(state.rows);
  setFocus(r, c, { silent: true });
}
setInterval(() => (curationAsked && onScreen() ? loadCuration() : null), 30 * 60_000); // con un juego al frente, nada

// Destacados en carrusel: quieto en esa fila, avanza solo al siguiente (y el héroe de arriba con él), como en el iPhone.
// Da una vuelta y se queda en el que estabas: si nadie toca nada, Orbital deja de cambiar fondos (cada cambio repinta todo).
const SPOTLIGHT_MS = 8000;
let spotlightIdle = Date.now();
let spotlightTurns = 0;
setInterval(() => {
  const row = state.rows?.[state.focus.r];
  if (state.section !== "media" || !row?.spotlight || document.hidden || ui.sheet.isOpen || topOverlay() || saver.active) return;
  if (Date.now() - spotlightIdle < SPOTLIGHT_MS || spotlightTurns >= row.items.length) return;
  spotlightIdle = Date.now();
  spotlightTurns++;
  setFocus(state.focus.r, (state.focus.c + 1) % row.items.length, { silent: true });
}, 1000);

/** B en la pantalla de carga: se cierra lo que se estaba abriendo. Si aún no arrancaba (buscando la fuente de un video,
 * el emulador cargando), se cierra en cuanto aparezca: durante un minuto, eso que cancelaste no se queda abierto. */
function cancelLaunch() {
  const title = ui.launch.title || state.launchingTitle;
  state.cancelled = state.launchingId ? { id: state.launchingId, until: Date.now() + 60_000 } : null;
  // Su cierre no lleva aviso (ni «De vuelta…» ni «Guardé dónde ibas» de un tráiler o un canal): ya se dijo «Cancelé …».
  state.quietClose = state.launchingId ? { id: state.launchingId, until: Date.now() + 60_000 } : null;
  state.launchingTitle = null;
  state.launchLockedUntil = 0;
  ui.launch.hide();
  sound.play("back");
  api.stop({ cancelled: true }).catch(() => {});
  ui.toast.show(title ? `Cancelé ${title}` : "Cancelado");
}

/** Lo que está abierto: llega solo por SSE ("status") al cambiar; se pregunta tras abrir o cerrar algo. */
/** Un video en pequeño ocupa la esquina de abajo a la derecha, encima de todo: el menú lateral le deja ese lugar abajo
 * (antes Ajustes, Apagar y Salir al escritorio quedaban detrás del video y se elegían sin verlos). */
function markPip() {
  document.body.dataset.pip = state.running?.pip ? "true" : "false";
}

function applyStatus(running) {
  if (running && state.cancelled && running.id === state.cancelled.id && Date.now() < state.cancelled.until) {
    state.cancelled = null; // lo que cancelaste terminó de arrancar: se cierra
    api.stop().catch(() => {});
  }
  const changed = running?.id !== state.running?.id;
  state.running = running;
  markPip();
  ui.status.setRunning(running);
  // PL-A: se cerró lo abierto con su botón enfocado: el foco pasa a Buscar (como los controles al irse el último).
  if (!running && ui.home.focusId === "running") ui.home.focus("search");
  if (!running && ui.tv.focusId === "running") ui.tv.focus("search");
  ui.tv.setPlaying(running?.live ?? null); // qué canal de TV está al aire (o ninguno)
  if (inTv()) renderHints();
  if (changed) { // "Jugar" <-> "Volver al juego" y el pie, sin esperar a moverse
    if (!inHome()) ui.hero.update(current(), glyphs(), { immediate: true, runningId: running?.id });
    if (inGames()) renderHints();
    renderHints();
    if (state.libraryLoaded) loadLibrary(); // la tarjeta "Abierto" de Continuar (y el destacado del Inicio)
  }
}

async function pollStatus() {
  try {
    applyStatus((await api.status()).running);
  } catch { /* el servidor puede estar reiniciando */ }
}

async function openQuick(context = null) {
  sound.play("menu");
  const [q, music] = await Promise.all([api.quick(), api.music().catch(() => null)]);
  return openMenu(quickMenu(q, { running: state.running, music, legion: state.legion === true }), nested(context));
}

async function pollSystem() {
  try {
    const system = await api.system();
    state.wifi = system.wifi;
    // BR-C: llegó un control (también uno que Edge no ve: lo cuenta el servidor): LB/RB asoman.
    const count = Array.isArray(system.players) ? system.players.length : 0;
    if (count > (state.padCount ?? count)) peekSections();
    state.padCount = count;
    ui.status.setSystem(system);
    // Se fue el último control con su indicador enfocado (MN-A: sin controles no se ve): el foco pasa a Buscar.
    if (ui.home.focusId === "pads" && ui.status.padsButton.hidden) ui.home.focus("search");
    if (ui.tv.focusId === "pads" && ui.status.padsButton.hidden) ui.tv.focus("search");
    setOnline(system.online !== false);
  } catch { /* idem */ }
}

/** Modo sin internet: tus juegos siguen; lo que necesita conexión se atenúa (base.css) y lo dice al abrirlo. Al volver la
 * conexión, todo se pone al día solo. */
function setOnline(online) {
  if (state.online === online) return;
  const was = state.online;
  state.online = online;
  if (online) state.offlineToldFor = null;
  document.body.toggleAttribute("data-offline", !online);
  if (was === undefined && online) return; // al arrancar con internet: nada que decir
  if (online) {
    ui.toast.show("Volvió el internet · Películas, series y TV en vivo otra vez", { tone: "success" });
    loadCuration();
    ui.tv.load({ force: true });
    ui.foryou.load({ force: true });
  } else {
    ui.toast.show("Sin internet · Tus juegos siguen aquí", { tone: "warn" });
  }
  if (inHome()) renderHome(); // el destacado: algo que sí funcione
}

// ---------------------------------------------------------------- películas y series
/** La ficha (película o serie): datos, reparto, episodios, Continuar / Ver / Versión. */
function openTitle(item, restoreFocus = null) {
  const ref = titleRef(item);
  if (!ref) return;
  if (ui.sources.isOpen) ui.sources.close();
  sound.play("open");
  ui.title.open(ref, openingFrom(), restoreFocus);
  renderHints();
  offerCoach("title-play", () => ui.title.isOpen && !ui.sources.isOpen);
}

/** De dónde se abre la ficha: la tarjeta enfocada en pantalla y su logo (el arte se abre desde ahí; el logo viaja). */
function openingFrom() {
  const view = inForYou() ? ui.foryou.el : inHome() ? ui.home.el : inGames() ? ui.games.el : ui.shelf.el;
  const node = view?.querySelector(".tile.is-focused, .foryou-mosaic__tile.is-focused, .card.is-focused");
  const rect = node?.getBoundingClientRect();
  if (!rect?.width) return null;
  const logo = node.querySelector(".tile--feature__logo, .foryou-mosaic__logo");
  const logoRect = logo?.getBoundingClientRect();
  return { rect, logoRect: logoRect?.width ? logoRect : null };
}

const { watch, trailer, launch, resumeRunning, playChannel } = createLaunching({
  state, ui, current: () => current(), openMenu: (...args) => openMenu(...args), openTitle: (item) => openTitle(item),
  openSearch: (query) => openSearch(query), pollStatus: () => pollStatus(), findItem: (id) => findItem(id),
  // De dónde vuela la portada: la tarjeta enfocada de la vista en pantalla (no la fila oculta).
  focusedRect: () => {
    const view = inHome() ? ui.home.el : inGames() ? ui.games.el : null;
    if (!view) return ui.shelf.focused();
    const node = view.querySelector(".card.is-focused") || view.querySelector(".tile.is-focused"); // la portada antes que el riel
    const rect = node?.getBoundingClientRect();
    return rect?.width ? { rect, ratio: Number(node.dataset.ratio) || rect.width / rect.height } : null;
  },
});

function openSources(play) {
  // Sin complementos que den versiones (corte S4): la guía de películas y series.
  const own = (state.settings?.addons?.entries || []).some((e) => e.on && !e.needs_key && e.template !== "opensubtitles");
  if (!state.hasSources && !own) return runCommand({ type: "movies-setup" });
  sound.play("menu");
  ui.sources.open(play);
  renderHints();
}

/** Buscar (botón Vista ⧉, la píldora de arriba o la tarjeta Buscar): juegos, películas y series. */
function openSearch(initial = "") {
  if (ui.search.isOpen) {
    if (initial) ui.search.open(initial);
    return;
  }
  sound.play("open");
  restoreSearchLayer();
  ui.search.open(initial);
  renderHints();
  offerCoach("advanced-search", () => ui.search.isOpen);
}

/** Deslizar con el dedo: de lado recorre la fila, de arriba abajo cambia de fila. */
function onSwipe({ r = state.focus.r, dc = 0, dr = 0 }) {
  if (dr) {
    const t = rowJump(state.rows, state.memory, state.focus.r, dr);
    return setFocus(t.r, t.c);
  }
  const from = r === state.focus.r ? state.focus.c : (state.memory[state.rows[r]?.id] ?? state.rows[r]?.startAt ?? 0);
  return setFocus(r, from + dc, { edge: dc < 0 ? "left" : "right" });
}

function pick(r, c) {
  // Ratón/táctil: el primer toque selecciona, el segundo abre, igual que A: una lista o un género abren su lista (antes
  // se trataban como un juego y, con uno abierto, preguntaba «¿Cerrar Hades? Para abrir Óscar»).
  if (r === state.focus.r && c === state.focus.c && !justTouched()) {
    const item = current();
    if (item?.source === "genre") return openGenre(item);
    if (item?.source === "collection") return openCollection(item);
    if (item?.source === "coming") return item.coming.imdb ? openTitle(item) : toggleComing(item); // EN5: su ficha (la campana, Y)
    // Lo mismo que A: una descarga a medias dice cómo va y lo que baja en la nube abre su hoja (RX1-TV-A), no se reproduce.
    if (item?.download && item.download.status !== "done") return openMenu(downloadMenu(item));
    if (item?.request && item.request.state !== "ready") return runCommand({ type: "rd-request-menu", hash: item.request.hash, row: true });
    return launch(item);
  }
  setFocus(r, c);
}

/**
 * EN5 «Llega pronto» (3 dic 2026): A (o el clic, o el dedo) pide el aviso de ese estreno o lo quita. Cambia al instante en la
 * tarjeta y, si el servidor no lo guarda, regresa y lo dice. Ese día la TV avisa en pantalla (api/foryou.py · tell_due).
 */
async function toggleComing(item) {
  const card = document.querySelector(".is-focused.card--coming");
  // La tarjeta, el botón de arriba («Avísame» / «Quitar el aviso») y el pie dicen lo mismo al instante.
  const show = (on) => {
    if (card) setReminded(card, item, on);
    else item.coming.reminded = on;
    if (current() === item) ui.hero.update(item, glyphs(), { immediate: true, runningId: state.running?.id });
    renderHints();
  };
  const on = !item.coming.reminded;
  sound.play("select");
  show(on);
  try {
    await api.comingRemind(item.coming.tmdb_id, item.title, item.coming.release, on);
    // Pedirlo otra vez lo quita (4 dic 2026, como el iPhone): «Ya no te aviso» con «Deshacer» (Y, o tocar el aviso).
    if (on) ui.toast.show(`Te aviso el ${item.coming.date}`, { tone: "success", detail: item.title });
    else undoable("Ya no te aviso", item.title, () => toggleComing(item));
  } catch (err) {
    show(!on);
    ui.toast.show("No pude guardar el aviso", failure(retry(() => toggleComing(item)), { err }));
  }
}

// En todas las filas (no solo las de la sección): también llega desde Buscar.
const findItem = (id) => state.allRows.flatMap((row) => row.items).find((i) => i.id === id);

/** Submenú: B regresa al menú del que vienes. */
/** ¿Sigue a la vista la hoja de la que salió un cambio en su sitio? (si ya la dejaste, no se reabre) */
const stillThere = (context) => !context?.busy?.stale && (context?.isCurrent?.() ?? true);
const nested = (context) => (context ? { stack: [...context.stack, { menu: context.menu, index: context.index }], busy: context.busy } : {});

// Los comandos de la consola, de las cuentas y de tu biblioteca viven en su propia tabla (app/*-commands.js);
// aquí quedan los de ver y jugar. Se arma al primer uso: para entonces todo lo de abajo ya existe.
let commandTable = null;
function commands() {
  if (commandTable) return commandTable;
  const torrentioMenus = { main: (entry) => torrentioMenu(entry, state.settings?.languages || [], state.settings?.realdebrid?.service), languages: torrentioLanguagesMenu, language: torrentioLanguageMenu, add: torrentioLanguageAddMenu,
    qualities: torrentioQualitiesMenu, providers: torrentioProvidersMenu };
  const deps = { UNDO_MS, openSources, cloudSay, debridConnectMenu, debridLogin, debridServiceMenu, debridSignupMenu, debridCancelMenu, deviceMenu, deviceRemoveMenu, explainerMenu, torrentioMenus, moviesSetupMenu, addonMenu, alexaMenu, api, applySettings, artConfirmMenu, capturesMenu, closeAppConfirmMenu, controlsMenu, debridAccountMenu, debridRequestMenu, debridRequestsMenu, diagnosticsMenu, edenBuildMenu, emulatorMenu, emulatorsMenu, exitMenu, phoneGamesMenu, phoneGameUncarryMenu, switchPrepMenu, fixTitle, folderMenu, foldersMenu, genreNames, keysMenu, launch, loadCuration, loadDownloads, loadLibrary, memoryMenu, nested, offerUndoHide, addToList, removeFromList, onedriveFolderMenu, onedriveMenu, openListItem, openMenu, openQuick, openTitle, playerMenu, playersMenu, playersRestartMenu, pollStatus, powerConfirmMenu, powerMenu, quickMenu, rememberedMenu, renderHints, resumeRunning, runnerMenu, sendToPhone, setupMenu, sound, state, stillThere, stopMenu, toggleSave, tourMenu, traktAccountMenu, tvSetupMenu, ui, undoable, updateMenu, voiceGroupMenu, voiceHelpMenu, voiceLogMenu, voicePlaceMenu, watch, windowsMenu };
  commandTable = { ...systemCommands(deps), ...accountCommands(deps), ...libraryCommands(deps), ...yoursCommands({ ...deps, openMatch, openShowcase, openFilter, setUnseeded }),
    ...savedTable(), ...viewingsCommands({ ...deps, openListForm }) };
  return commandTable;
}

async function runCommand(command, context = null) {
  try {
    const run = commands()[command.type];
    if (run) return await run(command, context);
    switch (command.type) {
      case "launch":
        return launch(findItem(command.id), command.runner || null, { confirmed: !!command.confirmed, keep: !!command.keep, roomChecked: !!command.roomChecked, again: !!command.again });
      case "before-play-close": { // «Antes de jugar»: cerrar lo que estorba y abrir el juego
        let freed = 0;
        for (const exe of command.exes || []) freed += (await api.closeApp(exe).catch(() => ({ freed_mb: 0 }))).freed_mb || 0;
        if (freed) ui.toast.show(`${(freed / 1024).toFixed(1)} GB libres de más`, { tone: "success" });
        return launch(findItem(command.id), command.runner || null, { roomChecked: true });
      }
      case "watch":
        return watch({ ...command.play, keep: !!command.keep }, { confirmed: true });
      case "trailer": // «Cerrar y abrir» el tráiler, tras la pregunta de un juego que estaba abierto
        return trailer({ ...command.play, keep: !!command.keep }, { confirmed: true });
      case "tv": // «Cerrar y abrir» el canal, tras la pregunta de un juego que estaba abierto
        return playChannel(command.channel, command.category, { confirmed: true, keep: !!command.keep });
      case "title":
        return openTitle(findItem(command.id));
      case "game-page":
        ui.sheet.close();
        return openGamePage(findItem(command.id));
      case "title-ref":
        return openTitle(command.ref);
      case "search": // también ☰ › Buscar: la hoja se cierra y queda Buscar
        ui.sheet.close();
        return openSearch(command.query || "");
      case "media-goto": { // Ir a…: los grupos de la sección, con una palomita en el que estás
        const here = state.rows?.[state.focus.r]?.group;
        const present = GROUPS.filter((g) => state.rows.some((row) => row.group === g.id));
        // M·B9 (ronda 3): el foco empieza en el grupo donde estás (el de la ✓), no en «Destacados».
        return openMenu({ title: "Ir a…", options: present.map((g) => ({ icon: "list", label: groupLabel(g), value: g.id === here ? "✓" : "",
          command: { type: "media-goto-row", group: g.id } })) }, { ...nested(context), index: Math.max(0, present.findIndex((g) => g.id === here)) });
      }
      case "media-goto-row": {
        const to = state.rows.findIndex((row) => row.group === command.group);
        if (to >= 0) { sound.play("select"); setFocus(to, state.memory[state.rows[to].id] ?? state.rows[to].startAt ?? 0); }
        return;
      }
      case "media-show":
        return openMenu({ title: "Mostrar", options: MEDIA_FILTERS.map(([k, label]) => ({ icon: "trailer", label, value: k === mediaFilter ? "✓" : "",
          command: { type: "media-filter", value: k } })) }, nested(context));
      case "media-filter":
        mediaFilter = command.value;
        storage.set("orbital.media.filter", mediaFilter);
        sound.play("select");
        paintMediaKinds();
        buildCuration();
        if (kindFocus != null) ui.shelf.rest(true); // T5: el foco sigue en las pestañas
        return;
      case "decide":
        ui.sheet.close();
        return openDecide();
      case "decide-not-today": // Opciones (Y) de «Elige entre tres» (TD-A; antes ☰, AD-5)
        ui.sheet.close();
        // DE1 (como el iPhone): «Hoy no · Deshacer» y «Ya no te la sugiero · Deshacer».
        return decideScreens.decide.notToday().then((done) => done && undoable("Hoy no", done.title, done.undo));
      case "decide-dismiss":
        ui.sheet.close();
        return decideScreens.decide.notInterested().then((done) => done && undoable("Ya no te la sugiero", done.title, done.undo));
      case "save-open": // «Guardar en…» desde Opciones (como el iPhone): la misma hoja que en la ficha
        ui.sheet.close();
        return openSave({ kind: command.kind, id: command.id, title: command.title, library: !!command.library });
      case "art-menu":
        return openMenu(artMenu(command.item), nested(context));
      case "section":
        sound.play("select");
        return goToSection(command.id);
      case "view-capture":
        sound.play("open");
        captureFrom = context ? { options: { stack: context.stack }, first: context.index - command.index } : null;
        ui.viewer.open(state.captures || [], command.index);
        return renderHints();
      case "trakt-link": // un código para escribir en trakt.tv/activate (el aviso llega por SSE)
        sound.play("open");
        traktFrom = { context };
        ui.traktLink.open();
        return renderHints();
      case "coach-reset": // F3: Ajustes › Aprende › «Volver a ver los avisos»
        sound.play("select");
        return resetCoach();
      case "rd-code": // RC1: un código para real-debrid.com/device, como Trakt (el aviso llega por SSE)
        sound.play("open");
        traktFrom = { context };
        ui.traktLink.open("realdebrid");
        return renderHints();
      case "phone-link": // un QR para la cámara del iPhone: la app queda conectada sin escribir nada
        sound.play("open");
        phoneFrom = { context };
        ui.phoneLink.open();
        return renderHints();
      case "rd-connect": // Conectar Real-Debrid: pegarla aquí o con el QR desde cualquier celular (CA2-A, TEC-4)
        sound.play("open");
        loginFrom = { context };
        ui.login.open(debridLogin(command.service, !!command.change));
        return renderHints();
      case "rd-remote-confirm": {
        const res = await api.debridRemoteConfirm(command.code);
        ui.sheet.close();
        return debridSaved(res);
      }
      case "rd-remote-cancel":
        api.remoteInputCancel(command.code).catch(() => {});
        sound.play("back");
        ui.sheet.close();
        return renderHints();
      case "os-connect":
        sound.play("open");
        loginFrom = { context };
        ui.login.open({ ...OPENSUBTITLES_FORM, submit: (values, signal) => api.openSubtitlesLogin(values.username.trim(), values.password, signal) });
        return renderHints();
      case "os-account":
        return openMenu(opensubtitlesMenu(state.settings.opensubtitles));
      case "os-disconnect": {
        const status = await api.openSubtitlesLogout();
        sound.play("select");
        ui.toast.show("Quité tu cuenta de OpenSubtitles", { tone: "success" });
        return applySettings({ ...state.settings, opensubtitles: status });
      }
      case "keys":
        if (!KEY_FORMS[command.service]) return;
        sound.play("open");
        loginFrom = { context };
        ui.login.open(keysForm(command.service));
        return renderHints();
      case "keys-remove": {
        const status = command.service === "onedrive" ? await api.onedriveClient("")
          : await api.forYouKeys(command.service, KEY_FORMS[command.service].fields.map(() => ""));
        loginFrom = { context };
        return keysSaved(KEY_FORMS[command.service], status, { removed: true });
      }
      case "onedrive-link": // un código para microsoft.com/link (el aviso llega por SSE)
        sound.play("open");
        traktFrom = { context };
        ui.traktLink.open(command.write ? "onedrive-write" : "onedrive");
        return renderHints();
      case "stay":
        if (context && stillThere(context)) ui.sheet.open(context.menu, { index: context.index, stack: context.stack });
        return renderHints();
      case "back": { // «Cancelar» en una pregunta: al menú de antes, donde estabas
        const previous = context?.stack?.at(-1);
        if (previous) ui.sheet.open(previous.menu, { index: previous.index, stack: context.stack.slice(0, -1) });
        sound.play("back");
        return renderHints();
      }
      case "close":
        return sound.play("back");
    }
  } catch (err) {
    sound.play("error");
    // El título dice qué se intentaba (la opción del menú, JT-11); lo que dijo el servidor, en el detalle (nunca un error de
    // JavaScript: serverDetail lo calla) y el arreglo es hacerlo otra vez (OT-3).
    ui.toast.show(triedTitle(context?.menu?.options?.[context.index]?.label), failure(retry(() => runCommand(command, context)), { err }));
  }
}

function openMenu(menu, options = {}) {
  if (!menu || options.busy?.stale) return;
  sound.play("menu");
  ui.sheet.open(menu, options);
  renderHints();
}

/** «Zelda oculto · Y Deshacer»: unos segundos para arrepentirse (Y o tocar el aviso). */
const UNDO_MS = 8000;
const { openSave, toggleSave, removeFromList, addToList, restoreSearchLayer, savedInNewList } = createListEditing({ api, ui, sound, openMenu,
  renderHints, offerToastAction, UNDO_MS, mediaItems, unkeyOf, buildCuration, curatedItem, titleRef });

// --- Guardado y tus listas (el gestor tipo Trakt, olas 1 y 2: app/saved-commands.js) ------------------------------------
let savedCommandsTable = null;
function savedTable() {
  savedCommandsTable ??= savedCommands({ api, nested, openMenu, renderHints, sound, ui, undoable, openListForm, traktLinked, savedInNewList,
    downloads: () => downloadsList.map(downloadItem),
    started: () => (state.allRows?.find((r) => r.id === "continue")?.items ?? []).map((i) => i.meta_id || i.extra?.meta_id).filter(Boolean),
    openCollectionList: ({ id, title }) => openCollection({ collection: { type: "list", source: "trakt", list: { id, title, meta: "Tu lista" } } }) });
  return savedCommandsTable;
}

/** El nombre de una lista (nueva o cambiada), con el teclado de la tele. */
function openListForm({ title, lead = "", submitLabel, value = "", submit, done, eyebrow = "Tus listas", optional = false }) {
  sound.play("open");
  // Una lista: «Nombre»; tu nota (ola 3): «Tu nota», que puede quedar vacía (así se borra).
  ui.login.open({ id: optional ? "note-form" : "list-form", eyebrow, title, lead, submitLabel, missing: "Ponle nombre a la lista",
    fields: [{ name: "name", label: optional ? "Tu nota" : "Nombre", value, forget: true, optional }],
    submit: async (values) => ({ res: await submit(values), values }), done });
  renderHints();
}

/** «Ordenar a mano» terminó: tu orden se guarda en Trakt (necesita internet). */
async function saveOrder(editable, ids) {
  if (!/^list:\d+$/.test(editable?.where || "")) return;
  try {
    await api.manageList("reorder", { where: editable.where, ids });
    sound.play("success");
    ui.toast.show("Guardé tu orden", { tone: "success", detail: editable.name });
  } catch (err) {
    sound.play("error");
    ui.toast.show("No pude guardar tu orden", failure(retry(() => saveOrder(editable, ids)), { err, detail: editable.name }));
  }
}

/** Un cambio con «Deshacer» (Y mientras se ve el aviso; con el mouse o el dedo, en el aviso): el gestor de lo tuyo. */
function undoable(message, detail, undo, { label = "Deshacer", tone = "info", rating = false } = {}) {
  ui.toast.show(message, { tone, detail: detail || "", duration: UNDO_MS, rating,
    ...offerToastAction({ label, button: "options", duration: UNDO_MS, run: () => runUndo(undo) }) });
}

/** Deshacer (o lo que diga el aviso): si no se pudo, el aviso lo dice y ofrece intentarlo otra vez. */
function runUndo(undo) {
  Promise.resolve(undo()).then(() => sound.play("select")).catch((err) => {
    sound.play("error");
    ui.toast.show("No pude deshacerlo", failure(retry(() => runUndo(undo)), { err }));
  });
}

/** Un aviso de voz con acción («No era eso», «Lo que puedes decir»): el botón que la hace mientras se ve, y con el mouse o
 *  el dedo se toca en el aviso. */
function offerVoiceAction(voiceAction) {
  state.voiceAction = { ...voiceAction, until: Date.now() + UNDO_MS };
  return { duration: UNDO_MS, action: { label: voiceAction.label, glyph: state.modality === "touch" ? "" : glyphs()[voiceAction.button],
    onPress: () => runVoiceAction() } };
}

async function runVoiceAction() {
  const voiceAction = state.voiceAction;
  state.voiceAction = null;
  ui.toast.dismiss();
  if (!voiceAction) return;
  if (voiceAction.kind === "undo") return voiceAction.run();
  if (voiceAction.kind === "guide") return runCommand({ type: "alexa-menu" });
  // «No era eso»: cierra lo que abrió (como B en la pantalla de carga: no cuenta como jugado) y busca lo que oyó.
  sound.play("back");
  ui.launch.hide();
  await api.stop({ cancelled: true }).catch(() => {});
  return openSearch(voiceAction.query);
}
function offerUndoHide(command) {
  const undo = { id: command.id, until: Date.now() + UNDO_MS, where: focusKey() };
  state.undoHide = undo;
  const title = command.title || "Listo";
  // Como el «Deshacer ›» del iPhone: la acción a la derecha, con el botón que la hace (con el dedo, solo la palabra).
  ui.toast.show(`${title} oculto`, { duration: UNDO_MS, action: { label: "Deshacer", glyph: state.modality === "touch" ? "" : glyphs().options,
    onPress: () => undoHide(undo) } });
}

/** Dónde está el foco ahora (sección y lugar): Y deshace solo si no te has movido. */
function focusKey() {
  const spot = inHome() ? ui.home.focusId : inGames() ? ui.games.focusId : inTv() ? ui.tv.focusId : `${state.focus.r}:${state.focus.c}`;
  return `${state.section}|${spot}`;
}

const canUndoHide = () => state.undoHide && Date.now() < state.undoHide.until && state.undoHide.where === focusKey();

async function undoHide(undo = state.undoHide) {
  if (!undo || state.undoHide !== undo) return;
  state.undoHide = null;
  ui.toast.dismiss();
  try {
    await api.setPrefs(undo.id, { hidden: false });
    sound.play("select");
    ui.toast.show("Vuelve a estar en tu biblioteca", { tone: "success" });
    await loadLibrary({ keepId: undo.id });
  } catch (err) {
    sound.play("error");
    ui.toast.show("No pude regresarlo a tu biblioteca", failure(retry(() => { state.undoHide = undo; return undoHide(undo); }), { err }));
  }
}

// Cuánto después de la última repetición se suelta «mantenida»: un poco más que el intervalo de repetición del mando
// para no parpadear entre pasos. No es una animación (esas usan los tokens de duración).
const HOLD_RELEASE_MS = 260;
let holdTimer = 0;
function handleAction(action, { repeat = false } = {}) {
  // Con el planeta en pantalla no se ve nada: un Enter abría un juego (o el menú) a ciegas.
  if (boot.blocking) return;
  // Mantener una flecha: las filas se deslizan más rápido para seguirle el paso (antes el foco avanzaba cada 60 ms y la
  // animación duraba más que eso: se veía arrastrado). base.css: body[data-holding].
  if (repeat) {
    document.body.dataset.holding = "";
    clearTimeout(holdTimer);
    holdTimer = setTimeout(() => { delete document.body.dataset.holding; }, HOLD_RELEASE_MS);
  }
  stir();
  if (saver.wake()) return; // con el protector de pantalla, el primer botón solo lo quita
  spotlightIdle = Date.now(); // el carrusel de Destacados espera mientras te mueves (y vuelve a dar su vuelta)
  spotlightTurns = 0;
  // Y justo después de ocultar algo: deshacer (si no hay un menú u otra vista encima).
  if (action === "options" && canUndoHide() && !ui.sheet.isOpen && !topOverlay()) {
    return undoHide();
  }
  // Un aviso de voz con acción a la vista: B «No era eso» o ☰ «Lo que puedes decir» (lo dice el aviso con su botón).
  if (state.voiceAction && Date.now() < state.voiceAction.until && action === state.voiceAction.button && !ui.sheet.isOpen) {
    return runVoiceAction();
  }
  // Un aviso con acción a la vista (offerToastAction): su botón la hace.
  if (state.toastAction && Date.now() < state.toastAction.until && action === state.toastAction.button && !ui.sheet.isOpen
    && !ui.launch.visible) {
    const { run } = state.toastAction;
    state.toastAction = null;
    document.body.dataset.toastOwns = "";
    ui.toast.dismiss();
    return run();
  }
  // 1: ☰ en la ficha o en Fuentes abre el menú (antes pasaba a la búsqueda de abajo, que dictaba).
  if (action === "menu" && !ui.sheet.isOpen && (ui.title.isOpen || ui.sources.isOpen) && !ui.launch.visible) {
    return openMenu(mainMenu({ running: state.running, hiddenCount: state.hidden, canExit: state.canExit, alexa: state.alexa, glyphs: glyphs() }));
  }
  if (ui.launch.visible) {
    if (action === "back") { // B: cancelar, por si lo abriste sin querer (antes solo escondía la pantalla y se abría igual)
      cancelLaunch();
    } else if (action === "select") {
      sound.play("error"); // A no hace nada aquí: que se note (la pantalla dice «B Cancelar»)
    }
    return;
  }
  if (ui.sheet.handle(action, { repeat })) {
    if (action === "back") {
      sound.play("back");
      // Saliste de una hoja que esperaba al servidor: lo de atrás responde ya (no 3 s después).
      if (menuBusy && !menuBusy.done) { menuBusy.stale = true; menuBusy = null; }
    }
    return renderHints();
  }
  if (menuStillLoading(action)) return;
  // NQ-5: R3 o D abren «Decide por mí» desde cualquier sección. Con otra vista encima (la ficha, una lista) no: se
  // abriría detrás de ella; con «Decide por mí» ya abierta, tampoco.
  if (action === "decide") {
    if (topOverlay()) return sound.play("edge");
    return runCommand({ type: "decide" });
  }
  // Vistas a pantalla completa (OVERLAYS): la de más arriba se queda con el botón.
  if (overlays().some((view) => view.handle(action, { repeat }))) return renderHints();
  if (inForYou()) return handleForYou(action, { repeat });
  if (inTv()) return handleTv(action, { repeat });
  if (inHome()) return handleHome(action, { repeat });
  if (inGames()) return handleGames(action, { repeat });
  return handleRows(action, { repeat });
}

/** Una opción del menú esperaba al servidor: B la cancela y, mientras tanto, lo de atrás no recibe el botón (true). */
function menuStillLoading(action) {
  if (!menuBusy) return false;
  if (action === "back" && !menuBusy.done) { // B mientras un submenú carga: se cancela (antes aparecía después)
    menuBusy.stale = true;
    menuBusy = null;
    sound.play("back");
    renderHints();
    return true;
  }
  if (performance.now() < menuBusy.until) return !topOverlay();
  // ya puedes moverte: si la opción sigue esperando, su menú ya no se abre encima de lo que hagas
  if (!menuBusy.done) menuBusy.stale = true;
  menuBusy = null;
  return false;
}

/** Las filas de portadas (Películas y series). */
function handleRows(action, { repeat = false } = {}) {
  if (kindFocus != null) return handleKinds(action);
  if (action === "select" && state.section === "media" && !state.rows.length && curationFailed) return retryCuration(); // su botón enfocado
  const { r, c } = state.focus;
  const item = current();
  switch (action) {
    case "up": {
      if (r === 0 && state.section === "media" && !repeat) return enterKinds(); // T5: arriba de la primera fila, las pestañas
      const t = rowJump(state.rows, state.memory, r, -1); return setFocus(t.r, t.c);
    }
    case "down": { const t = rowJump(state.rows, state.memory, r, 1); return setFocus(t.r, t.c); }
    case "left": return setFocus(r, c - 1, { edge: "left", repeat });
    case "right": { const moved = setFocus(r, c + 1, { edge: "right", repeat }); moreYears(); return moved; }
    case "prevsection": return stepSection(-1);
    case "nextsection": return stepSection(1);
    case "pageleft":
    case "pageright": {
      // «Porque viste»: RT salta de tus títulos a lo sugerido y LT regresa (si ya estás de ese lado, pasa de grupo).
      const jump = state.section === "media" ? stageJump(state.rows[r], c, action === "pageright" ? 1 : -1) : null;
      if (jump != null) { sound.play("move"); return setFocus(r, jump); }
      // Películas y series: LT/RT pasan de grupo en grupo (Plataformas, Premios, Estudios…), como de consola en Juegos.
      if (state.section === "media" && state.rows.some((row) => row.group)) {
        const to = groupJump(state.rows, r, action === "pageright" ? 1 : -1);
        if (to == null) return;
        sound.play("move");
        return setFocus(to, state.memory[state.rows[to].id] ?? state.rows[to].startAt ?? 0);
      }
      return setFocus(r, c + (action === "pageright" ? 5 : -5), { edge: action === "pageright" ? "right" : "left", repeat });
    }
    case "select": {
      if (item?.source === "genre") return openGenre(item); // Por género: su lista completa
      if (item?.source === "collection") return openCollection(item);
      if (item?.source === "coming") return item.coming.imdb ? openTitle(item) : toggleComing(item); // EN5: su ficha (la campana, Y)
      if (item?.download && item.download.status !== "done") return openMenu(downloadMenu(item)); // aún no está: cómo va
      // RX1-TV-A: lo que baja en la nube abre su hoja (cuánto lleva, «Cancelar pedido»); lo listo arranca, como Seguir viendo.
      if (item?.request && item.request.state !== "ready") return runCommand({ type: "rd-request-menu", hash: item.request.hash, row: true });
      return launch(item);
    }
    case "search": return openSearch();
    case "alt": {
      if (item?.source === "coming") return item.coming.imdb ? openTitle(item) : sound.play("error"); // EN5: X también, su ficha
      if (isWatchable(item)) return openTitle(item); // X = la ficha, en todas las pantallas
      const alt = alternativeRunner(item);
      if (alt) return launch(item, alt.id);
      return sound.play("error"); // X sin nada que hacer: un "no" suave en vez de silencio
    }
    case "options":
      if (item?.source === "coming") return toggleComing(item); // EN5 (3 dic 2026): Y pide o quita el aviso (la campana)
      if (item?.source === "genre" || item?.source === "collection") return sound.play("error"); // una lista no tiene opciones
      if (item?.download) return openMenu(downloadMenu(item));
      if (item?.request) return runCommand({ type: "rd-request-menu", hash: item.request.hash, row: true }); // su hoja, también ya listo
      return openMenu(gameMenu(item, { running: state.running, phone: state.phone, switchPrep: state.switchPrep, trakt: traktLinked(),
        list: state.rows[r]?.group === "milista" && mediaLists.some((l) => l.id === "watchlist") ? { where: "watchlist", name: "Mi lista" } : null }));
    case "menu":
      if (state.section === "media") return openMenu(mediaMenu());
      return openMenu(mainMenu({ running: state.running, hiddenCount: state.hidden, canExit: state.canExit, alexa: state.alexa, glyphs: glyphs() }));
    case "back":
    case "home": // B: al principio de la sección; si ya estás ahí, a la sección Inicio
      if (r || c) { sound.play("back"); setFocus(0, 0, { silent: true }); }
      else if (state.section !== "home") goToSection("home", -1);
      return;
    case "refresh": return loadLibrary({ refresh: true });
  }
}

/** Botones en el Inicio: moverse por posición (spatial), A/X/Y sobre lo enfocado, lo demás igual. */
// TV en vivo, los botones (app/tv-screen.js).
const { tvFocused, tvActivate, handleTv, tvRefresh } = createTvScreen({ state, ui, glyphs, inTv, barFocus, searchDetour, renderHints, goToSection, stepSection, openSearch,
  openMenu, traktLinked, resumeRunning, playChannel, runCommand: (...args) => runCommand(...args) });

// ---------------------------------------------------------------- eventos del servidor (app/server-events.js)
const { handleEvent, openView } = createServerEvents({ state, ui, openSearch, openTitle, goToSection, applyStatus, openMenu, findItem,
  handleAction, padWake: () => { input.wake({ fresh: true }); stir(); }, remoteText, applySettings, deferred, openQuick, pollSystem,
  loadLibrary, pollStatus, runCommand, offerVoiceAction, downloadProgress, loadDownloads, buildCuration, traktFrom: () => traktFrom,
  phoneFrom: () => phoneFrom, loadCuration, markPip, boot, warnDebridExpiry, traktLinked, traceInput, reportUiNow });

// ---------------------------------------------------------------- arranque
// Con un video a pantalla completa el mando es del video, aunque Windows le deje el foco a Orbital (detrás): el servidor
// se lo pasa al reproductor y aquí no se hace nada (antes A pausaba Y le daba «Ver» a la ficha: salía la carga con el logo).
const videoInFront = () => state.running?.id === "media:player" && state.running.front === true;
// Quieta, Orbital suelta el mando del navegador (pads.js: le costaba a Edge ~14 % de un núcleo sin parar) y el primer botón
// le llega del servidor, que ya lee XInput para Home. Solo si el servidor ve un mando XInput y todos los que ve el
// navegador lo son: un mando que solo ve el navegador (DInput, uno de PlayStation) no se suelta nunca.
const padServer = { xinput: false, others: false };
// Así nombra Edge a un mando XInput (entrada.log: «Xbox 360 Controller for Windows (STANDARD GAMEPAD)»); los controles de la
// Legion en DInput llegan como «Legion-Controller … (Vendor: 17ef …)» y esos el servidor no los ve.
const XINPUT_ID = /xinput|xbox/i;
const tellPad = (listening) => api.uiPad(listening).then((r) => { padServer.xinput = !!r.xinput; padServer.others = !!r.others; }).catch(() => {});
const input = createInput({
  // Con la pantalla de carga a la vista, el botón es de Orbital aunque mpv ya esté al frente (tráiler, canal): B cancela
  // (antes se ignoraba y el tráiler o el canal se abrían igual; regresión S3-A6).
  onAction: (action, options) => {
    if (videoInFront() && !ui.launch.visible) return;
    feel(action, options); // hacia dónde vas y el hundido de A (core/feel.js)
    // AR-1/AR-2: B, ↕ y la tecla de Buscar cuentan para aprenderlos (una pulsación, no lo que repite al mantener).
    if (!options?.repeat && !boot.blocking) {
      const learnId = { back: "back", up: "rows", down: "rows", search: "search" }[action];
      if (learnId) learner.use(learnId);
    }
    keyAction = action;
    try { handleAction(action, options); } finally { keyAction = null; }
    reportUiSoon(); // también si solo cambió lo enfocado (no todas las vistas repintan el pie al moverse)
  },
  onModality: setModality,
  onTouch: () => { if (state.modality !== "touch") touchSince = performance.now(); }, // el aspecto cambia tras su clic
  // Con un teclado físico, en Buscar se escribe directo (las letras no son atajos ahí).
  // Un formulario no borra por palabras (es una clave o una contraseña): ahí Retroceso mantenido sigue de letra en letra.
  onText: (char) => { if (videoInFront()) return; (ui.login.isOpen ? ui.login.type(char === ERASE_WORD ? "\b" : char) : ui.search.type(char)); renderHints(); }, // Enter salta a resultados: «Abrir»
  typing: () => !ui.sheet.isOpen && (ui.login.typing || (ui.search.typing && !ui.title.isOpen && !ui.sources.isOpen && !ui.filter.isOpen)),
  onTrace: (entry) => traceInput(entry),
  resting: () => document.body.dataset.still !== undefined,
  // `others`: un mando conectado que el servidor no lee. Edge solo lo enseña tras un botón apretado MIENTRAS lo lee: suelto, nunca
  // aparecía y ese mando no hacía nada (el servidor lo busca cada 3 s y, si lo encuentra, manda «pad-wake»).
  canSleep: (pads) => padServer.xinput && !padServer.others && pads.filter(Boolean).every((pad) => XINPUT_ID.test(pad.id || "")),
  onReading: (listening) => tellPad(listening),
  onError: (err, where) => reportError(err, { kind: "pad", ...where }), // el mando sigue; el fallo queda anotado (A3)
});
tellPad(true);
// Protector de pantalla (Ajustes › Pantalla y sonido): tras un rato sin tocar nada, el mosaico de Para ti a pantalla
// completa, solo con la hora (como el de Game Glance, con tus juegos y películas). Nunca con un juego o un video al frente
// (Orbital ni se ve) ni con una ficha o un menú abiertos; cualquier botón, toque o voz lo quita y vuelve a donde estabas.
const saver = (() => {
  let last = Date.now();
  let back = null; // la sección donde estabas
  const minutes = () => Number(state.settings?.screensaver_minutes ?? 10);
  // Un juego o un video al frente (también un video EN PAUSA: antes, con la película pausada diez minutos, el protector se
  // ponía detrás del video y al volver ya estaba ahí, sin avanzar y con pósters sin cargar).
  const playing = () => !!state.running && (!state.running.paused || state.running.front === true);
  const busy = () => document.hidden || !state.libraryLoaded || boot.blocking || ui.sheet.isOpen || topOverlay() || ui.launch.visible
    || playing();
  function start() {
    if (!visibleSections(state.allRows).some((s) => s.id === "foryou")) return; // sin Para ti, no hay mosaico
    back = state.section;
    document.body.dataset.screensaver = "true";
    goToSection("foryou");
    ui.foryou.screensaver(true);
  }
  return {
    get active() { return back !== null; },
    wake() {
      last = Date.now();
      if (back === null) return false;
      const to = back;
      back = null;
      delete document.body.dataset.screensaver;
      ui.foryou.screensaver(false);
      goToSection(to);
      return true;
    },
    check() {
      // Mientras ves o juegas, los botones van al video o al juego y Orbital no se entera: el rato sin tocar nada empieza a
      // contar cuando vuelves (si no, el protector salía a los 15 s de regresar de una película).
      if (playing()) last = Date.now();
      if (back !== null || !minutes() || busy() || Date.now() - last < minutes() * 60_000) return;
      // Antes de ponerlo, se pregunta al servidor qué hay abierto: si se perdió un aviso de «status» (la conexión se
      // reinició), la página creía que no había nada y el protector salía detrás del video (Fernando, 2 nov 2026).
      api.status().then(({ running }) => {
        applyStatus(running);
        if (back === null && !busy()) start();
      }).catch(() => {});
    },
    /** Orbital vuelve a verse con el protector puesto: el mosaico sigue su deriva y trae sus pósters (tapado, el navegador
     * no anima ni carga imágenes, y se quedaba congelado y con huecos). */
    resume() {
      if (back !== null) ui.foryou.screensaver(true);
    },
  };
})();
document.addEventListener("visibilitychange", () => { if (!document.hidden) saver.resume(); });
window.addEventListener("focus", () => saver.resume());
setInterval(() => saver.check(), 15_000);
for (const type of ["pointerdown", "wheel", "touchstart"]) document.addEventListener(type, () => { stir(); saver.wake(); }, { capture: true, passive: true });

// Quieta (body[data-still]): tras un rato sin tocar nada, y al instante si Orbital no está al frente (un juego o un video
// encima), el mando se lee 15 veces por segundo en vez de 60 (input.js). Cualquier botón, toque o volver a Orbital la despierta.
const STILL_MS = 12_000;
let stillTimer = 0;
function stir() {
  lastStir = performance.now();
  input.wake(); // si el mando estaba suelto (quieta), se vuelve a tomar
  delete document.body.dataset.still;
  clearTimeout(stillTimer);
  stillTimer = setTimeout(() => { document.body.dataset.still = ""; }, STILL_MS);
}
function settle() {
  clearTimeout(stillTimer);
  document.body.dataset.still = "";
}
window.addEventListener("blur", settle);
window.addEventListener("focus", stir);
document.addEventListener("visibilitychange", () => (document.hidden ? settle() : stir()));
stir();

// Al volver la conexión (Orbital se reinició), la biblioteca y el estado se piden otra vez.
api.events(handleEvent, { onReconnect: () => { loadLibrary(); pollStatus(); } });
// Al volver a la ventana (p. ej. tras cerrar un juego) refresca recientes y tiempo jugado, y salen
// los avisos que esperaban a que Orbital se viera (memoria).
document.addEventListener("visibilitychange", () => {
  if (!document.hidden) {
    // Home con un juego o un video abierto: Orbital al frente también aterriza (antes solo al cerrarlo).
    if (state.running && !ui.launch.visible) boot.land();
    pollStatus();
    pollSystem(); // lo que no se preguntó mientras un juego tapaba a Orbital
    refreshPhone();
    if (curationDue) wantCuration();
    loadLibrary();
    for (const event of deferred.take()) handleEvent(event);
  }
});
document.body.dataset.input = state.modality;
ui.foryou.setGlyphs(glyphs());
ui.tv.setGlyphs(glyphs());
// Los controles de la Legion Go, sueltos, a veces llegan en modo DInput o «Dual DInput»: Windows no los da como control de
// Xbox y nada los usa (Orbital tampoco: sus ejes no sirven). Al despertar suelen llegar así unos segundos y Legion Space los
// pasa solo a XInput (entrada.log: 6 s): se espera y, si siguen así sin otro control que sirva, se dice cómo cambiarlos
// (lo que enseña Legion Space), una vez.
let legionTip = false;
const legionStuck = () => {
  const pads = readPads().filter(Boolean);
  return !pads.some(usablePad) && pads.some((pad) => /legion/i.test(pad.id || ""));
};
// Un mando que llega o se va cambia si se puede soltar el del navegador: se le vuelve a preguntar al servidor (si no, tras
// desconectar uno de PlayStation, `others` se quedaba en sí y Edge seguía leyendo el mando sin parar: ~11 % de un núcleo).
onPadDisconnected(() => tellPad(true));
onPadConnected((gamepad) => {
  tellPad(true);
  peekSections(); // BR-C: llegó un control: LB/RB asoman
  if (legionTip || usablePad(gamepad) || !/legion/i.test(gamepad.id || "")) return;
  setTimeout(() => {
    if (legionTip || !legionStuck()) return;
    legionTip = true;
    ui.toast.show("Tus controles Legion están en modo DInput: mantén Legion L + RB un segundo para pasarlos a XInput");
  }, 10_000);
});
setInterval(pollStatus, 60_000); // red de seguridad: el estado llega por SSE al cambiar
setInterval(() => (onScreen() ? pollSystem() : null), 30_000); // wifi e internet: solo si alguien mira la barra
pollStatus();
pollSystem();
refreshPhone();
setInterval(() => (onScreen() ? refreshPhone() : null), 60_000); // si enciendes Tailscale o conectas el iPhone, las opciones aparecen solas
loadLibrary();
api.settings().then(applySettings).catch(() => {});
api.ui().then(({ can_exit: canExit, sources, player, alexa }) => {
  state.canExit = canExit;
  state.alexa = !!alexa;
  ui.hero.update(current(), glyphs(), { immediate: true, runningId: state.running?.id });
  // «Hay de dónde sacar versiones»: tu lista de complementos. Sin esto la ficha no busca versiones: ni «Pedir a la nube»
  // ni cómo suena «Ver».
  state.hasSources = !!sources;
  state.player = player || "none";
  // Una ficha que se abrió antes de saberlo (un enlace directo, «Pasar a la TV»): ahora sí busca sus versiones.
  if (state.hasSources) ui.title.refresh?.();
}).catch(() => {});

// Enlaces directos: ?buscar=dune abre la búsqueda con ese texto; ?serie=tt0386676 su ficha.
const params = new URLSearchParams(location.search);
if (params.get("seccion")) state.section = params.get("seccion"); // home | games | media
if (params.get("buscar")) ui.search.open(params.get("buscar"));
else if (params.get("serie") || params.get("pelicula")) {
  openView({ serie: params.get("serie"), pelicula: params.get("pelicula") });
} else if (params.get("fuentes")) { // ?fuentes=movie:tt0816692 o series:tt0386676:1:1
  const [kind, ...rest] = params.get("fuentes").split(":");
  const id = rest.slice(0, 1).join(":");
  ui.sources.open({ kind, id, video_id: rest.length > 1 ? rest.join(":") : id, title: "" });
}
if (params.toString()) history.replaceState(null, "", location.pathname); // que F5 no la vuelva a abrir
