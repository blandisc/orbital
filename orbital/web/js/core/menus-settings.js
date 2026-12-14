/**
 * Los menús de Ajustes: cada ajuste y sus valores, las categorías, las cuentas, los emuladores, Diagnóstico y los aparatos.
 * Parte de core/menus.js (que los vuelve a exportar todos): menús como datos, puros y probables.
 */
import { bytes, lastPlayed, PLATFORM_NAMES as SERVICE_NAMES, sentenceAgo } from "./format.js";
import { addonRows, addonsMeta, debridRow, inCloud } from "./menus-cloud.js";
import { langName, LANGUAGES_LEAD, languagesLine } from "./menus-languages.js";
import { sinceVoice, VOICE_SOURCE_NAMES } from "./menus-voice.js";

// --- Ajustes ------------------------------------------------------------------------------
// Cada ajuste: sus valores de menos a más (▶ sube, ◀ baja; A pasa al siguiente y da la vuelta) y cómo se llaman.
export const SETTING_VALUES = {
  audio: [["en", "Inglés"], ["es-419", "Español latino"], ["es-ES", "Español de España"], ["es", "Español (cualquiera)"]],
  subtitles: [["en", "Inglés"], ["es", "Español"], ["forced", "Solo traducciones en pantalla"], ["", "Sin subtítulos"]],
  quality: [["720p", "720p"], ["1080p", "1080p"], ["4K", "4K"]],
  sub_scale: [[.85, "Pequeño"], [1, "Normal"], [1.25, "Grande"], [1.5, "Muy grande"]],
  text_size: [["normal", "Normal"], ["large", "Grande"], ["xlarge", "Muy grande"]],
  safe_area: [[0, "Sin margen"], [2, "Pequeño"], [4, "Normal"], [6, "Grande"]],
  reduce_motion: [[false, "No"], [true, "Sí"]],
  display_mode: [["auto", "Automático"], ["tv", "Tele"], ["handheld", "En la mano"]],
  sounds: [[true, "Sí"], [false, "No"]],
  voice_tips: [[true, "Sí"], [false, "No"]],
  game_idle_minutes: [[30, "30 min"], [60, "1 hora"], [120, "2 horas"], [0, "Nunca"]],
  video_idle_minutes: [[15, "15 min"], [30, "30 min"], [60, "1 hora"], [0, "Nunca"]],
  video_home: [["pip", "En pequeño"], ["pause", "Pausar"]],
  rd_auto_request: [[true, "Sí"], [false, "No"]],
  scare_marks: [[true, "Sí"], [false, "No"]],
  title_language: [["es", "Español"], ["en", "English"]],
  internet_subtitles: [[true, "Sí"], [false, "No"]],
  close_previous: [[true, "Sí"], [false, "No"]],
  game_mode: [["heavy", "Consolas pesadas"], ["off", "Nunca"]],
  game_resolution: [["lower", "1080p"], ["native", "La de la pantalla"]],
  emulator_updates: [["avisar", "Avisarme"], ["auto", "Automático"], ["nunca", "No revisar"]],
  screensaver_minutes: [[5, "5 min"], [10, "10 min"], [20, "20 min"], [30, "30 min"], [0, "Nunca"]],
  // «Año en que naciste» (ME-A): un renglón de valor como los demás (antes, una hoja de 77 años). ◀/▶ de un año en un año;
  // LT/RT (RePág/AvPág) de 10 en 10. null = «Sin decir»; /api/settings acepta None o 1940–2015.
  birth_year: [[null, "Sin decir"], ...Array.from({ length: 2015 - 1940 + 1 }, (_, i) => [2015 - i, String(2015 - i)])],
};

export const settingLabel = (key, value) => SETTING_VALUES[key]?.find(([v]) => v === value)?.[1] ?? otherValue(key, value);

/** Un valor que no está en la lista (puesto a mano en config.yaml): «90 min», no «90». */
function otherValue(key, value) {
  if (key.endsWith("_minutes") && Number.isFinite(value)) {
    return value % 60 === 0 && value ? `${value / 60} hora${value === 60 ? "" : "s"}` : `${value} min`;
  }
  return value == null ? "—" : String(value);
}

/** El valor que sigue al actual (da la vuelta); con step = -1, el anterior. */
export function nextSetting(key, value, step = 1) {
  const values = (SETTING_VALUES[key] ?? [[value]]).map(([v]) => v);
  const i = values.indexOf(value);
  if (i < 0) return values[step > 0 ? 0 : values.length - 1];
  return values[(i + step + values.length) % values.length];
}

/** ◀/▶: el de al lado, sin dar la vuelta (en «Muy grande», ▶ no salta a «Pequeño»). */
export function stepSetting(key, value, step) {
  const values = (SETTING_VALUES[key] ?? [[value]]).map(([v]) => v);
  const i = values.indexOf(value);
  if (i < 0) return values[0];
  return values[Math.max(0, Math.min(values.length - 1, i + step))];
}

/** El comando de ◀/▶: en el tope lleva `edge` (no se cambia nada; suena el tope). */
function edgeAware(key, value, step, page) {
  const next = stepSetting(key, value, step);
  return { type: "setting", key, value: next, page, ...(next === value ? { edge: true } : {}) };
}

/** Un ícono por ajuste (antes, todos los de la página con el mismo). */
const SETTING_ICONS = {
  audio: "sound", subtitles: "captions", quality: "hd", sub_scale: "captionsSize", text_size: "text", safe_area: "wide",
  reduce_motion: "moon", display_mode: "tv", voice_tips: "assistant", sounds: "sound", game_idle_minutes: "gamepad",
  video_idle_minutes: "play", close_previous: "swap", screensaver_minutes: "grid", video_home: "wide", rd_auto_request: "cloudDownload", internet_subtitles: "captionsSearch", scare_marks: "warning", title_language: "text",
  game_mode: "memory", game_resolution: "hd", birth_year: "calendar",
};

/** Cada ajuste: su nombre y, en una línea, para qué sirve (la ayuda al pie de Ajustes mientras está enfocado). */
const SETTING_TEXT = {
  audio: ["Idioma", "En qué idioma prefieres oírlas. Si no lo hay, la ficha te lo dice antes de «Ver»."],
  subtitles: ["Subtítulos", "Los que salen solos al empezar. En el reproductor, X los cambia."],
  quality: ["Calidad", "La que se busca primero. 4K tarda más en empezar."],
  sub_scale: ["Letra de los subtítulos", "El tamaño de los subtítulos en el reproductor."],
  internet_subtitles: ["Buscar subtítulos en internet", "Si el video no los trae en tu idioma, se buscan en OpenSubtitles. Viene con Orbital."],
  video_idle_minutes: ["Cerrar videos olvidados en pausa", "Un video en pausa se cierra solo después de ese rato. Tu avance se guarda."],
  video_home: ["Home durante un video", "En pequeño: el video sigue en una esquina mientras usas Orbital."],
  // ID-A (Fernando, 22 nov): como «Títulos y sinopsis» del iPhone; los menús de la TV siguen en español.
  title_language: ["Títulos y sinopsis", "Cómo se llaman las películas y series y de qué tratan, también tus juegos. Los menús siguen en español."],
  scare_marks: ["Marcar los sustos en la barra", "Los sustos de la película (Where's The Jump) como puntos en la barra. Vale desde el siguiente video."],
  rd_auto_request: ["Pedir solo el siguiente episodio", "Si todavía no está en la nube, se lo pide unos minutos antes de que acabe el que ves."],
  game_idle_minutes: ["Cerrar juegos olvidados en pausa", "Un juego en pausa se cierra solo después de ese rato. Lo no guardado se pierde."],
  close_previous: ["Abrir algo nuevo cierra lo anterior", "Así no se quedan dos juegos o videos abiertos gastando memoria."],
  game_mode: ["Cerrar Orbital al jugar", "Más memoria para Switch, Wii U y las consolas pesadas. Vuelve sola al salir del juego."],
  game_resolution: ["Resolución al jugar", "Switch y Xbox 360 se juegan a 1080p para que corran fluidos. Lo demás, al máximo."],
  text_size: ["Tamaño del texto", "Solo la letra, no el diseño. Se ve al instante."],
  safe_area: ["Márgenes de la TV", "Si la tele corta los bordes, súbelo."],
  reduce_motion: ["Reducir movimiento", "Cambios directos, sin deslizar ni acercar."],
  display_mode: ["Modo de pantalla", "Automático: con la tele conectada, pósters grandes y menos texto; en la mano, todo a la vista."],
  sounds: ["Sonidos", "Los sonidos al moverte y elegir."],
  screensaver_minutes: ["Protector de pantalla", "El mosaico de Explorar después de ese rato sin usarla."],
  birth_year: ["Año en que naciste", "Opcional: para traerte lo que veías a los 15. Se queda en tu consola."],
  voice_tips: ["Frases en pantalla", "Al pedir algo por voz, el aviso dice qué más puedes decir en ese momento."],
};


/** ¿Todos sus valores caben a la vista (valores segmentados)? Hasta cuatro y cortos; si no, uno a la vez con ‹ ›. */
export function segmentable(key) {
  const values = SETTING_VALUES[key] || [];
  return values.length > 1 && values.length <= 4 && values.reduce((n, [, label]) => n + label.length, 0) <= 34;
}

/** Una fila de ajuste: su valor y cómo se cambia (A el siguiente, ◀/▶ el de al lado, o tocar uno de los segmentos). */
function settingRow(key, settings, category) {
  const [label, help] = SETTING_TEXT[key];
  const value = key === "birth_year" ? settings[key] ?? null : settings[key]; // sin decir todavía: «Sin decir»
  return {
    icon: SETTING_ICONS[key] || "settings", label, help, value: settingLabel(key, value),
    valueFlag: key === "audio" || key === "subtitles" ? value : undefined, // su banderita (Flag)
    choices: segmentable(key)
      ? SETTING_VALUES[key].map(([v, text]) => ({ label: text, on: v === value, command: { type: "setting", key, value: v, page: category } }))
      : undefined,
    command: { type: "setting", key, value: nextSetting(key, value), page: category },
    // ◀ baja y ▶ sube (antes las dos avanzaban)
    adjust: { left: edgeAware(key, value, -1, category), right: edgeAware(key, value, 1, category),
      // Una lista larga (los años): LT/RT saltan de 10 en 10, y el pie lo dice.
      ...(SETTING_VALUES[key].length > 12 ? { pageleft: edgeAware(key, value, -10, category), pageright: edgeAware(key, value, 10, category) } : {}) },
  };
}

/** Cuentas (AJ-B, 8 dic 2026): solo las cuentas de afuera que se conectan, Real-Debrid, Trakt y OneDrive. La clave de Trakt
 *  vive en la hoja de Trakt; los aparatos, en Aparatos y voz; las claves y OpenSubtitles, en Fuentes y claves. */
function accountRows(settings) {
  return [
    debridRow(settings.realdebrid),
    // AJ-8 (25 nov 2026, V1): el botón dice qué conecta («Conectar Trakt»), no «Conectar» a secas.
    settings.trakt?.configured ? { icon: "link", mark: "img/ratings/trakt.svg", label: "Trakt", value: settings.trakt.linked ? "✓ Conectada" : "Conectar Trakt",
      ok: !!settings.trakt.linked,
      command: { type: settings.trakt.linked ? "trakt-account" : "trakt-link" },
      hint: settings.trakt.linked ? scrobbleHint(settings.trakt.scrobble) : "Listas y recomendaciones" }
      : settings.trakt && { icon: "link", mark: "img/ratings/trakt.svg", label: "Trakt", value: "Configurar", hint: "Primero, la clave de Trakt",
        help: "Abre la clave de Trakt: cómo sacarla en developer.trakt.tv.", command: { type: "keys", service: "trakt" } },
    onedriveRow(settings.onedrive),
  ].filter(Boolean);
}

/** Fuentes y claves (AJ-B): de dónde salen las versiones y los subtítulos (tus complementos y OpenSubtitles) y las claves
 *  gratuitas de Explorar. Lo técnico que se arregla una vez, al final del riel. */
function sourceRows(settings) {
  const subtitles = opensubtitlesRow(settings.opensubtitles); // sin la clave de la app no sale: tampoco su encabezado
  return [
    // Los complementos, con su encabezado de siempre dicho completo: «Complementos: se preguntan en este orden».
    ...addonRows(settings.addons, Date.now(), settings.realdebrid?.service)
      .map((r) => (r.heading && r.label === "Se preguntan en este orden" ? { ...r, label: "Complementos: se preguntan en este orden" } : r)),
    subtitles && { heading: true, label: "Subtítulos" }, subtitles,
    settings.para_ti && { heading: true, label: "Claves de Explorar" },
    ...(settings.para_ti ? Object.keys(KEY_FORMS).filter((s) => s !== "onedrive" && s !== "trakt").map((service) => keyRow(service, settings.para_ti)) : []),
  ].filter(Boolean);
}

const DAY = 86400;
/** Cuándo llegó la última orden de voz (de cualquier lado), en segundos de época; 0 si nunca, null si no se sabe. */
function lastVoice(voice) {
  if (!voice) return null;
  return Math.max(0, ...Object.values(voice.sources || {}).filter(Boolean));
}

/** ¿Hay un iPhone o iPad? Los emparejados con su propia conexión (K1-A) o, de antes, los que solo traían el token. */
export const hasPhone = (settings = {}) => (settings.paired_devices || []).length > 0
  || (settings.companion_devices || []).length > 0 || !!settings.companion_seen;

/** Lo que falta (Resumen): solo lo que de verdad cambia algo; cada uno dice por qué en una línea y A lo arregla. El botón
 *  dice verbo y cosa («Conectar Trakt», no «Conectar»), y el pie dice lo mismo que el botón (`action`). `help`, al pie,
 *  dice qué abre: nunca repite el renglón (20 nov 2026). */
export function settingsMissing(settings, { voice = null, now = Date.now() } = {}) {
  settings ??= {};
  const missing = [];
  const last = lastVoice(voice);
  const phones = hasPhone(settings);
  if (voice && (settings.alexa || phones) && (!last || now / 1000 - last > 2 * DAY)) {
    missing.push({ icon: "assistant", label: last ? `La voz no ha llegado en ${Math.round((now / 1000 - last) / DAY)} días` : "La voz no llega a la consola",
      hint: "Ni Alexa ni el iPhone han mandado nada todavía.", value: "Ver qué ha oído", warn: true,
      help: "Abre lo último que llegó por voz y de dónde vino.", command: { type: "voice-log" } });
  }
  const rd = settings.realdebrid;
  if (rd && !rd.linked) {
    missing.push({ icon: "cloudDownload", label: "Tu nube sin conectar", hint: "Sin ella los videos no arrancan al instante · Real-Debrid, TorBox o AllDebrid",
      value: "Conectar tu nube", warn: true, help: "Abre Tu nube: eliges la tuya y la conectas (Real-Debrid, con un código).", command: { type: "rd-account" } });
  } else if (rd?.problem && rd.problem !== "offline") {
    missing.push({ ...debridRow(rd), label: debridRow(rd).value, value: "Ver tu nube", help: "Abre Tu nube: qué pasa con tu cuenta y cómo se arregla." });
  } else if (rd?.days != null && rd.days <= 7) {
    missing.push(inCloud({ icon: "bolt", label: rd.days === 1 ? "Tu Real-Debrid vence mañana" : `Tu Real-Debrid vence en ${rd.days} días`,
      hint: "Renovar en real-debrid.com, desde tu celular", value: "Ver tu nube", warn: true,
      help: "Abre Tu nube: tu plan y el día exacto en que vence.", command: { type: "rd-account" } }, rd.service));
  }
  const addons = settings.addons?.entries;
  if (addons && !addons.some((e) => e.on && e.template !== "opensubtitles")) {
    missing.push({ icon: "addon", label: "No tienes complementos prendidos", hint: "Sin ellos no hay versiones de nada", value: "Ver complementos", warn: true,
      help: "Abre Fuentes y claves para prender los que vienen con Orbital.", command: { type: "settings", page: "sources" } });
  } else if (addons?.some((e) => e.template === "torrentio" && e.on && e.health?.state === "down")) {
    missing.push({ icon: "addon", label: "Torrentio no contesta", hint: "Mientras, se salta · Ajustes › Fuentes y claves", value: "Ver complementos", warn: true,
      help: "Abre Fuentes y claves: cómo le va a cada complemento y en qué orden se preguntan.", command: { type: "settings", page: "sources" } });
  }
  if (settings.trakt?.configured && !settings.trakt.linked) {
    missing.push({ icon: "link", label: "Trakt sin conectar", hint: "Para tus listas, lo que viste y «Porque viste»", value: "Conectar Trakt", warn: true,
      help: "Abre el código para conectar Trakt desde tu celular.", command: { type: "trakt-link" } });
  }
  if (!phones && !rd?.linked) { // AU2-A: con Real-Debrid ya se usa sin iPhone; se sigue ofreciendo en Aparatos y voz
    missing.push({ icon: "phone", label: "Sin iPhone", hint: "Te oye desde el sillón y es tu control a distancia", value: "Conectar iPhone", warn: true,
      help: "Abre el código QR para conectar tu iPhone o iPad.", command: { type: "phone-link" } });
  }
  return missing.map((m) => ({ ...m, action: m.value }));
}

/** La ayuda al pie de Ajustes para un renglón: su `help`, si dice algo que el renglón no dice ya (ni su nombre ni su línea
 *  de abajo). Antes, sin `help` el pie repetía la línea de abajo palabra por palabra. */
export const footerHelp = (o) => (o?.help && o.help !== o.hint && o.help !== o.label ? o.help : "");

/** Las categorías de Ajustes, en el riel (pantalla `settings`). */
// AJ-B (8 dic 2026, revisión con teclado): de 11 categorías a 10, sin destinos repetidos ni categorías de un renglón. Ver junta
// Idiomas y Reproducción; Para ti, lo que le dice qué sugerirte y de qué avisarte; Cuentas, solo las cuentas; Aparatos y voz,
// los aparatos, la tele y dónde hablarle; Fuentes y claves, lo técnico que se arregla una vez; Aprende, las guías largas.
export const SETTINGS_CATEGORIES = [
  { id: "summary", title: "Resumen", icon: "check" },
  { id: "watch", title: "Ver", icon: "play" },
  { id: "foryou", title: "Para ti", icon: "sliders" },
  { id: "accounts", title: "Cuentas", icon: "account" },
  { id: "devices", title: "Aparatos y voz", icon: "phone" },
  { id: "play", title: "Jugar", icon: "gamepad" },
  { id: "display", title: "Pantalla y sonido", icon: "display" },
  { id: "system", title: "Sistema", icon: "wrench" },
  { id: "sources", title: "Fuentes y claves", icon: "addon" },
  // PA2 (Fernando, 3 dic 2026: «la guía de uso se muda a Ajustes como el iPhone»): Aprende, al final, como en el iPhone.
  { id: "learn", title: "Aprende", icon: "info" },
];

/** Las páginas de antes (un aviso, un comando o un aparato que todavía las nombre) llevan a donde quedó lo suyo. */
const SETTINGS_PAGE_MOVED = { languages: "watch", playback: "watch", alerts: "foryou", voice: "devices", addons: "sources" };
export const settingsPage = (id) => SETTINGS_PAGE_MOVED[id] || id;

/** El dato de cada categoría en el riel abierto: «2 cosas por hacer», «Español latino · 1080p»… */
export function settingsMeta(id, settings, { voice = null, now = Date.now() } = {}) {
  settings ??= {};
  switch (settingsPage(id)) {
    case "summary": {
      const n = settingsMissing(settings, { voice, now }).length;
      return n ? `${n} ${n === 1 ? "cosa" : "cosas"} por hacer` : "Todo listo";
    }
    case "watch": return `${langName((settings.languages || [])[0] || settings.audio) || "Tus idiomas"} · ${settingLabel("quality", settings.quality)}`;
    case "foryou": return (settings.platforms || []).length ? platformsLine(settings.platforms) : "Tus plataformas";
    case "sources": return addonsMeta(settings.addons);
    // Corto, para que quepa entero en el riel (revisión 2, 15: «En pausa, se cierran en 1 ho…»).
    case "play": return settings.game_idle_minutes ? `Se cierran tras ${settingLabel("game_idle_minutes", settings.game_idle_minutes)}` : "No se cierran solos";
    case "devices": {
      if (voice) return `Voz: ${sinceVoice(lastVoice(voice), now).toLowerCase()}`;
      const n = (settings.paired_devices || []).length;
      return n ? `${n} ${n === 1 ? "aparato" : "aparatos"}` : "La tele, Alexa y el iPhone";
    }
    case "display": return `Texto ${settingLabel("text_size", settings.text_size ?? "normal").toLowerCase()}`;
    case "accounts": {
      const rows = accountRows(settings).filter((r) => r.command?.type !== "keys");
      return `${rows.filter((r) => r.ok).length} de ${rows.length} conectadas`;
    }
    case "learn": return "Los botones, la voz y la guía";
    default: return "Revisar y actualizar";
  }
}

/**
 * Una categoría de Ajustes, a pantalla completa: { title, lead, options }. Las opciones son las de una hoja (`sheet`)
 * más `choices` (los valores segmentados, todos a la vista) y `help` (una línea al pie mientras está enfocada).
 * `voice`: /api/voice/status (cuándo llegó lo último de cada lado); sin él, la voz se enseña sin fechas.
 */
export function settingsCategory(id, settings, { voice = null, now = Date.now(), canExit = false } = {}) {
  settings ??= {};
  id = settingsPage(id);
  const row = (key) => settingRow(key, settings, id);
  switch (id) {
    // Ver (AJ-B): Idiomas y Reproducción, dos grupos de una misma página. Idiomas y subtítulos juntos (Fernando, 4 nov: «que sea
    // fácil configurar los subtítulos y los idiomas»), en el orden de Ajustes › Idiomas del iPhone.
    case "watch": return { title: "Ver", lead: "En qué idioma oyes y lees las películas y series, y cómo se ven.", options: [
      { heading: true, label: "Idiomas" },
      settingRow("title_language", { title_language: "es", ...settings }, id),  // sin el dato aún: español, como la app
      { icon: "globe", label: "Tus idiomas", value: languagesLine(settings.languages), help: LANGUAGES_LEAD,
        command: { type: "languages" } },
      row("subtitles"), row("internet_subtitles"), row("sub_scale"),
      { icon: "list", label: "Lo que recuerda cada título", hint: "El idioma y los subtítulos que elegiste viendo", command: { type: "remembered" } },
      { heading: true, label: "Reproducción" },
      row("quality"), row("video_idle_minutes"), row("video_home"), row("rd_auto_request"), row("scare_marks"),
    ] };
    // Para ti (AJ-B): lo que le dice qué sugerirte (tus plataformas, tu año) y de qué series avisarte (antes «Avisos», de un renglón).
    case "foryou": return { title: "Para ti", lead: "Lo que te sugiere y de qué series te avisa.", options: [
      platformsRow(settings.platforms),
      row("birth_year"),
      settings.trakt?.linked
        ? { icon: "bell", label: "Series que sigues", hint: "Elige de cuáles quieres saber cuando salga algo",
          help: "Apagada, una serie ya no sale en tus estrenos ni en Lo nuevo de lo tuyo. Lo que viste se queda.",
          command: { type: "followed-series" } }
        : { icon: "bell", label: "Series que sigues", value: "Conectar Trakt", hint: "Con Trakt eliges de cuáles te aviso",
          help: settings.trakt?.configured ? "Abre el código para conectar Trakt desde tu celular." : "Abre la clave de Trakt: cómo sacarla en developer.trakt.tv.",
          command: { type: settings.trakt?.configured ? "trakt-link" : "keys", ...(settings.trakt?.configured ? {} : { service: "trakt" }) } },
    ] };
    case "play": return { title: "Jugar", lead: "Qué se cierra solo y cómo corren los juegos.", options: [
      row("game_idle_minutes"), row("close_previous"), row("game_mode"), row("game_resolution"),
      { heading: true, label: "Tus juegos" },
      { icon: "gamepad", label: "Emuladores", hint: "Versiones nuevas y cómo se actualizan", command: { type: "emulators" } },
      { icon: "phone", label: "Juegos en tu iPhone", hint: "Cuáles puede bajar, cuáles convierte tu Mac y cuáles falta preparar", command: { type: "phone-games" } },
      { icon: "folder", label: "Carpetas de juegos", hint: "Dónde busco tus juegos", command: { type: "folders" } },
      { icon: "refresh", label: "Buscar juegos nuevos", hint: "Lo que copiaste desde la última vez", command: { type: "refresh" } },
    ] };
    // AJ-3 (25 nov 2026): «La tele se prende sola» solo si ya se prende (antes lo decía también cuando no).
    case "devices": return { title: "Aparatos y voz", lead: settings.tv?.configured ? "Tus aparatos, la tele que se prende sola y dónde hablarle."
      : "Tus aparatos y dónde hablarle; con una Roku TV, la tele también se prende sola.", options: deviceRows(settings, voice, now) };
    case "display": return { title: "Pantalla y sonido", lead: "Lo que se ve y se oye en la consola.", options: [
      row("display_mode"), row("text_size"), row("safe_area"), row("reduce_motion"), row("sounds"), row("screensaver_minutes"),
    ] };
    case "accounts": return { title: "Cuentas", lead: "Las cuentas de afuera que usa Orbital.", options: accountRows(settings) };
    case "sources": return { title: "Fuentes y claves", lead: "De dónde salen las versiones y los subtítulos, y las claves de Explorar.",
      options: sourceRows(settings) };
    // PA2: lo que antes era ☰ › «Cómo se usa»; aquí, como Ajustes › Aprende del iPhone. AJ-B: el único hogar de las guías largas
    // («Lo que puedes decir» ya no se repite en la voz). Los atajos del mando tienen su camino visible: Aprende › Qué hace cada botón.
    case "learn": return { title: "Aprende", lead: "Cómo se usa Orbital: el mando, el teclado y la voz.", options: [
      { icon: "play", label: "Guía de bienvenida", hint: "Lo esencial en 5 pantallas", command: { type: "tour", step: 0 } },
      { icon: "gamepad", label: "Qué hace cada botón", hint: "En un juego, en Orbital, viendo algo y con teclado", command: { type: "controls" } },
      { icon: "assistant", label: "Lo que puedes decir", hint: "Alexa, el iPhone y Siri", command: { type: "alexa-menu" } },
      // F3 (como el iPhone): los avisos de la primera vez, desde cero.
      { icon: "info", label: "Volver a ver los avisos", hint: "Los de la primera vez: la ficha, Buscar y Explorar", command: { type: "coach-reset" } },
    ] };
    case "system": return { title: "Sistema", lead: "Lo técnico, fuera del camino de todos los días.", options: [
      { icon: "check", label: "Tu consola", hint: "Qué encontré y qué falta", command: { type: "setup" } },
      { icon: "refresh", label: "Actualizar Orbital", hint: "Buscar una versión nueva", command: { type: "update-check" } },
      { icon: "pulse", label: "Diagnóstico", hint: "Memoria, lo abierto y por qué se cerró lo último", command: { type: "diagnostics" } },
      { icon: "windows", label: "Ventanas abiertas", hint: "Traer al frente una ventana perdida", command: { type: "windows" } },
      { icon: "power", label: "Apagar", hint: "Suspender, reiniciar o apagar (también en ☰)", command: { type: "power-menu" } },
      canExit && { icon: "exit", label: "Salir al escritorio", command: { type: "confirm-exit" } },
    ].filter(Boolean) };
    default: return summary(settings, voice, now);
  }
}

/** Resumen (AJ-B): lo que falta y, abajo, atajos que se llaman como su destino (Cuentas, Aparatos y voz, Fuentes y claves, Tu
 *  consola), cada uno con lo que ya está bien en verde. Un atajo a otra categoría salta ahí y B regresa aquí, a ese renglón. */
function summary(settings, voice, now) {
  const missing = settingsMissing(settings, { voice, now });
  const last = lastVoice(voice);
  const sources = (settings.addons?.entries || []).filter((e) => e.on && !e.needs_key && e.template !== "opensubtitles");
  const devices = settings.paired_devices || [];
  const tv = settings.tv || {};
  const linked = accountRows(settings).filter((r) => r.ok).map((r) => r.label);
  const heard = last && now / 1000 - last <= 2 * DAY;
  const n = missing.length;
  return { title: "Resumen", lead: n ? `${n === 1 ? "Falta 1 cosa" : `Faltan ${n} cosas`}. Lo demás ya está bien.` : "Todo está listo.", options: [
    n && { heading: true, label: "Lo que falta" }, ...missing,
    { heading: true, label: "Atajos" },
    { icon: "account", label: "Cuentas", value: linked.length ? `✓ ${linked.length} ${linked.length === 1 ? "conectada" : "conectadas"}` : "Ninguna conectada", ok: linked.length > 0,
      hint: linked.length ? linked.join(" · ") : "Real-Debrid, Trakt y OneDrive", // los nombres abajo: a la derecha partían «Real-Debrid» a 1280
      help: "Abre Cuentas; B regresa aquí.", command: { type: "settings", page: "accounts" } },
    { icon: "phone", label: "Aparatos y voz", value: devices.length ? `✓ ${devices.length} ${devices.length === 1 ? "aparato" : "aparatos"}` : "Conectar iPhone",
      ok: devices.length > 0,
      hint: [devices.length ? devicesHint(devices) : "Tu iPhone, la tele, Alexa y Siri", tv.configured && "la tele se prende sola",
        heard && voiceFromHint(voice, last)].filter(Boolean).join(" · "),
      help: "Abre Aparatos y voz; B regresa aquí.", command: { type: "settings", page: "devices" } },
    { icon: "addon", label: "Fuentes y claves", value: sources.length ? `✓ ${sources.map((e) => e.name).join(", ")}` : "Revisar", ok: sources.length > 0,
      hint: sources.length ? answeringHint(sources) : "Complementos, subtítulos y claves", help: "Abre Fuentes y claves; B regresa aquí.",
      command: { type: "settings", page: "sources" } },
    // «Tu consola» (T6): lo que salía encima de Inicio la primera vez; el mismo nombre que en Sistema.
    { icon: "check", label: "Tu consola", hint: "Tus juegos, Películas y series y lo que falta",
      help: "Abre «Tu consola»: lo que encontré en esta consola, paso por paso.", command: { type: "setup" } },
  ].filter(Boolean) };
}

/** «1 de 1 contesta», «2 de 3 contestan»; sin saber todavía cómo les va, qué dan. */
function answeringHint(sources) {
  if (!sources.some((e) => e.health?.state)) return "Dan las versiones de lo que ves";
  const answering = sources.filter((e) => e.health?.state === "ok" || e.health?.state === "slow").length;
  return `${answering} de ${sources.length} ${sources.length === 1 ? "contesta" : "contestan"}`;
}

/** Los aparatos por su nombre («iPhone de Fer · iPad»); sin nombres, de qué tipo son. */
function devicesHint(devices) {
  const names = devices.map((d) => d.name || PLATFORM_NAMES[d.platform] || "iPhone");
  return names.join(" · ");
}

/** De dónde llegó lo último que se dijo: «Lo último, desde Alexa». */
function voiceFromHint(voice, last) {
  const source = Object.entries(voice?.sources || {}).find(([, at]) => at === last)?.[0];
  return VOICE_SOURCE_NAMES[source] ? `Lo último, desde ${VOICE_SOURCE_NAMES[source]}` : "Alexa, el iPhone y Siri";
}

const TV_INPUTS = { hdmi1: "HDMI 1", hdmi2: "HDMI 2", hdmi3: "HDMI 3", hdmi4: "HDMI 4" };

/** Aparatos y voz (AJ-B): tus aparatos (iPhone, iPad), la tele (Roku), dónde hablarle (con cuándo llegó lo último de cada
 *  lado; cada uno abre lo suyo) y la ayuda. Antes repartido entre Cuentas y Tele y voz. */
function deviceRows(settings, voice, now) {
  const seen = voice?.sources || {};
  const when = (source) => (voice ? sinceVoice(seen[source], now) : undefined);
  const stale = (source) => !!voice && (!seen[source] || now / 1000 - seen[source] > 2 * DAY);
  const tv = settings.tv || {};
  return [
    { heading: true, label: "Tus aparatos" }, ...phoneRows(settings, now).filter((r) => !r.heading),
    { heading: true, label: "La tele" },
    tv.configured
      ? { icon: "tv", label: "Se prende con Orbital", value: "✓ Roku TV", ok: true, hint: TV_INPUTS[tv.input] ? `Y cambia sola a ${TV_INPUTS[tv.input]}` : undefined,
        help: "«Prende la tele» (por voz o aquí abajo) la enciende y la pone en la entrada de Orbital.", command: { type: "stay" } }
      // AJ-2 y AJ-3 (25 nov 2026): una frase corta al pie, sin comandos; el cómo, en su propia hoja.
      : { icon: "tv", label: "La tele no se prende sola", value: "Ver cómo prenderla", warn: true, command: { type: "tv-setup" },
        help: "Con una Roku TV en la misma red, Orbital la prende y la pone en su entrada." },
    tv.configured && { icon: "power", label: "Probar: «prende la tele»", value: "Probar", hint: "La prende de verdad y la cambia a Orbital",
      help: "Hace lo mismo que decírselo: prende la tele y cambia a la entrada de Orbital. Queda en «Qué ha oído la consola».",
      command: { type: "voice-try", text: "prende la tele" } },
    { heading: true, label: "Dónde hablarle" },
    { icon: "phone", label: "iPhone: el micrófono del control", value: when("iphone"), ok: !stale("iphone"), command: { type: "voice-place", place: "iphone" },
      help: "Abre la app de Orbital y toca «Dile a Orbital». Es el que mejor te oye: el de la consola queda junto a la tele." },
    settings.alexa
      ? { icon: "assistant", label: "Alexa: «pídele a mi consola que…»", value: when("alexa"), ok: !stale("alexa"), warn: stale("alexa"),
        command: { type: "voice-place", place: "alexa" }, help: "Empieza siempre con «Alexa, pídele a mi consola que…»; sin eso, Alexa intenta hacerlo sola." }
      : { icon: "assistant", label: "Alexa", value: "Sin configurar", command: { type: "voice-place", place: "alexa" },
        help: "La función «mi consola» se activa en la app Alexa; mientras, usa el iPhone." },
    { icon: "mic", label: "Siri: «Oye Siri, pausa en Orbital»", command: { type: "voice-place", place: "siri" },
      help: "Siri entiende las frases esenciales y los títulos de «Seguir viendo». Llega como el iPhone." },
    { heading: true, label: "Ayuda" },
    { icon: "pulse", label: "Qué ha oído la consola", hint: "Lo último que llegó y qué entendió", command: { type: "voice-log" } },
    { icon: "info", label: "Si no funciona", hint: "Lo que más pasa, de los tres lados", command: { type: "voice-help" } },
    settingRow("voice_tips", settings, "devices"),
  ].filter(Boolean);
}

const EMULATOR_MODE_HINTS = {
  avisar: "Te aviso cuando haya una versión nueva",
  auto: "Instalo solas las que se pueden, nunca con un juego abierto",
  nunca: "No reviso (puedes revisar aquí cuando quieras)",
};

/**
 * Emuladores: cada uno con su versión y si hay una nueva. Los que vienen en .zip se instalan desde aquí (A); los demás
 * dicen dónde bajarlos. Arriba, el modo: avisar, automático o no revisar (◀/▶).
 */
export function emulatorsMenu({ mode = "avisar", items = [], installing = false, installable = [], variants = {} } = {}) {
  const row = (e) => {
    const value = e.error ? "Sin revisar" : e.update ? (e.likely ? "Puede haber nueva" : `Nueva: ${e.latest}`) : "Al día";
    const site = String(e.page || "").replace(/^https?:\/\//, "").replace(/\/.*$/, "");
    const hint = e.error ? "Su sitio no contestó"
      : e.update && e.can_install ? `Tienes ${e.installed}`
        : e.update ? `Se baja en ${site}`
          : e.installed ? `Versión ${e.installed}` : "";
    // Con algo que hacer (actualizar o regresar a la versión anterior), A abre sus opciones.
    const actionable = !installing && ((e.update && e.can_install) || e.can_rollback);
    return { icon: e.error ? "info" : e.update ? "download" : "check", label: e.name, value, hint,
      command: actionable ? { type: "emulator-menu", emulator: e } : { type: "stay" } };
  };
  // Juegos de una consola sin su emulador: instalarlo desde aquí.
  const missing = installable.map((m) => ({ icon: "download", label: `Instalar ${m.name}`, hint: `Para tus juegos de ${m.system_name}`,
    command: installing ? { type: "stay" } : { type: "emulator-install-new", id: m.id, name: m.name } }));
  return {
    title: "Emuladores", crumb: "Emuladores",
    subtitle: installing ? "Actualizando un emulador… te aviso al terminar." : "",
    options: [
      { icon: "refresh", label: "Actualizaciones", value: settingLabel("emulator_updates", mode), hint: EMULATOR_MODE_HINTS[mode],
        command: { type: "emulators-mode", value: nextSetting("emulator_updates", mode) },
        adjust: { left: { type: "emulators-mode", value: stepSetting("emulator_updates", mode, -1) },
          right: { type: "emulators-mode", value: stepSetting("emulator_updates", mode, 1) } } },
      ...(missing.length ? [{ heading: true, label: "Te faltan" }, ...missing] : []),
      ...edenBuild(variants.eden),
      { heading: true, label: "Tus emuladores" },
      ...items.map(row),
      // AJ-13 (25 nov 2026, C4): vacía, dice qué va aquí junto al primer paso.
      { icon: "refresh", label: "Revisar ahora", hint: items.length ? undefined : "Aquí salen los que usan tus juegos", command: { type: "emulators", force: true } },
    ],
  };
}

/**
 * Switch sin emulador (ES-A · AV-A del iPhone, 3 dic 2026; la TV, 14 dic 2026): un juego de Switch no se baja tal cual, tu
 * Mac lo convierte en su propia app y la instala en tu iPhone. La misma lista que el iPhone y la Mac
 * (`/api/companion/games/prepare`); las palabras, las de la ficha del iPhone (`SwitchPrepViews.prepLine`) con «tu iPhone» en
 * vez de «este iPhone». «No se puede convertir» (`no-convertible`) es propuesta de la TV: debe coincidir con el iPhone.
 */
const SWITCH_PREP_WHAT = "Tu Mac lo convierte en su propia app y la instala en tu iPhone";
const SWITCH_PREP_ABOUT = `${SWITCH_PREP_WHAT}; si está apagada, sigue solo al prenderla`;
const SWITCH_PREP_ACTIVE = ["pedido", "bajando", "convirtiendo", "compilando", "instalando"];
const NO_MAC = "Falta conectar tu Mac: Ajustes › Aparatos y voz › Conectar";

/** Si el pedido sigue en camino (ni listo, ni con error, ni imposible). */
export function switchPrepActive(entry) {
  return SWITCH_PREP_ACTIVE.includes(entry?.state);
}

/** En qué va un juego de Switch, en palabras: `value` (lo corto, la columna de la fila) y `hint` (qué pasa o qué hacer). */
export function switchPrepWords(entry, { mac = true } = {}) {
  if (!entry) return { value: undefined, hint: mac ? SWITCH_PREP_WHAT : NO_MAC };
  const p = Math.min(1, Math.max(0, Number(entry.progress) || 0));
  // El tramo de la Mac junta sus tres pasos en partes iguales (bajar, convertir y compilar), como `SwitchPrep.segments`.
  const step = { bajando: 0, convirtiendo: 1, compilando: 2 }[entry.state];
  const pct = (f) => `${Math.floor(100 * f)} %`;
  switch (entry.state) {
    case "pedido": return { value: "Esperando a tu Mac", hint: mac ? "Se prepara al prenderla" : NO_MAC, tone: "warn" };
    case "bajando": case "convirtiendo": case "compilando":
      return { value: `Preparando en tu Mac · ${pct((step + p) / 3)}`, hint: "Tu Mac lo convierte en su propia app" };
    case "instalando": return { value: `Instalando en tu iPhone · ${pct(p)}`, hint: "Tu Mac la instala en tu iPhone" };
    case "lista": return { value: "En tu iPhone", hint: "Ya se juega en tu iPhone, sin emulador" };
    case "no-convertible": return { value: "No se puede convertir", hint: entry.detail || "Tu Mac no puede hacer una app de este juego", tone: "danger" };
    default: return { value: "No se pudo preparar", hint: entry.detail || "Pídelo otra vez; tu Mac vuelve a empezar", tone: "danger" };
  }
}

/**
 * Las opciones de un juego de Switch (Opciones del juego y su hoja propia): «Bajar al iPhone» si no está en camino (o
 * «Pedirlo otra vez» si falló), y mientras va, en qué va y «Cancelar el pedido». Si no se puede convertir, solo lo dice
 * (sin acción). `prep`: { entry, mac }.
 */
export function switchPrepOptions({ id, title }, { entry = null, mac = true } = {}) {
  const words = switchPrepWords(entry, { mac });
  const ask = { type: "switch-prep-ask", id, title };
  if (switchPrepActive(entry)) {
    return [
      { icon: "phoneDownload", label: "Bajar al iPhone", value: words.value, hint: words.hint,
        command: { type: "switch-prep-menu", id, title } },
      { icon: "close", label: "Cancelar el pedido", danger: true, hint: "Tu Mac deja de prepararlo",
        command: { type: "switch-prep-cancel", id, title } },
    ];
  }
  // No se puede convertir: sin «Pedirlo otra vez» (volvería a fallar 8 a 21 minutos después; como el iPhone, 14 dic 2026);
  // solo el renglón que lo dice, sin acción.
  if (entry?.state === "no-convertible") return [{ icon: "warning", label: words.value, hint: words.hint, info: true }];
  const label = entry?.state === "error" ? "Pedirlo otra vez" : entry?.state === "lista" ? "Bajar al iPhone otra vez" : "Bajar al iPhone";
  return [{ icon: entry?.state === "error" ? "warning" : "phoneDownload", label, value: words.value, hint: words.hint, command: ask }];
}

/** La hoja de un juego de Switch (desde Ajustes › Juegos en tu iPhone): en qué va y qué se puede hacer. */
export function switchPrepMenu({ id, title, entry = null, mac = true }) {
  const words = switchPrepWords(entry, { mac });
  return {
    title, crumb: "Bajar al iPhone",
    // En camino, basta en qué va; sin Mac, falló o no se puede, también el porqué o qué hacer.
    subtitle: !entry ? (mac ? `${SWITCH_PREP_ABOUT}.` : `${SWITCH_PREP_WHAT}. ${NO_MAC}.`)
      : switchPrepActive(entry) && mac ? words.value : `${words.value}. ${words.hint}.`,
    // Lo que quita va al final: A sin mirar no cancela (como «Dejarla» de la copia en OneDrive).
    options: [
      ...(switchPrepActive(entry) ? [{ icon: "refresh", label: "Revisar ahora", hint: "Cómo va en tu Mac",
        command: { type: "switch-prep-menu", id, title, again: true } }] : []),
      // Lo que dice el renglón de pedir ya está arriba: aquí solo la acción.
      ...switchPrepOptions({ id, title }, { entry, mac }).filter((o) => o.command && o.command.type !== "switch-prep-menu")
        .map((o) => (o.command.type === "switch-prep-ask" ? { ...o, value: undefined, hint: undefined } : o)),
    ],
  };
}

/**
 * NB4: los juegos que el iPhone puede bajar de esta TV. Listos (con su peso) arriba; abajo, los que falta preparar y cómo.
 * El iPhone los baja desde Juegos; aquí solo se ve y se revisa.
 */
export function phoneGamesMenu({ games = [], cloud, mac: macPaired } = {}) {
  // Plan de juegos integrados, fase 3: cada problema con su nombre, qué hacer y cómo volver a revisar.
  // Fase 8: con el permiso, todo juego listo sube solo a tu OneDrive (JM1-A) para bajarlo fuera de casa; la fila dice
  // cómo va y «No guardar en OneDrive» lo saca (OD-B, 4 dic 2026: las palabras del iPhone; «guardar» y «bajar», sin «subir»).
  const VALUE = { huella: "Preparando", demasiados: "Demasiados archivos", mac: "Desde la Mac", preparar: "Falta preparar" };
  const HINT = { huella: "La TV revisa el juego una vez; en un momento queda listo" };
  // Switch sin emulador: no se baja tal cual; tu Mac lo convierte. Van aparte, con en qué va su pedido (menos los que la TV
  // no puede leer: esos dicen su problema como los demás).
  const converts = (g) => g.switch && ["listo", "huella"].includes(g.state);
  const switchGames = games.filter(converts);
  const rest = games.filter((g) => !converts(g));
  const ready = rest.filter((g) => g.state === "listo");
  const working = rest.filter((g) => g.state === "huella");
  const mac = rest.filter((g) => g.state === "mac");
  const todo = rest.filter((g) => !["listo", "huella", "mac"].includes(g.state));
  const refresh = { type: "phone-games", force: true };
  const allow = cloudPermission(cloud);
  const carried = ready.filter((g) => g.cloud?.carry);
  const readyRow = (g) => {
    const c = g.cloud || {};
    if (c.carry) {
      return { icon: c.state === "problema" ? "warning" : "cloud", label: g.title, value: cloudValue(c),
        hint: c.how || (c.state === "listo" ? "Fuera de casa se baja de tu OneDrive" : "Se guarda en tu OneDrive"),
        command: { type: "phone-game-uncarry-ask", id: g.id, title: g.title, problem: c.state === "problema", how: c.how } };
    }
    return { icon: "check", label: g.title, value: bytes(g.size),
      hint: `${g.prepared ? "Versión para iPhone" : "Se baja tal cual"}${extras(g)}${cloud?.write ? " · Guardar en OneDrive: para bajarlo fuera de casa" : ""}`,
      command: cloud && allow ? allow.command : cloud ? { type: "phone-game-carry", id: g.id, carry: true } : { type: "stay" } };
  };
  // Fase 7: la actualización y lo descargable de Switch viajan con el juego (la TV los busca junto a él y en Ryujinx).
  // Las mismas palabras que la ficha del iPhone (design/vocabulario.json).
  const extras = (g) => [g.update && "Con su actualización", g.dlc && `${g.dlc} ${g.dlc === 1 ? "extra" : "extras"}`]
    .filter(Boolean).map((t) => ` · ${t}`).join("");
  const switchRow = (g) => {
    const words = switchPrepWords(g.prep, { mac: macPaired !== false });
    return { icon: words.tone === "danger" ? "warning" : "phoneDownload", label: g.title, value: words.value,
      hint: `${words.hint}${extras(g)}`,
      command: { type: "switch-prep-menu", id: g.id, title: g.title } };
  };
  const row = (g) => g.state === "listo" ? readyRow(g)
    : { icon: g.state === "demasiados" ? "warning" : "info", label: g.title, value: VALUE[g.state] || VALUE.preparar,
        hint: HINT[g.state] || g.how || "Aún no se puede bajar", command: g.state === "huella" ? refresh : { type: "stay" } };
  const away = cloud && ready.length ? [
    allow,
    carried.length && { icon: "calendar", label: "Revisar cada semana", value: cloud.weekly ? "Sí" : "No", ok: !!cloud.weekly,
      hint: "Que lo que llevas siga completo en tu OneDrive; solo avisa si hace falta algo",
      command: { type: "phone-games-weekly", on: !cloud.weekly } },
  ].filter(Boolean) : [];
  return {
    title: "Juegos en tu iPhone", crumb: "Juegos en tu iPhone",
    subtitle: games.length ? "Se bajan desde Juegos en el iPhone, en casa o fuera." : "",
    options: [
      ...(ready.length ? [{ heading: true, label: "Listos para bajar" }, ...ready.map(row)] : []),
      ...(working.length ? [{ heading: true, label: "Preparando" }, ...working.map(row)] : []),
      ...(todo.length ? [{ heading: true, label: "Falta preparar" }, ...todo.map(row)] : []),
      ...(switchGames.length ? [{ heading: true, label: "Los convierte tu Mac" }, ...switchGames.map(switchRow)] : []),
      ...(mac.length ? [{ heading: true, label: "Se instalan desde la Mac" }, ...mac.map(row)] : []),
      ...(away.length ? [{ heading: true, label: "Fuera de casa" }, ...away] : []),
      { icon: "refresh", label: "Revisar ahora", hint: games.length ? undefined : "Aquí salen tus juegos que tienen app en el iPhone",
        command: refresh },
    ],
  };
}

/** Lo que dice la fila de un juego que llevas contigo: cómo va su copia en tu OneDrive. */
export function cloudValue(c) {
  if (c.state === "listo") return "En tu OneDrive";
  if (c.state === "subiendo" && c.total) return `Subiendo ${Math.floor((100 * c.done) / c.total)} %`;
  if (c.state === "problema") return "No se pudo subir";
  if (c.state === "preparando") return "Preparando";
  return "En fila para subir";
}

/** Sin permiso de guardar copias en tu OneDrive: la fila que lo pide (y es lo que hace «Llevar conmigo» mientras falte). */
function cloudPermission(cloud) {
  if (!cloud || cloud.write) return null;
  if (!cloud.linked) {
    return { icon: "cloud", label: "Guardar copias en tu OneDrive", value: "Conectar",
      hint: "Tus juegos listos suben solos, solo a la carpeta de Orbital", command: { type: "onedrive-link", write: true } };
  }
  return { icon: "cloud", label: "Guardar copias en tu OneDrive", value: "Dar permiso",
    hint: "Tus juegos listos suben solos a la carpeta de Orbital, sin ver lo demás", command: { type: "onedrive-link", write: true } };
}

/** Quitar la copia de un juego de tu OneDrive (PJ3-B; la TV lo conserva). «Dejarla» va primero; con un problema, «Reintentar». */
export function phoneGameUncarryMenu({ id, title, problem = false, how = "" }) {
  // Un problema trae su arreglo primero (Reintentar); quitar queda abajo, como en el iPhone.
  return {
    title, crumb: "Copia en tu OneDrive",
    subtitle: problem ? (how || "No se pudo subir a tu OneDrive.") : "Está en tu OneDrive para bajarlo fuera de casa.",
    options: [
      problem
        ? { icon: "refresh", label: "Reintentar", hint: "La TV lo vuelve a guardar", command: { type: "phone-game-carry", id, carry: true } }
        : { icon: "close", label: "Dejarla", command: { type: "back" } },
      { icon: "minus", label: "No guardar en OneDrive", danger: true,
        hint: "Se borra la copia de tu OneDrive. El juego se queda en la TV y en tu iPhone. Fuera de casa no se podrá bajar",
        command: { type: "phone-game-carry", id, carry: false } },
    ],
  };
}

/** Versión de Eden: A o ◀/▶ cambian cuál baja el actualizador (y luego se ofrece instalarla ya). */
function edenBuild(variant) {
  if (!variant?.options?.length) return [];
  const values = variant.options.map(([id]) => id);
  const i = Math.max(0, values.indexOf(variant.value));
  const go = (step) => {
    const next = variant.options[(i + step + values.length) % values.length];
    return { type: "eden-build", value: next[0], label: next[1] };
  };
  return [{ icon: "swap", label: "Versión de Eden", value: variant.options[i][1],
    hint: variant.value === "rog-ally" ? "Hecha para el procesador de la Legion Go" : "La más estable",
    command: go(1), adjust: { left: go(-1), right: go(1) } }];
}

/** Elegiste otra versión de Eden: instalarla ya o esperar a la próxima actualización. */
export function edenBuildMenu({ label }) {
  return {
    title: `Eden ${label}`, crumb: "Versión de Eden",
    subtitle: "Las próximas actualizaciones bajan esta versión. Tus juegos, partidas y controles no cambian.",
    options: [
      { icon: "download", label: "Instalarla ahora", command: { type: "emulator-install-forced", id: "eden", name: `Eden ${label}` } },
      { icon: "check", label: "En la próxima actualización", command: { type: "emulators", again: true } },
    ],
  };
}

/** Un emulador: actualizarlo o regresarlo a la versión que tenía antes de la última actualización. */
export function emulatorMenu(e) {
  const options = [];
  if (e.update && e.can_install) {
    options.push({ icon: "download", label: `Actualizar a ${e.latest}`, hint: e.installed ? `Tienes ${e.installed}` : undefined,
      command: { type: "emulator-install", id: e.id, name: e.name } });
  }
  if (e.can_rollback) {
    options.push({ icon: "undo", label: `Regresar a ${e.previous}`, hint: "Si la versión nueva salió mal",
      command: { type: "emulator-rollback", id: e.id, name: e.name } });
  }
  return { title: e.name, crumb: e.name, subtitle: e.installed ? `Versión ${e.installed}` : "", options };
}

/** Actualizar Orbital: qué cambia y "Actualizar ahora" (prueba la versión nueva; si falla, vuelve). */
export function updateMenu(info = {}) {
  // AJ-15 (25 nov 2026, C5 y V1): actualizando, se sigue usando; si falla, «Reintentar» y «Volver» (antes «Entendido» en los dos).
  if (info.busy) {
    return { title: "Actualizando Orbital…", subtitle: "Te aviso cuando termine.", options: [{ icon: "check", label: "Seguir usando Orbital", command: { type: "close" } }] };
  }
  if (info.error) {
    return { title: "Actualizar Orbital", subtitle: info.error, options: [
      { icon: "refresh", label: "Reintentar", command: { type: "update-check", force: true } },
      { icon: "back", label: "Volver", command: { type: "back" } }] };
  }
  if (!info.available) {
    return { title: "Actualizar Orbital", subtitle: "Ya tienes la versión más reciente.",
      options: [{ icon: "refresh", label: "Buscar otra vez", command: { type: "update-check", force: true } },
        { icon: "back", label: "Volver", command: { type: "back" } }] }; // TB-49: al menú de antes (o se cierra)
  }
  return {
    title: `Hay ${info.available} cambio${info.available === 1 ? "" : "s"} nuevo${info.available === 1 ? "" : "s"}`,
    subtitle: [...(Array.isArray(info.changes) ? info.changes : []).slice(0, 6).map((text) => `• ${text}`), "Tarda unos minutos."].join("\n"),
    options: [
      { icon: "refresh", label: "Actualizar ahora", command: { type: "update-apply" } },
      { icon: "close", label: "Quizás después", command: { type: "close" } }, // V6: saltar se dice así; vuelve en Ajustes › Sistema
    ],
  };
}

/**
 * Carpetas de juegos: cada emulador con cuántos juegos encontró y dónde los busca. Para agregar
 * una carpeta, Actualizar biblioteca la encuentra sola si está en Descargas, el Escritorio o
 * C:\Emuladores; si no, va en config.yaml (lo dice el pie).
 */
export function foldersMenu({ emulators = [], config = null } = {}) {
  const options = (emulators || []).map((e) => ({ ...e, rom_dirs: e.rom_dirs || [], games: e.games || 0 })).map((e) => ({
    icon: "folder", label: e.name, value: `${e.games} juego${e.games === 1 ? "" : "s"}`,
    hint: e.rom_dirs.length ? e.rom_dirs.map((d) => shortPath(d, 2)).join(" · ") : "Sin carpeta de juegos",
    command: { type: "stay" },
  }));
  options.push({ icon: "refresh", label: "Buscar juegos nuevos", hint: "Descargas, Escritorio, C:\\Emuladores",
    command: { type: "refresh" } });
  // AJ-14 (25 nov 2026, V5): en palabras, sin «rom_dirs» ni config.yaml (la ruta de la configuración está en Diagnóstico).
  return { title: "Carpetas de juegos", crumb: "Carpetas",
    subtitle: config ? "¿Tus juegos están en otra carpeta? Cópialos a Descargas, al Escritorio o a C:\\Emuladores y busca otra vez." : "", options };
}

/** Rutas largas: solo lo último ("…\orbital\mpv\mpv.exe"), que es lo que importa. */
const shortPath = (path, keep = 3) => {
  const parts = String(path || "").split(/[\\/]/).filter(Boolean);
  return parts.length > keep ? `…\\${parts.slice(-keep).join("\\")}` : String(path || "");
};
const breakable = (text) => String(text).replace(/\\/g, "\\​");
const mb = (n) => (n == null ? "—" : n >= 1024 ? `${(n / 1024).toFixed(1)} GB` : `${n} MB`);
const ago = (seconds, now) => {
  if (!seconds) return "Nunca";
  const min = Math.round((now / 1000 - seconds) / 60);
  return min < 1 ? "Hace un momento" : min < 60 ? `Hace ${min} min` : `Hace ${Math.round(min / 60)} h`;
};

/**
 * Diagnóstico: lo que ve Orbital de su equipo. Para cuando algo "no sale": en qué carpeta guarda,
 * si Windows le cambia AppData, qué encontró, memoria y los últimos avisos del registro.
 */
export function diagnosticsMenu(d = {}, { now = Date.now() } = {}) {
  const info = (icon, label, value, hint) => ({ icon, label, value, hint, command: { type: "stay" } });
  const found = d.found || {};
  const memory = d.memory || {};
  const sources = Object.entries(d.library || {}).sort((a, b) => b[1] - a[1]);
  const uptime = d.uptime == null ? "—" : d.uptime < 3600 ? `${Math.round(d.uptime / 60)} min` : `${Math.round(d.uptime / 3600)} h`;
  const redirected = d.paths?.appdata_redirected;
  return {
    title: "Diagnóstico",
    crumb: "Diagnóstico",
    subtitle: `Orbital ${d.version} · abierto hace ${uptime}`,
    options: [
      info("folder", "Configuración", redirected ? "⚠ Redirigida" : "✓ En su lugar",
        // ​ tras cada «\»: la ruta larga se parte en una carpeta, no a media palabra («Loca/lCache»).
        breakable(redirected ? `Windows guarda en ${shortPath(redirected)}: abre Orbital con su acceso directo` : shortPath(d.paths?.config) || "Valores por defecto")),
      info("folder", "Registro", "orbital.log", shortPath(d.paths?.log) || "Sin archivo (consola)"),
      info("play", "Reproductor", found.mpv ? "✓ mpv" : "Falta mpv", shortPath(found.mpv) || "Corre scripts/install-windows.ps1"),
      info("gamepad", "Tus juegos", `${sources.reduce((n, [, c]) => n + c, 0)} elementos`,
        sources.map(([s, c]) => `${s} ${c}`).join(" · ") || "Vacía"),
      info("folder", "ES-DE", found.esde ? "✓ Conectado" : "No encontrado"),
      info("assistant", "Alexa", found.alexa ? "✓ Configurada" : "Sin configurar", `Último comando: ${ago(found.alexa_last, now)}`),
      info("windows", "Memoria libre", mb(memory.free_mb),
        memory.dwm_shared_mb != null ? `Ventanas de Windows (DWM): ${mb(memory.dwm_shared_mb)}` : undefined),
      info("gamepad", "Mandos", `${(d.controllers || []).length}`,
        (d.controllers || []).map((c) => `${c.name || c.kind} (${c.home ? `Orbital: ${c.home} · ` : ""}cerrar: ${c.close})`).join(" · ") || "Ninguno conectado"),
      ...(d.problems?.length
        ? d.problems.slice(-8).reverse().map(String).map((line) => info("mark", line.includes("ERROR") ? "Error" : "Aviso", "", line))
        : [info("check", "Sin avisos recientes", "")]),
    ],
  };
}

const SCROBBLE_ACTIONS = { start: "viendo", pause: "en pausa", stop: "cerrado" };

/** Lo último que la consola le contó a Trakt («Lo último que le contaste a Trakt: …»; AJ-7, 25 nov 2026: antes «Último
 *  scrobble», una palabra de Trakt) o, si falló, por qué, en palabras. */
export function scrobbleHint(scrobble, now = Date.now()) {
  if (scrobble?.error) return `Trakt no recibe lo que ves: ${scrobble.error}`;
  const last = scrobble?.last;
  if (!last?.title) return "Tus listas en Explorar · Lo que veas se le cuenta a Trakt";
  const ago = lastPlayed(last.at, now, "").trim();
  return `Lo último que le contaste a Trakt: ${last.title} · ${SCROBBLE_ACTIONS[last.action] || last.action}${ago ? ` · ${ago}` : ""}`;
}

/** Lo que recuerda cada título: el idioma y los subtítulos que elegiste viéndolo. A lo olvida (vuelve a lo de Ajustes). */
export function rememberedMenu(titles = []) {
  return {
    title: "Lo que recuerda cada título",
    subtitle: "Lo que elegiste viendo cada uno; vale aquí y en tu iPhone. A lo olvida y vuelve a lo de Ajustes.",
    options: titles.length
      ? titles.map((t) => ({ icon: "play", label: t.title, value: t.line, command: { type: "remembered-forget", id: t.id, title: t.title } }))
      : [{ icon: "info", label: "Ningún título recuerda nada todavía", hint: "Se llena al elegir audio o subtítulos viendo algo", inert: true }],
  };
}

/** Lo que hace marcar tus plataformas, y lo que pasa si no marcas ninguna (FR-5 A; se dice donde importa, no en un chat). */
export const PLATFORMS_LEAD = "Para ti te sugiere primero lo que puedes ver en ellas; lo demás no desaparece. Sin ninguna marcada, todo sigue igual.";

/** «Netflix, Disney+» · «Netflix y 2 más» · «Ninguna»: el valor del renglón de Cuentas. */
export function platformsLine(platforms = []) {
  const names = (platforms || []).map((b) => SERVICE_NAMES[b] || b);
  if (!names.length) return "Ninguna";
  return names.length <= 2 ? names.join(", ") : `${names[0]} y ${names.length - 1} más`;
}

/** Ajustes › Cuentas › «Tus plataformas» (FR-5 A): el renglón que abre la lista. */
function platformsRow(platforms = []) {
  const any = (platforms || []).length > 0;
  return { icon: "tv", label: "Tus plataformas", value: platformsLine(platforms), ok: any,
    hint: any ? "Para ti te sugiere primero lo que puedes ver" : "Márcalas y Para ti te sugiere primero lo que puedes ver",
    help: "Sin ninguna marcada, Para ti sigue igual que hoy. Lo cambias también desde tu iPhone.", command: { type: "platforms" } };
}

/** Ajustes › Cuentas › «Tus plataformas»: cada una con su logo; A la marca o la desmarca y la lista se queda abierta. */
export function platformsMenu({ choices = [], platforms = [] } = {}) {
  const mine = new Set(platforms || []);
  return {
    title: "Tus plataformas",
    subtitle: PLATFORMS_LEAD,
    options: [
      ...choices.map((c) => {
        const on = mine.has(c.brand);
        return { icon: "tv", mark: c.logo || undefined, label: c.name, value: on ? "Sí" : "No", ok: on,
          hint: c.fresh ? undefined : "Sin «Nuevo en…» por ahora", // «Nuevo en tus plataformas» trae Netflix, Disney+, HBO Max y Paramount+
          command: { type: "platforms-toggle", brand: c.brand, name: c.name, on: !on } };
      }),
      mine.size > 0 && { icon: "close", label: "Quitar todas", hint: "Para ti vuelve a ser como antes",
        command: { type: "platforms-clear" } },
    ].filter(Boolean),
  };
}

/** Ajustes › Avisos › «Series que sigues» (PA1-A, como el iPhone): cada serie que viste, con su campana. A la cambia. */
export function followedMenu(series = []) {
  return {
    title: "Series que sigues",
    // AJ-20 (25 nov 2026): vacía, no habla de una serie que no está.
    subtitle: series.length ? "Apagada, ya no sale en tus estrenos ni en Lo nuevo de lo tuyo. Lo que viste se queda." : "Aquí eliges de qué series te aviso.",
    options: series.length
      ? series.map((s) => ({ icon: s.following ? "bell" : "bellOff", label: s.title, hint: s.year ? String(s.year) : undefined,
        value: s.following ? "Sí" : "No", ok: !!s.following,
        command: { type: "followed-toggle", id: s.id, title: s.title, following: !!s.following } }))
      // C4: qué vas a tener aquí y un primer paso, sin culpar.
      : [{ icon: "search", label: "Buscar una serie", hint: "Las series que veas salen aquí, cada una con su campana", command: { type: "search" } }],
  };
}

/**
 * Las claves gratuitas de «Para ti», con cómo sacarlas (se escriben con el teclado en pantalla de
 * login.js, o se pegan con Ctrl+V). Sin ellas, Para ti enseña lo de tu Stremio y tus juegos.
 */
export const KEY_FORMS = {
  tmdb: {
    service: "tmdb", label: "TMDB", icon: "movie", mark: "img/ratings/tmdb.svg", hint: "Plataformas y sinopsis en español",
    title: "Clave de TMDB", submitLabel: "Guardar clave",
    lead: "En themoviedb.org crea una cuenta, entra a Ajustes › API, pide una clave (uso personal) y copia la «Clave de la API».",
    fields: [{ name: "key", label: "Clave de la API de TMDB", secret: true }],
  },
  rawg: {
    service: "rawg", label: "RAWG", icon: "gamepad", hint: "Novedades y los mejor calificados en juegos",
    title: "Clave de RAWG", submitLabel: "Guardar clave",
    lead: "En rawg.io/apidocs crea una cuenta y pulsa «Get API key»: copia la clave que aparece.",
    fields: [{ name: "key", label: "Clave de RAWG", secret: true }],
  },
  mdblist: {
    service: "mdblist", label: "MDBList", icon: "trophy", hint: "Aprobadas por la crítica (Rotten Tomatoes)",
    title: "Clave de MDBList", submitLabel: "Guardar clave",
    lead: "En mdblist.com entra con tu cuenta de Trakt, ve a Preferences › API y copia la clave. Sin ella también sale, con las listas públicas.",
    fields: [{ name: "key", label: "Clave de MDBList", secret: true }],
  },
  steamgriddb: {
    service: "steamgriddb", label: "SteamGridDB", icon: "gamepad", hint: "Más portadas y fondos para tus juegos",
    title: "Clave de SteamGridDB", submitLabel: "Guardar clave",
    lead: "En steamgriddb.com entra con tu cuenta de Steam, ve a Preferences › API y copia la clave (API Key).",
    fields: [{ name: "key", label: "Clave de SteamGridDB", secret: true }],
  },
  letterboxd: {
    service: "letterboxd", label: "Letterboxd", icon: "list", mark: "img/ratings/letterboxd.svg", hint: "Tus reseñas en la ficha y tus listas",
    title: "Tu usuario de Letterboxd", submitLabel: "Guardar usuario",
    lead: "Escribe tu usuario, el de letterboxd.com/tu-usuario. Orbital solo lee lo público de tu perfil (tu diario, tus reseñas y tus listas); nunca escribe en Letterboxd.",
    fields: [{ name: "user", label: "Usuario de Letterboxd", secret: false }],
  },
  onedrive: {
    service: "onedrive", label: "Clave de OneDrive", icon: "cloud", hint: "Para ver tus películas guardadas en OneDrive",
    title: "Clave de OneDrive", submitLabel: "Guardar clave",
    lead: "En entra.microsoft.com › Registros de aplicaciones › Nuevo registro: ponle «Orbital», elige «Cuentas personales de Microsoft» y créala. En «Autenticación» activa «Permitir flujos de clientes públicos». Copia su «Id. de aplicación (cliente)».",
    fields: [{ name: "id", label: "Id. de aplicación (cliente)", secret: false }],
  },
  trakt: {
    service: "trakt", label: "Clave de Trakt", icon: "link", mark: "img/ratings/trakt.svg", hint: "Para conectar Trakt: tendencias, tus listas y recomendaciones",
    title: "Clave de Trakt", submitLabel: "Guardar clave",
    lead: "En developer.trakt.tv crea una aplicación (en «Redirect URIs» escribe https://localhost; lo demás puede quedar vacío) y copia su Client ID. Las aplicaciones nuevas no tienen Client Secret: déjalo vacío.",
    fields: [{ name: "id", label: "Client ID", secret: false }, { name: "secret", label: "Client Secret (si tu aplicación tiene)", secret: true, optional: true }],
  },
};

/** OneDrive en Cuentas: primero su clave (el Id. de la aplicación), luego conectar y elegir la carpeta de tus videos. */
export function onedriveRow(status) {
  if (!status) return null;
  const base = { icon: "cloud", label: "OneDrive" };
  if (!status.configured) return { ...base, value: "Configurar", hint: "Primero, su clave (el Id. de la aplicación)", command: { type: "keys", service: "onedrive" } };
  if (!status.linked) return { ...base, value: "Conectar OneDrive", hint: "Tus películas guardadas ahí", command: { type: "onedrive-link" } };
  const found = status.scanning ? "Buscando tus videos…" : status.folder ? `${status.titles} títulos en «${status.folder}»` : "Elige la carpeta de tus videos";
  return { ...base, value: "✓ Conectada", ok: true, hint: status.error || status.notice || found, command: { type: "onedrive-account" } };
}

/** OpenSubtitles (como el iPhone): tu cuenta gratuita para tener muchos más subtítulos y los de tu copia exacta. Sin la
 *  clave de la app en esta consola no sale (no serviría). */
export const OPENSUBTITLES_FORM = {
  id: "opensubtitles", title: "Conectar OpenSubtitles", submitLabel: "Conectar OpenSubtitles",
  lead: "Más subtítulos y de tu copia exacta. Crea tu cuenta gratis en opensubtitles.com/es/users/sign_up (desde el celular) y escribe aquí tu usuario y contraseña.",
  missing: "Escribe tu usuario y tu contraseña.",
  fields: [{ name: "username", label: "Usuario de OpenSubtitles", secret: false }, { name: "password", label: "Contraseña", secret: true }],
};

export function opensubtitlesRow(status) {
  if (!status?.available) return null;
  const base = { icon: "captions", label: "OpenSubtitles" };
  if (!status.connected) return { ...base, value: "Conectar OpenSubtitles", hint: "Más subtítulos y de tu copia exacta", command: { type: "os-connect" } };
  const left = Number.isInteger(status.remaining) ? `Te quedan ${status.remaining} hoy` : "Más subtítulos y de tu copia exacta";
  return { ...base, value: "✓ Conectada", ok: true, hint: `${status.username} · ${left}`, command: { type: "os-account" } };
}

/** OpenSubtitles conectado: desconectar («Dejarla conectada» primero). */
export function opensubtitlesMenu(status) {
  return {
    title: "OpenSubtitles", subtitle: `Conectada como ${status?.username || "tú"}. Sin ella, los subtítulos salen del complemento de siempre (menos opciones).`,
    options: [
      { icon: "close", label: "Dejarla conectada", command: { type: "close" } },
      { icon: "minus", label: "Desconectar OpenSubtitles", danger: true, command: { type: "os-disconnect" } }, // AJ-9: con su objeto
    ],
  };
}

/** OneDrive conectado: la carpeta, buscar de nuevo y desconectar («Dejarlo conectado» primero; AJ-9, 25 nov 2026: antes
 *  «Dejarlo como está», que no dice qué protege). */
export function onedriveMenu(status) {
  return {
    title: "OneDrive", subtitle: "Orbital solo lee la carpeta que elijas: nunca cambia ni borra nada.",
    options: [
      { icon: "close", label: "Dejarlo conectado", command: { type: "close" } },
      { icon: "folder", label: "Carpeta de tus videos", value: status?.folder || "Elegir", command: { type: "onedrive-folder", path: "" } },
      status?.folder && { icon: "refresh", label: "Buscar de nuevo", hint: "Lo nuevo que subiste", command: { type: "onedrive-scan" } },
      { icon: "cloud", label: "Clave de OneDrive", value: "✓ Guardada", ok: true, command: { type: "keys-menu", service: "onedrive" } },
      { icon: "minus", label: "Desconectar OneDrive", danger: true, command: { type: "onedrive-unlink" } },
    ].filter(Boolean),
  };
}

/** Elegir la carpeta: «Usar esta carpeta» y sus subcarpetas (A entra). */
export function onedriveFolderMenu(path, folders) {
  return {
    title: path ? path.split("/").at(-1) : "Tu OneDrive", subtitle: path ? `OneDrive › ${path.split("/").join(" › ")}` : "Elige dónde están tus películas y series",
    options: [
      path && { icon: "check", label: "Usar esta carpeta", command: { type: "onedrive-use", path } },
      ...folders.map((f) => ({ icon: "folder", label: f.name, value: f.count ? String(f.count) : "", command: { type: "onedrive-folder", path: f.path } })),
      !folders.length && { icon: "info", label: "Aquí no hay más carpetas", inert: true },
    ].filter(Boolean),
  };
}

/** «Conectar un aparato» (IOS-3): el mismo nombre que su pantalla, y el que dice el iPhone («Ajustes › Cuentas › Conectar un
 *  aparato»). Antes «Conectar otro», y sin aparatos el renglón se llamaba «iPhone». */
const CONNECT_DEVICE = { icon: "phone", label: "Conectar un aparato", value: "", hint: "iPhone o iPad, con un código QR", command: { type: "phone-link" } };

/** Cuentas: un renglón por iPhone o iPad que conoce Orbital (la app dice quién es), el abierto ahora con «✓ Conectado»,
 *  y al final «Conectar un aparato» con el QR. Con llaves por aparato (K1-A) salen los emparejados, y cada uno abre su hoja
 *  con «Quitar». Sin aparatos con nombre (app vieja): el renglón de siempre. */
export function phoneRows(settings, now = Date.now()) {
  const paired = settings.paired_devices || [];
  if (paired.length) {
    const rows = paired.map((device) => {
      const row = phoneRow(device.seen, now, device.live);
      return { ...row, label: device.name || PLATFORM_NAMES[device.platform] || "iPhone", value: row.ok ? row.value : "",
        hint: row.ok ? row.hint : row.hint === "Con un código QR" ? "Con su propia conexión" : row.hint,
        command: { type: "device-menu", id: device.device_id } };
    });
    return [{ heading: true, label: "Aparatos conectados" }, ...rows, CONNECT_DEVICE];
  }
  const known = settings.companion_devices || [];
  if (!known.length) {
    const row = phoneRow(settings.companion_seen, now, settings.companion_live);
    return [row.hint === "Con un código QR" ? CONNECT_DEVICE : row]; // nunca usado: el renglón dice adónde lleva
  }
  const rows = known.map((device) => {
    const kind = device.kind === "ipad" ? "iPad" : "iPhone";
    const label = device.name && !["iphone", "ipad"].includes(device.name.toLowerCase()) ? device.name : kind;
    return { ...phoneRow(device.seen, now, device.live), label };
  });
  return [...rows, CONNECT_DEVICE];
}

const PLATFORM_NAMES = { iphone: "iPhone", ipad: "iPad", mac: "Mac" };

/** Un aparato emparejado (K1-A): «Quitar» pide confirmar y «Dejarlo conectado» va primero. */
export function deviceMenu(device) {
  const name = device.name || PLATFORM_NAMES[device.platform] || "iPhone";
  return {
    title: name,
    subtitle: "Tiene su propia conexión con esta TV.",
    options: [
      { icon: "close", label: "Dejarlo conectado", command: { type: "close" } },
      { icon: "minus", label: "Quitar el aparato", danger: true, hint: "Para volver, escanea el código de la TV",
        command: { type: "device-remove-ask", id: device.device_id, name } },
    ],
  };
}

/** CX8-A: un iPhone con el código de antes pide su propia llave sin volver a escanear. Sin este sí no hay llave; «No darle
 *  conexión» va primero (C3: los dos botones repiten el verbo de la pregunta). */
export function deviceUpgradeMenu(event) {
  const name = event.name || PLATFORM_NAMES[event.platform] || "iPhone";
  return {
    title: `¿Darle su propia conexión a ${name}?`,
    subtitle: "Lo pide con el código de antes, para no volver a escanear. Si no fuiste tú, elige «No darle conexión». La pregunta dura 3 minutos.",
    options: [
      { icon: "close", label: "No darle conexión", command: { type: "device-upgrade", id: event.id, yes: false } },
      { icon: "check", label: "Darle su propia conexión", command: { type: "device-upgrade", id: event.id, yes: true, name } },
    ],
  };
}

/** «¿Quitar el aparato?»: no hay Deshacer (su llave deja de existir), por eso se pregunta. */
export function deviceRemoveMenu(command) {
  return {
    title: `¿Quitar ${command.name}?`,
    subtitle: "Deja de hablar con esta TV al instante. Para volver, escanea el código de la TV otra vez.",
    options: [
      { icon: "close", label: "Dejarlo conectado", command: { type: "back" } },
      { icon: "minus", label: "Quitar el aparato", danger: true, command: { type: "device-remove", id: command.id, name: command.name } },
    ],
  };
}

export const PHONE_LIVE = 120; // s: la app abierta pregunta cada 5 s; dos minutos sin saber de ella ya no es «conectado»

/** El iPhone en Cuentas: «✓ Conectado» solo si la app habló con Orbital hace un momento (`live`, al segundo). Antes
 *  bastaba con haberla usado en 60 días, y decía «Conectado» aunque el iPhone hubiera perdido la conexión. Si se usó
 *  antes, cuándo (sin palomita). Siempre abre el QR: conectar otro o volver a conectarlo. */
export function phoneRow(seen, now = Date.now(), live = 0) {
  const row = { icon: "phone", label: "iPhone", command: { type: "phone-link" } };
  if (Number(live) > 0 && now / 1000 - Number(live) < PHONE_LIVE) return { ...row, value: "✓ Conectado", ok: true, hint: "Abierto ahora" };
  if (!(Number(seen) > 0 && now / 1000 - Number(seen) < 60 * 86400)) return { ...row, value: "Conectar", hint: "Con un código QR" };
  const ago = sentenceAgo(seen, now);
  return { ...row, value: "Conectar", hint: ago === "ahora" ? "Lo usaste ahora" : ago === "ayer" ? "Lo usaste ayer" : `Lo usaste hace ${ago}` };
}

/** Un renglón de Cuentas: «Agregar clave» o «✓ Guardada» (escrita aquí: cambiar o quitar; o en config.yaml: se puede escribir otra).
 *  Antes decía «En config.yaml», que no le dice nada a quien no lo armó. */
function keyRow(service, status) {
  const form = KEY_FORMS[service];
  const ready = service === "trakt" ? !!status.trakt?.configured : !!status[service];
  const saved = (status.saved || []).includes(service);
  // Letterboxd no es una clave: dice tu usuario («@fernando»).
  const shown = service === "letterboxd" && status.letterboxd ? `@${status.letterboxd}` : "✓ Guardada";
  return { icon: form.icon, mark: form.mark, label: form.label, hint: form.hint,
    value: saved || ready ? shown : service === "letterboxd" ? "Agregar usuario" : "Agregar clave", ok: saved || ready, // AJ-8: con su objeto
    command: saved ? { type: "keys-menu", service } : { type: "keys", service } };
}

/** Una clave que ya escribiste: cambiarla o quitarla (y «Conservar la clave» va primero). */
export function keysMenu(service) {
  const form = KEY_FORMS[service];
  return {
    title: form?.title || "Clave",
    subtitle: "Está guardada cifrada en esta consola.",
    options: [
      { icon: "close", label: "Conservar la clave", command: { type: "close" } },
      { icon: "key", label: "Cambiar la clave", command: { type: "keys", service } },
      { icon: "minus", label: service === "letterboxd" ? "Quitar tu usuario" : "Quitar la clave", danger: true, command: { type: "keys-remove", service } },
    ],
  };
}
