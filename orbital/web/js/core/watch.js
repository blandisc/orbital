/**
 * Lógica pura de la ficha de películas y series (con pruebas en tests/web): qué botones
 * ofrecer y en qué estado está cada episodio.
 */
import { duration } from "./format.js";

// «quedan 22 min». Sin «termina a las…» en la ficha: al usuario no le sirve ahí (sí en el Inicio y el reproductor).
const left = (resume) => {
  const rest = resume?.duration && resume?.position ? resume.duration - resume.position : 0;
  return rest > 60 ? `quedan ${duration(rest)}` : null;
};

/**
 * La línea de avance bajo los datos (fuera de los botones, que así caben en un renglón):
 * "T8 E23 · Homer's Enemy · quedan 11 min" con su barra, o "Sigue: T8 E24 · Nombre".
 */
export function titleProgress(details) {
  const resume = details?.resume;
  if (!resume) return null;
  const started = resume.position > 0;
  const fraction = started && resume.duration > 0 ? Math.min(1, resume.position / resume.duration) : null;
  if ((details.kind || "movie") === "series") {
    const episode = [resume.label, resume.episode_title].filter(Boolean).join(" · ");
    // Lo que queda va antes del nombre del episodio: con un nombre largo, lo que se recorta es el nombre.
    return started ? { label: [resume.label, left(resume), resume.episode_title].filter(Boolean).join(" · "), fraction }
      : { label: `Sigue: ${episode}`, fraction: null };
  }
  return started ? { label: left(resume) ? left(resume).replace(/^q/, "Q") : "Casi terminada", fraction } : null;
}

/** «Continuar T3 E5» / «Ver T3 E6»; sin el episodio dicho, nunca «Continuar» a secas (V1, TB-44): «Continuar el episodio». */
const resumeLabel = (started, label) => (label ? `${started ? "Continuar" : "Ver"} ${label}` : started ? "Continuar el episodio" : "Ver el episodio");

/**
 * Botones de la ficha. El primero es lo más probable y lleva el foco:
 * "Continuar T3 E5" si ibas a medias, "Ver T3 E6" si terminaste el anterior, "Ver" si es nueva.
 */
/** El botón de Descargar según cómo va (para ver sin internet): Descargar · Descargando 42 % · Descargada. */
export function downloadAction(job) {
  if (!job) return { id: "download", icon: "download", label: "Descargar" };
  // FI-2: prendido, el nombre dice el estado y el pie el verbo de A (abre la hoja con «Borrar la descarga», como el iPhone).
  if (job.status === "done") return { id: "download", icon: "check", label: "Descargada", verb: "Borrar la descarga", active: true };
  if (job.status === "failed") return { id: "download", icon: "refresh", label: "Reintentar la descarga", short: "Reintentar" };
  const pct = job.progress != null ? Math.floor(job.progress * 100) : null;
  return { id: "download", icon: "download", label: pct != null ? `Descargando ${pct} %` : "En espera", short: pct != null ? `${pct} %` : "En espera" };
}

/** Una serie con episodios se maneja desde su lista: la ficha abre ahí, en el que sigue. */
export const episodesLed = (details, kind = "movie") =>
  !!details && !details.error && (details.kind || kind) === "series" && (details.seasons || []).some((s) => s.episodes?.length);

/** «Pedirlo y avisarme» a Real-Debrid (RD-1) o, ya pedido, cuánto lleva (A abre el pedido, con «Cancelar pedido»).
 * `request`: "ask" | un porcentaje | null. Las palabras son las de design/vocabulario.json. */
export function debridAction(request) {
  // FQ1-A: ya arranca en otro idioma; al lado de «Ver», pedir el tuyo («Pedir a la nube en latino»).
  // PT5: la nube con flecha (la flecha sola es «Descargar»).
  if (request?.label) return { id: "rd-request", icon: "cloudDownload", label: request.label, short: "Pedirla" };
  if (request === "ask") return { id: "rd-request", icon: "cloudDownload", label: "Pedir a la nube", short: "Pedir" };
  if (typeof request === "number") return { id: "rd-request", icon: "cloudDownload", label: `Bajando en la nube · ${request} %`, short: "Tu pedido", verb: "Ver tu pedido", active: true }; // PT3: el % va en su renglón, con barra
  return null;
}

/** Cómo vas con un título (G1-A, como `TitleStatus.decide` del iPhone): «none», «in_list», «watching», «watched» o
 * «dropped». Se deduce de lo que ya se sabe (Mi lista, lo visto, lo dejado). `dropped`: la serie está dejada. */
export function decideStatus({ series, inList, watched, released, upcoming, dropped }) {
  if (series) {
    if (dropped) return "dropped";
    // Trakt saca una serie de Mi lista al ver su primer episodio: si sigue ahí, la volviste a poner tú y manda mientras no la empiezas.
    if (watched > 0) return released > 0 && watched >= released && !upcoming ? "watched" : "watching";
    return inList ? "in_list" : "none";
  }
  // Una película vista que está en Mi lista la volviste a guardar para verla otra vez.
  if (inList) return "in_list";
  return watched > 0 ? "watched" : "none";
}

/** El estado de la ficha abierta, con lo que trae `details` (`in_library`, `watched`, `seen`, `resume`, `seasons`). */
export function titleStatus(details, { kind = "movie", dropped = false, now = Date.now() } = {}) {
  if (!details || details.error) return "none";
  const series = (details.kind || kind) === "series";
  if (!series) return decideStatus({ series, inList: !!details.in_library, watched: details.seen ? 1 : 0, released: 1, upcoming: false, dropped });
  const episodes = (details.seasons || []).filter((s) => s.season !== 0).flatMap((s) => s.episodes || []);
  const out = (e) => { const t = Date.parse(e.released || ""); return Number.isNaN(t) || t <= now; };
  const ids = new Set(episodes.map((e) => e.id));
  let watched = (details.watched || []).filter((id) => ids.has(id)).length;
  // A medias o ya pasado del primero: también la estás viendo, aunque aún no llegue lo visto.
  const resume = details.resume;
  if (!watched && resume && (resume.position > 0 || (resume.video_id && resume.video_id !== episodes[0]?.id))) watched = 1;
  return decideStatus({ series, inList: !!details.in_library, watched, released: episodes.filter(out).length,
    upcoming: episodes.some((e) => !out(e)), dropped });
}

/** El botón de estado (G1-A): lo que dice y su ícono, como `statusTitle` y `statusSymbol` del iPhone. */
// FI-2 (pasada del 24 nov): `verb` es lo que dice el pie para A sobre el botón ya prendido (el nombre dice el estado). En Mi
// lista, A la quita (con «Deshacer»); con otro estado, A abre «¿Cómo vas?» (X también).
export const STATUS_WORDS = {
  none: { label: "Mi lista", icon: "bookmark" },
  in_list: { label: "En Mi lista", icon: "bookmarkFill", verb: "Quitar de Mi lista" },
  watching: { label: "Viendo", icon: "watching", verb: "¿Cómo vas?" },
  watched: { label: "Vista", icon: "checkCircle", verb: "¿Cómo vas?" },
  dropped: { label: "La dejé", icon: "hide", verb: "¿Cómo vas?" },
};
/** El botón de la ficha (revisión 2 del 11 nov, como `ActionTileLabel(detail:)` del iPhone): siempre «Guardar», con el
 *  marcador relleno si ya tiene estado; el estado («En Mi lista», «Viendo», «Vista», «La dejé») va aparte, en chico. */
const statusAction = (status) => ({ id: "status", status, ...STATUS_WORDS[status], label: "Guardar",
  icon: status === "none" ? "bookmark" : "bookmarkFill", detail: status === "none" ? null : STATUS_WORDS[status].label,
  active: status !== "none" });

export function titleActions(details, { kind = "movie", phone = false, download = undefined, own = null, plays = null, trakt = false, request = null, status = null } = {}) {
  if (!details) return [];
  if (details.error) return [{ id: "retry", label: "Reintentar", icon: "refresh", primary: true }];
  const resume = details.resume;
  const out = [];
  // Serie con episodios: lo que se ve vive en la lista (abre en el que sigue, marcado «Continuar» o «Sigue»; A lo ve,
  // Y elige su versión, X lo descarga). Aquí solo lo que es de la serie. Antes había un «Continuar T3 E5» a la izquierda
  // y los episodios a la derecha (lo mismo dos veces), y «Versión» y «Descargar» de un episodio que no se veía cuál era.
  // «Guardada» si está en Mi lista o en tu watchlist / una de tus listas de Trakt (como el iPhone).
  const saved = details.in_library || details.saved_elsewhere;
  const ask = debridAction(request);
  if (episodesLed(details, kind)) {
    // R2-8: el principal blanco «Continuar T1 E3» (o «Ver T1 E3»), como el iPhone; con su cápsula de versión al lado. En la
    // lista, el que sigue lleva ▶ (antes una cápsula «Sigue» y, arriba, «Sigue: T1 E3», lo mismo dos veces).
    if (resume?.video_id) {
      const next = { id: "play", video_id: resume.video_id, primary: true, icon: "play",
        label: resumeLabel(resume.position > 0, resume.label) };
      if (plays?.line && (!plays.video_id || plays.video_id === resume.video_id)) next.hint = plays.line;
      out.push(ask && request === "ask" ? { ...ask, primary: true, video_id: resume.video_id } : next);
      if (ask && request !== "ask") out.push(ask);
    } else if (ask) out.push(ask); // lo primero de la fila: es lo único que sirve si no hay versión que arranque
    // G1-A: un solo botón dice cómo vas (reemplaza a «Guardar», «Marcar como vista» y la campana, que viven en su menú).
    out.push(statusAction(status || (saved ? "in_list" : "none")));
    if (details.trailer) out.push({ id: "trailer", icon: "trailer", label: "Tráiler" });
    if (trakt) out.push(RATE);
    if (phone) out.push(PHONE);
    if (own?.versions > 1) out.push({ id: "versions", icon: "cover", label: `Versiones en tu carpeta (${own.versions})`, short: "Versiones" });
    if (own) out.push({ id: "fix", icon: "search", label: "¿No es esta serie? Corregir ficha", short: "Corregir ficha" });
    return out;
  }
  // Como el iPhone: el principal y, debajo, Guardar · Descargar · Tráiler · Fuente; luego lo de la tele (Desde el inicio,
  // que en el iPhone es un enlace bajo «Continuar», y Al iPhone).
  let restart = null;
  if ((details.kind || kind) === "series") {
    const first = (details.seasons || []).find((s) => s.season !== 0)?.episodes[0];
    if (resume?.video_id) {
      const started = resume.position > 0;
      out.push({ id: "play", video_id: resume.video_id, primary: true, icon: "play",
        label: resumeLabel(started, resume.label) });
      if (started) restart = { id: "restart", video_id: resume.video_id, icon: "fromStart", label: "Desde el principio", short: "Desde el inicio" };
    } else if (first) {
      // El primero de verdad (hay series que empiezan en la temporada 2 o en el episodio 0).
      const firstSeason = (details.seasons || []).find((s) => s.season !== 0)?.season ?? 1;
      out.push({ id: "play", video_id: first.id, primary: true, icon: "play", label: `Ver T${firstSeason} E${first.episode ?? 1}` });
    }
  } else if (resume?.position > 0) {
    out.push({ id: "play", primary: true, icon: "play", label: "Continuar la película" }); // V1 (TB-44): con su objeto
    restart = { id: "restart", icon: "fromStart", label: "Desde el principio", short: "Desde el inicio" };
  } else {
    out.push({ id: "play", primary: true, icon: "play", label: "Ver" });
  }
  // Bajo «Ver», cómo va a sonar («Latino · 1080p · Sin subtítulos»), si es lo que ese botón pone (el mismo episodio).
  if (out[0] && plays?.line && (!out[0].video_id || out[0].video_id === plays.video_id)) out[0].hint = plays.line;
  // Nada arranca al instante: «Pedir a la nube» toma el lugar de «Ver» (vocabulario.json; como el iPhone). «Ver» solo
  // pondría el video de aviso de Real-Debrid. Con algo al instante, el pedido va al lado («Pedir a la nube en latino»).
  if (ask && request === "ask" && out[0]?.id === "play") out[0] = { ...ask, primary: true, video_id: out[0].video_id };
  else if (ask) out.push(ask);
  // G1-A: el botón de estado (Mi lista · En Mi lista · Vista · La dejé), como el iPhone; «Marcar como vista» vive en su menú.
  out.push(statusAction(status || (saved ? "in_list" : "none")));
  // Una serie sin episodios (ni uno en el que ibas) no tiene fuente que elegir: el botón no hacía nada.
  const playable = (details.kind || kind) !== "series" || resume?.video_id || (details.seasons || []).some((s) => s.episodes?.length);
  // Descargar aquí, para ver sin internet (el episodio que sigue o la película), como el iPhone.
  if (playable && download !== undefined) out.push(downloadAction(download));
  // Solo con un iPhone conectado (si no, ni aparecen): el episodio que sigue o el enfocado.
  if (details.trailer) out.push({ id: "trailer", icon: "trailer", label: "Tráiler" });
  if (trakt) out.push(RATE);
  // R2-8: «Versión» en un solo lugar. Si «Ver» ya trae su cápsula («🇲🇽 · 1080p · CC», que con Y o un toque abre las versiones),
  // no hay además un botón; sin cápsula, el botón con el ícono de calidad (`hd`: `list` es «Episodios»).
  if (playable && !out[0]?.hint) out.push({ id: "sources", icon: "hd", label: "Versión", short: "Versión" });
  if (restart) out.push(restart);
  if (playable && phone) out.push(PHONE);
  // Desde Mi media (tu OneDrive), como el iPhone: elegir cuál de tus versiones ver y corregir la ficha si no es esta.
  if (own?.versions > 1) out.push({ id: "versions", icon: "cover", label: `Versiones en tu carpeta (${own.versions})`, short: "Versiones" });
  if (own) out.push({ id: "fix", icon: "search", label: `¿No es esta ${(details.kind || kind) === "series" ? "serie" : "película"}? Corregir ficha`, short: "Corregir ficha" });
  return out;
}

/** R2-8: un solo botón para el iPhone (antes dos casi iguales, «Al iPhone» y «Bajar al iPhone»); abre las dos opciones. */
const PHONE = { id: "phone", icon: "phone", label: "Al iPhone" };

/** Con Trakt, calificar con estrellas (como el iPhone); «¿Cuándo la viste?» está en el menú del estado (G1-A). */
const RATE = { id: "rate", icon: "star", label: "Calificar" };

const RELEASE_FORMAT = { day: "numeric", month: "short" };

/**
 * Estado de cada episodio: visto (los anteriores al que ibas), a medias (con su barra) o por
 * estrenar ("Se estrena el 12 oct"). Los especiales no cuentan para "visto".
 */
/** La temporada que acabas de terminar (G7-B, como `RatingsModel.endsSeason` del iPhone): antes le faltaba algo de lo que ya
 * salió y ahora la viste toda. null si ninguna. `before` y `after`: los `episodeStates` de antes y de ahora. */
export function finishedSeason(seasons, before, after) {
  for (const s of seasons || []) {
    if (s.season === 0) continue;
    const out = (s.episodes || []).filter((e) => !after.get(e.id)?.upcoming);
    const all = (states) => out.length > 0 && out.every((e) => states.get(e.id)?.watched);
    if (all(after) && !all(before)) return s.season;
  }
  return null;
}

export function episodeStates(details, now = Date.now()) {
  const states = new Map();
  const seasons = details?.seasons || [];
  const order = seasons.filter((s) => s.season !== 0).flatMap((s) => s.episodes);
  const resume = details?.resume;
  const at = resume ? order.findIndex((e) => e.id === resume.video_id) : -1;
  if (details?.watched?.length) { // los que Stremio sabe que viste
    for (const id of details.watched) states.set(id, { watched: true });
  } else { // sin ese dato: todo lo anterior al que ibas
    order.forEach((ep, i) => {
      if (i < at) states.set(ep.id, { watched: true });
    });
  }
  if (at >= 0 && resume.position > 0 && resume.duration > 0) {
    // «quedan 20 min»: lo que falta del que vas viendo (en segundos, como lo manda el servidor).
    states.set(resume.video_id, { progress: Math.min(1, resume.position / resume.duration),
      left: Math.max(1, Math.round((resume.duration - resume.position) / 60)) });
  }
  for (const ep of seasons.flatMap((s) => s.episodes)) {
    const when = ep.released ? Date.parse(ep.released) : NaN;
    if (!Number.isNaN(when) && when > now) {
      // Otro año: con el año («Se estrena el 31 dic 2029»; sin él parecía este diciembre).
      const date = new Date(when);
      const format = date.getFullYear() === new Date(now).getFullYear() ? RELEASE_FORMAT : { ...RELEASE_FORMAT, year: "numeric" };
      states.set(ep.id, { upcoming: `Se estrena el ${date.toLocaleDateString("es", format)}` });
    }
  }
  return states;
}

const RES_ORDER = ["4K", "1440p", "1080p", "720p", "480p"];

/**
 * Qué hay para ver, antes de elegir (como "4K · Dolby Vision · Atmos" de Apple TV): mejor
 * resolución, HDR, sonido, idiomas y si alguna arranca al instante. Solo cuenta lo que se puede
 * ver de verdad (las primeras fuentes, ya ordenadas por tus preferencias).
 */
/**
 * A dónde va el foco entre los botones de la ficha: todos en un renglón («Ver» y, a su lado, los redondos), como Apple TV.
 * ← → los recorre; ↑ y ↓ salen del renglón (↓ a los episodios o a «Más como esto», ↑ en una serie a nada).
 * Devuelve el índice nuevo, "up" / "down" (sale del renglón) o null (no hay a dónde: el foco rebota).
 */
export function actionStep(count, index, act) {
  if (act === "right") return index < count - 1 ? index + 1 : null;
  if (act === "left") return index > 0 ? index - 1 : null;
  if (act === "down" || act === "up") return act;
  return null;
}

/** Tu copia en OneDrive (el servidor la pone primero): se dice así, como el iPhone, y no «Idioma desconocido». */
export const OWN_SOURCE = "Tu OneDrive";
export const isOwnSource = (src) => src?.addon === OWN_SOURCE;

/** Cómo sabemos el idioma de una pista (streams.EVIDENCE), en palabras. */
export const PROOF_LABELS = {
  seen: "Comprobado", name: "Lo dice el nombre", site: "Lo dice el sitio", original: "Es el original",
  assumed: "No dice idioma", maybe: "Tal vez",
};
const VERSION_RES = ["4K", "1080p", "720p", "SD"];
// 1440p (algunas de anime) va con las de 1080p, como en el servidor (streams.res_class) y en el iPhone.
const versionRes = (src) => {
  const res = src.resolution === "1440p" ? "1080p" : src.resolution;
  return ["4K", "1080p", "720p"].includes(res) ? res : "SD";
};
const JUNK = ["CAM", "Tráiler", "3D"];
/** Parece de otro título («¿Otro título?») o de otra temporada («¿Otro episodio?»). */
const doubtful = (src) => Boolean(src?.other_title || src?.other_episode);

/**
 * «Versión»: una fila por IDIOMA DE AUDIO y, en cada una, solo las calidades que hay (la mejor de cada una,
 * en el orden del servidor). Sin casillas vacías ni contadores. Primero tu idioma (en español, el doblaje que
 * prefieres, luego «Español (no dice cuál)» y luego el otro), luego el original, luego el español que quede y luego
 * los demás.
 * Una fuente con varias pistas sale en cada fila de sus idiomas. Grabadas en el cine, tráileres y 3D no salen
 * (salvo que no haya otra cosa). `prefs`: { audio: "en" | "es", spanish: "es-419" | "es-ES" | "" }.
 * Devuelve [{ code, name, role, options: [{ res, source, proof, all }] }]; `all`: las de esa fila y calidad (X).
 */
export function versionRows(sources = [], prefs = {}) {
  // Las reglas del iPhone (SourcesModel.languageRows) y del servidor (watch.version_layout), que comparan los escenarios
  // comunes: en cada casilla la primera del servidor (la mejor para ti), salvo una de otro título u otro episodio si hay
  // otra; SD solo si ese idioma no tiene nada mejor (salvo la recomendada); las filas en tu orden.
  const usable = sources.filter((s) => !(s.tags || []).some((t) => JUNK.includes(t)));
  const pool = usable.length ? usable : sources;
  const recommended = prefs.recommended ?? pool[0]?.id;
  const rowCode = (lang) => (lang.code.startsWith("es") ? (lang.proof === "maybe" ? "es" : lang.code) : lang.code.split("-")[0]);
  const rows = new Map();
  for (const src of pool) {
    const langs = src.audio_langs?.length ? src.audio_langs
      : [{ code: isOwnSource(src) ? "own" : "other", name: isOwnSource(src) ? OWN_SOURCE : "Sin idioma", proof: "" }];
    const placed = new Set(); // una versión, una vez por fila
    for (const lang of langs) {
      const code = lang.code === "own" || lang.code === "other" ? lang.code : rowCode(lang);
      const row = rows.get(code) || { code, name: code === lang.code ? lang.name : code === "es" ? "Español (no dice cuál)" : lang.name,
        original: false, cells: new Map() };
      row.original ||= lang.proof === "original";
      if (!placed.has(code)) {
        placed.add(code);
        const res = versionRes(src);
        const cell = row.cells.get(res) || { res, source: src, proof: lang.proof, all: [] };
        if (doubtful(cell.source) && !doubtful(src)) Object.assign(cell, { source: src, proof: lang.proof });
        cell.all.push(src);
        row.cells.set(res, cell);
      }
      rows.set(code, row);
    }
  }
  const dub = ["es-419", "es-ES"].includes(prefs.spanish) ? prefs.spanish : null;
  const want = prefs.audio === "es" && dub ? dub : prefs.audio || "en";
  const mine = prefs.audio === "es" ? (dub ? [dub] : ["es-419", "es-ES"]) : [want];
  const plan = (prefs.plan?.length ? prefs.plan : want === "es-419" ? ["original", "en", "es-ES"] : []).filter((c) => c !== want);
  const rank = (row) => {
    if (row.code === "own") return -1;
    const yours = row.code === want || (want.length === 2 && row.code.startsWith(want));
    if (row.code === want && (want.length > 2 || !want.startsWith("es"))) return 0;
    if (yours) return row.code === "es" ? 2 : 1;
    if (row.code === "es" && want.startsWith("es")) return 2;
    const place = plan.findIndex((c) => (c === "original" ? row.original : c === row.code));
    if (place >= 0) return 3 + place;
    if (row.original) return 15;
    if (row.code.startsWith("es")) return 20;
    return 30;
  };
  const size = (row) => [...row.cells.values()].reduce((n, c) => n + c.all.length, 0);
  const order = [...rows.values()];
  return order
    .map((row, i) => ({ row, i }))
    .sort((a, b) => rank(a.row) - rank(b.row) || size(b.row) - size(a.row) || a.i - b.i)
    .map(({ row }) => {
      let options = VERSION_RES.filter((r) => row.cells.has(r)).map((r) => row.cells.get(r));
      if (options.length > 1) options = options.filter((o) => o.res !== "SD" || o.source.id === recommended);
      return {
        code: row.code, name: row.name,
        role: mine.includes(row.code) ? "Tu idioma" : row.code === "es" ? "No dice si latino o castellano" : row.original ? "Original" : "",
        // PT-V (Fernando, 4 nov): lo que no es de tus idiomas va en «Más idiomas», como el iPhone (version_layout: rank 30).
        more: rank(row) >= 30,
        options,
      };
    })
    .filter((row) => row.options.length);
}

/** R3 (revisión 2 del 11 nov, como el iPhone `AllSources.pictureWords`/`soundWords`): lo que trae una versión en palabras de
 * todos los días, sin siglas: «Dolby Vision» o «HDR»; «Dolby Atmos» o «sonido envolvente». Las siglas (HDR10+, 5.1, WEB-DL)
 * quedan en el nombre técnico, al abrir la casilla con X. */
export function plainFacts(src) {
  const hdr = src?.hdr || [];
  const picture = hdr.includes("DV") ? "Dolby Vision" : hdr.includes("HDR") || hdr.includes("HDR10+") ? "HDR" : null;
  const sound = src?.audio === "Atmos" ? "Dolby Atmos" : src?.audio ? "sonido envolvente" : null;
  return [picture, sound].filter(Boolean);
}

/** Nube = Real-Debrid (revisión 2 del 11 nov, como el iPhone): en «Versión» se dice «la nube», nunca «Real-Debrid» suelto.
 * Lo que ya arranca de tu nube, «Ya está en la nube»; lo que hay que pedir, «Todavía no está en la nube: puede tardar en
 * abrir». Lo tuyo o un enlace directo no pasa por la nube: null. */
export function cloudLine(src) {
  if (!src?.debrid || isOwnSource(src)) return null;
  return src.cached ? "Ya está en la nube" : "Todavía no está en la nube: puede tardar en abrir";
}

/** N2-A (Fernando, 4 nov; escenarios 24 y 30): ¿la pediste (o la trae un paquete tuyo) y sigue en camino? `known`: su
 * pedido en la libreta (por la huella). Su tarjeta va con las de arriba, nunca en «Hay que pedirlas» (`requested_pending`). */
export const pendingRequest = (known) => ["queued", "downloading", "no_peers"].includes(known?.state);

/** Las de «Versión» en sus dos grupos: las que arrancan (o ya pediste y vienen en camino) y las que hay que pedir. */
export function versionGroups(found, askedOf = () => null) {
  const later = (s) => s.debrid && !s.cached && !isOwnSource(s) && !pendingRequest(askedOf(s));
  return { now: found.filter((s) => !later(s)), ask: found.filter(later) };
}

/** LN1 (Fernando, 12 nov 2026, Los Simpson T11E2): tu doblaje existe pero ninguna que arranca ya lo trae: arriba de «Versión»,
 * «Hay latino, pero hay que pedirlo a la nube» (como el iPhone, VersionYoursAside). `groups`: { now, ask } de versionRows;
 * solo cuenta lo seguro (un «tal vez» no). null si tu idioma arranca ya o no está para pedir. */
export function yoursAside(groups, prefs = {}) {
  const want = prefs.audio === "es" && ["es-419", "es-ES"].includes(prefs.spanish) ? prefs.spanish : null;
  if (!want) return null;
  const sure = (rows) => (rows || []).find((row) => row.code === want && row.options.some((o) => o.proof !== "maybe"));
  if (sure(groups?.now)) return null;
  const row = sure(groups?.ask);
  return row ? `Hay ${row.name.toLowerCase()}, pero hay que pedirlo a la nube` : null;
}

/** Los idiomas de una versión en una línea: los seguros con su prueba y los «tal vez» resumidos (una de Crunchyroll trae
 * nueve banderas). `focus`: el idioma de la fila enfocada, que se nombra aunque sea «tal vez». */
export function languageLine(src, focus = null) {
  const langs = src?.audio_langs || [];
  const sure = langs.filter((l) => l.proof !== "maybe").map((l) => `${l.name} (${(PROOF_LABELS[l.proof] || "").toLowerCase()})`);
  const maybe = langs.filter((l) => l.proof === "maybe");
  const mine = maybe.find((l) => l.code === focus);
  const rest = maybe.length - (mine ? 1 : 0);
  const tail = mine ? `${mine.name} tal vez${rest ? `, entre ${rest} más` : ""}` : rest ? `${rest} más tal vez` : "";
  return [sure.join(" + "), tail].filter(Boolean).join(" · ");
}

/** Dónde empieza el foco: la opción de la recomendada (la primera del servidor) en la primera fila que la tenga. */
export function versionStart(rows, recommended) {
  for (let r = 0; r < rows.length; r++) {
    const c = rows[r].options.findIndex((o) => o.source === recommended);
    if (c >= 0) return { row: r, col: c };
  }
  return { row: 0, col: 0 };
}

/** ↑↓ cambian de fila (idioma) y se quedan en la misma calidad si la hay; ◀ ▶ cambian de calidad. */
export function versionStep(rows, at, action) {
  const { row, col } = at;
  if (!rows?.[row]?.options.length) return at;
  if (action === "left" || action === "right") {
    const next = col + (action === "right" ? 1 : -1);
    return next >= 0 && next < rows[row].options.length ? { row, col: next } : at;
  }
  if (action !== "up" && action !== "down") return at;
  const r = row + (action === "down" ? 1 : -1);
  if (r < 0 || r >= rows.length) return at;
  const res = rows[row].options[col]?.res;
  const same = rows[r].options.findIndex((o) => o.res === res);
  return { row: r, col: same >= 0 ? same : Math.max(0, Math.min(col, rows[r].options.length - 1)) };
}

/** Los idiomas de una fuente, con el doblaje si lo dice: «Latino + Inglés» en vez de «Español + Inglés». */
export const DUB_NAMES = { latino: "Latino", castellano: "Castellano" };
export function sourceLanguages(src) {
  const dub = DUB_NAMES[src?.dub];
  return (src?.languages || []).map((l) => (dub && l === "Español" ? dub : l));
}

export function availability(sources = [], { top = 12 } = {}) {
  const list = sources.slice(0, top);
  if (!list.length) return [];
  const best = RES_ORDER.find((r) => list.some((s) => s.resolution === r));
  const hdr = list.some((s) => s.hdr?.includes("DV")) ? "Dolby Vision" : list.some((s) => s.hdr?.length) ? "HDR" : null;
  const atmos = list.some((s) => s.audio === "Atmos") ? "Dolby Atmos" : list.some((s) => s.audio === "5.1") ? "5.1" : null;
  const languages = [...new Set(list.flatMap(sourceLanguages))].slice(0, 3);
  return [best, hdr, atmos, languages.join(", "), list.some((s) => s.cached) ? "Al instante" : null].filter(Boolean);
}
