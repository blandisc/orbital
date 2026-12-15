/** Formatos de texto para la interfaz (puros, con pruebas en tests/web). */

/** Los meses cortos, uno solo en toda la app (Vocabulary.dayMonthShort del iPhone): «sep» y no «sept.», sin punto. */
const SHORT_MONTHS = {
  es: ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"],
  en: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"],
};

/** El mes corto de una fecha: «dic», «Dec» en inglés. */
export const shortMonth = (date, lang = "es") => SHORT_MONTHS[lang === "en" ? "en" : "es"][date.getMonth()];

/** La fecha corta de toda la app (15 dic 2026, como el iPhone: `Strings.date(.dayMonthShort)`): «7 ene», «17 dic»; en inglés
 *  «Jan 7». Con `year`, «7 ene 2027» / «Jan 7, 2027»; con `year: "other"`, solo si no es el año de `now`. Nunca
 *  `toLocaleDateString` con `month: "short"`: Chromium escribe «sept.» y «7 ene.» según el idioma. */
export function dayMonth(date, { year = false, lang = "es", now = Date.now() } = {}) {
  const d = date instanceof Date ? date : new Date(date);
  if (Number.isNaN(d.getTime())) return "";
  const english = lang === "en";
  const short = english ? `${shortMonth(d, "en")} ${d.getDate()}` : `${d.getDate()} ${shortMonth(d)}`;
  const withYear = year === "other" ? d.getFullYear() !== new Date(now).getFullYear() : !!year;
  if (!withYear) return short;
  return english ? `${short}, ${d.getFullYear()}` : `${short} ${d.getFullYear()}`;
}

/** "Jugado hace 2 h" / "Visto ayer"... `verb` cambia para multimedia. */
export function lastPlayed(ts, now = Date.now(), verb = "Jugado") {
  if (!Number.isFinite(Number(ts)) || !Number(ts)) return null; // fechas raras (texto, NaN): como si no hubiera
  ts = Number(ts);
  const s = now / 1000 - ts;
  if (s < 60) return `${verb} ahora`;
  if (s < 3600) return `${verb} hace ${Math.round(s / 60)} min`;
  if (s < 86400) return `${verb} hace ${Math.round(s / 3600)} h`;
  const days = Math.round(s / 86400);
  if (days === 1) return `${verb} ayer`;
  if (days < 30) return `${verb} hace ${days} d`; // como shortAgo: un solo formato en toda la app
  return `${verb} el ${dayMonth(new Date(ts * 1000), { year: "other", now })}`;
}

/** Versión corta para una etiqueta sobre la portada: "ahora", "15 min", "3 h", "ayer", "4 d". */
export function shortAgo(ts, now = Date.now()) {
  if (!Number.isFinite(Number(ts)) || !Number(ts)) return null; // fechas raras (texto, NaN): como si no hubiera
  ts = Number(ts);
  const s = now / 1000 - ts;
  if (s < 60) return "ahora";
  if (s < 3600) return `${Math.round(s / 60)} min`;
  if (s < 86400) return `${Math.round(s / 3600)} h`;
  const days = Math.round(s / 86400);
  if (days === 1) return "ayer";
  if (days < 30) return `${days} d`;
  return dayMonth(new Date(ts * 1000));
}

/** PT20 (Fernando, 4 nov): en una frase («Lo usaste hace 3 horas»), como el iPhone: horas y días completos; «min» se
 *  queda. Las tarjetas siguen con la corta (shortAgo: «3 h»). */
export function sentenceAgo(ts, now = Date.now()) {
  const short = shortAgo(ts, now);
  const m = /^(\d+) (h|d)$/.exec(short || "");
  if (!m) return short;
  const n = Number(m[1]);
  return m[2] === "h" ? `${n} ${n === 1 ? "hora" : "horas"}` : `${n} ${n === 1 ? "día" : "días"}`;
}

/** Un logotipo en texto: el nombre de un premio (ÓSCAR, EMMY) o un sello de origen (TRAKT), en mayúsculas como en el
 * iPhone. La única receta que pone mayúsculas a un texto entero (EX-A, 3 dic 2026: antes tres excepciones). */
export const wordmark = (text) => String(text ?? "").toLocaleUpperCase("es"); // ds-exception: logotipo en mayúsculas

export const percent = (fraction) => (fraction >= .005 ? `${Math.round(fraction * 100)} %` : null); // "0 %" no dice nada

/** Lo que dura una película o un episodio como lo dice Orbital: «169 min» (Cinemeta) → «2 h 49 min». */
export function runtime(text) {
  const minutes = /^\s*(\d+)\s*min\s*$/i.exec(String(text ?? ""));
  return minutes ? duration(Number(minutes[1]) * 60) : text || null;
}

export function duration(seconds) {
  if (!seconds || seconds < 60) return null;
  const h = Math.floor(seconds / 3600);
  const m = Math.round((seconds % 3600) / 60);
  if (!h) return `${m} min`;
  return m && h < 10 ? `${h} h ${m} min` : `${h} h`;
}

/** La hora en 12 horas, como se dice en México: «9:05 p. m.» (la misma que el reproductor y la voz: orbital/text.py). */
export const clock = (date = new Date()) =>
  `${date.getHours() % 12 || 12}:${String(date.getMinutes()).padStart(2, "0")}\u00a0${date.getHours() < 12 ? "a.\u00a0m." : "p.\u00a0m."}`; // sin partirse en dos renglones (TV-3)

/** Un momento con su hora: \u00ab14 mar 2025 \u00b7 9:30 p. m.\u00bb (sin el a\u00f1o si es este a\u00f1o). Lo que viste, una captura. */
export const dayMonthClock = (date, now = Date.now()) => `${dayMonth(date, { year: "other", now })} \u00b7 ${clock(date)}`;


const GENRES = {
  Action: "Acción", Adventure: "Aventura", Animation: "Animación", Biography: "Biografía", Comedy: "Comedia",
  Crime: "Crimen", Documentary: "Documental", Drama: "Drama", Family: "Familia", Fantasy: "Fantasía",
  History: "Historia", Horror: "Terror", Music: "Música", Musical: "Musical", Mystery: "Misterio", Romance: "Romance",
  "Sci-Fi": "Ciencia ficción", "Science Fiction": "Ciencia ficción", Sport: "Deportes", Thriller: "Suspenso",
  War: "Bélica", Western: "Western", "Reality-TV": "Reality", "Talk-Show": "Talk show", "Game-Show": "Concurso",
  News: "Noticias", Short: "Corto",
  // Los de los juegos (ScreenScraper / la tienda de Steam en inglés)
  Shooter: "Disparos", Fighting: "Pelea", Platform: "Plataformas", Platformer: "Plataformas", Puzzle: "Rompecabezas",
  Racing: "Carreras", RPG: "Rol", "Role-playing (RPG)": "Rol", "Role-Playing": "Rol", Strategy: "Estrategia",
  Simulation: "Simulación", Simulator: "Simulación", Sports: "Deportes", Casual: "Casual", Indie: "Indie",
};

/** Géneros de Cinemeta (en inglés) en español; los desconocidos se dejan igual. */
export const genres = (list = []) => list.map((g) => GENRES[g] ?? g);

/** Tamaño en disco legible: 3,7 GB · 850 MB. */
export function bytes(n) {
  if (!n || n < 1e6) return null;
  const [value, unit] = n >= 1e9 ? [n / 1e9, "GB"] : [n / 1e6, "MB"];
  return `${value.toLocaleString("es", { maximumFractionDigits: value < 10 ? 1 : 0 })} ${unit}`;
}

/** Qué decir al volver a Orbital: un video no se "juega"; una app no cuenta tiempo jugado. */
export function closedMessage({ id = "", title = "", seconds, finished = false, live = false, position = 0, duration: total = 0 }) {
  if (live) return "De vuelta de la TV en vivo"; // un canal no tiene «dónde ibas»
  const at = whereYouWere(position, total);
  if (!title) return id === "media:player" ? (finished ? "Terminaste el video" : `Guardé dónde ibas${at}`) : "De vuelta"; // nunca «undefined»
  if (id === "media:player") return finished ? `Terminaste ${title}` : `Guardé dónde ibas en ${title}${at}`;
  if (id.startsWith("media:") || id.startsWith("app:")) return `De vuelta de ${title}`;
  const played = duration(seconds);
  return played ? `De vuelta. Jugaste ${title} ${played}` : `De vuelta de ${title}`;
}

/** FI-17 (24 nov): en qué minuto quedaste, de cuánto: «: 40 min de 2 h 46» («» si no se sabe o no llegó al minuto). */
function whereYouWere(position, total) {
  const at = duration(position);
  if (!at || !total) return "";
  const h = Math.floor(total / 3600), m = Math.round((total % 3600) / 60);
  return `: ${at} de ${h ? `${h} h${m ? ` ${String(m).padStart(2, "0")}` : ""}` : `${m} min`}`;
}

/** El aviso al volver, en dos renglones (el título del juego arriba, qué pasó abajo) para el aviso con portada.
 *  Sin título (o la TV en vivo), un solo renglón: el de closedMessage. */
export function closedSummary(event) {
  const { id = "", title = "", seconds, finished = false, live = false, episode = "", next = "" } = event;
  if (live || !title) return { heading: "", message: closedMessage(event) };
  if (id === "media:player") {
    // FI-16 (24 nov): un episodio dice cuál terminaste y cuál sigue («Terminaste T2 E7 · Sigue el E8»; antes «Lo terminaste»
    // parecía la serie entera); el título va sin el episodio para no decirlo dos veces.
    const show = episode ? String(title).split(" · ")[0] : title;
    const at = whereYouWere(event.position, event.duration);
    if (finished) return { heading: show, message: episode ? `Terminaste ${episode}${next ? ` · Sigue el ${next}` : ""}` : "Lo terminaste" };
    return { heading: show, message: episode ? `Guardé dónde ibas en ${episode}${at}` : `Guardé dónde ibas${at}` };
  }
  if (id.startsWith("media:") || id.startsWith("app:")) return { heading: title, message: "De vuelta en Orbital" };
  const played = duration(seconds);
  return { heading: title, message: played ? `Jugaste ${played}` : "De vuelta en Orbital" };
}

/** Se cerró solo a los pocos segundos: qué revisar según de dónde es el juego. */
export function crashMessage({ title, kind = "emulator" }) {
  if (kind === "steam") return `${title} se cerró enseguida. Si no llegó a abrir, revisa en Steam que esté instalado y actualizado.`;
  if (kind === "geforcenow") return `${title} se cerró enseguida. Revisa tu conexión y tu sesión de GeForce NOW.`;
  return `${title} se cerró enseguida. Revisa que el juego y el emulador estén completos (ROM, firmware, claves).`;
}


/**
 * Guiones suaves (U+00AD) entre las sílabas de las palabras largas («Terroríficamente» → «Te­rro­rí­fi­ca­men­te»): en una
 * tarjeta angosta el navegador la parte con guion por donde toca, no a media sílaba («Terroríficame / nte»). Edge no
 * trae diccionario de español para `hyphens: auto`. Reglas sencillas del español: V-CV y VC-CV (sin partir bl, br, ch, ll,
 * rr…); las palabras cortas, tal cual.
 */
const VOWEL = "aeiouáéíóúü";
const PAIRS = new Set(["bl", "br", "cl", "cr", "dr", "fl", "fr", "gl", "gr", "kl", "kr", "pl", "pr", "tr", "ch", "ll", "rr"]);
export function softHyphens(text, min = 11) {
  return String(text ?? "").replace(/\p{L}+/gu, (word) => {
    if (word.length < min) return word;
    const isV = (c) => VOWEL.includes(c.toLowerCase());
    let out = "";
    for (let i = 0; i < word.length; i++) {
      out += word[i];
      const [a, b, c] = [word[i], word[i + 1], word[i + 2]];
      if (!b || !c || i < 1 || i + 3 > word.length) continue;
      if (isV(a) && !isV(b) && isV(c)) out += "­"; // V-CV: ca-sa
      else if (!isV(a) && !isV(b) && isV(c) && isV(word[i - 1]) && !PAIRS.has((a + b).toLowerCase())) out += "­"; // VC-CV: car-ta
    }
    return out;
  });
}

/**
 * R2 (11 nov 2026): la etiqueta de arriba (`Eyebrow`, en turquesa) dice el PORQUÉ («Seguir viendo», «En Mi lista», «En
 * tendencia», «Sale hoy · 19:00»), nunca un dato: el tipo («Película», «Serie»), el año, la temporada y el episodio
 * («T1 E3»), lo que queda o lo que dura van en la línea de datos. Lo que parece dato no pasa: devuelve null.
 */
const DATA_ONLY = [/^(película|serie|series|películas)\b/i, /\bT\d+\s*E\d+\b/, /^\s*(19|20)\d{2}(\s*[–-]\s*((19|20)\d{2})?)?\s*$/,
  /\bquedan\b/i, /^\s*\d+\s*(h|min)\b/i, /^Sigue:/];
export function reasonOnly(text) {
  const clean = String(text ?? "").trim();
  if (!clean) return null;
  return DATA_ONLY.some((re) => re.test(clean)) || RANK_REASON.test(clean) ? null : clean;
}

/** Un puesto en una plataforma («N.º 1 en Netflix»): ya no sale como porqué en ningún lado (P-A y TV más ligera, Fernando,
 *  30 nov 2026: el puesto lo dice su fila, el Top 10). */
export const RANK_REASON = /^N\.º\s*\d+\s*(·\s*)?en\s/i;
/** El porqué sin el puesto: «N.º 3 en Netflix» → null; lo demás, tal cual. */
export const withoutRank = (text) => (RANK_REASON.test(String(text ?? "").trim()) ? null : text);
/** El dato bajo un póster sin el tipo, cuando ya lo dice su grupo o su lista («Película · 1946» → «1946»; ronda 3, B3). */
export const withoutKind = (text) => String(text ?? "").replace(/^(Película|Serie)\s*·\s*/, "");
/** ¿Todos son del mismo tipo (solo películas o solo series)? Entonces el pie no repite «Película ·» en cada póster. */
export const oneKind = (items = []) => {
  const kinds = new Set(items.map((item) => item?.kind || item?.extra?.kind || ""));
  return kinds.size === 1 && (kinds.has("movie") || kinds.has("series"));
};

// R2-8: de qué idioma es una reseña (Letterboxd no lo dice). Cuenta palabras muy comunes de cada uno; sin las suficientes,
// null (no se adivina). Las en español van primero; las demás dicen su idioma.
const COMMON = {
  es: ["el", "la", "los", "las", "que", "de", "y", "es", "una", "un", "por", "con", "para", "pero", "muy", "más", "esta", "como", "lo", "se", "no", "me", "su"],
  en: ["the", "and", "is", "it", "of", "to", "a", "this", "that", "was", "but", "with", "for", "you", "his", "he", "i", "my", "so", "not", "be", "if"],
  pt: ["o", "os", "um", "uma", "não", "é", "muito", "mais", "isso", "esse", "você", "mas", "com", "pra"],
};
/** Cómo se llama cada plataforma (sus marcas: las de JustWatch y las de `Taste.platforms` del iPhone). */
export const PLATFORM_NAMES = { netflix: "Netflix", disney: "Disney+", hbo: "HBO Max", prime: "Prime Video", appletv: "Apple TV+",
  paramount: "Paramount+", crunchyroll: "Crunchyroll" };

export const LANGUAGE_NAMES = { es: "español", en: "inglés", pt: "portugués" };
export function textLanguage(text) {
  const words = String(text ?? "").toLowerCase().match(/[a-záéíóúñãõç]+/g) || [];
  if (words.length < 3) return null;
  const score = Object.fromEntries(Object.entries(COMMON).map(([lang, list]) => [lang, words.filter((w) => list.includes(w)).length]));
  const [best, hits] = Object.entries(score).sort((a, b) => b[1] - a[1])[0];
  return hits >= 2 && hits > (Object.values(score).sort((a, b) => b - a)[1] ?? 0) ? best : null;
}

/** IN2-A: lo que dicen los focos de la barra al señalarlos (y lo que lee el lector de pantalla): «2 controles»,
 * «1 control · batería baja», «2 controles · Jugador 2: batería baja» o «Sin controles». B13 (ronda 3, 14 dic 2026): lo de
 * cada jugador va junto («Jugador 2: batería baja, sin usar»; antes «Jugador 2 con batería baja · Jugador 2 apagado o sin
 * usar», el mismo jugador dos veces y en dos renglones disparejos); los que dicen lo mismo, juntos («Jugador 1 y 3: …»). */
export function padsLabel(players) {
  if (!players.length) return "Sin controles";
  const count = `${players.length} ${players.length === 1 ? "control" : "controles"}`;
  // «empty» se pinta rojo: se dice distinto de «low» (ámbar). CF-2 (13 dic 2026): un control que nunca mandó nada (`heard:
  // false`: un receptor USB con su control apagado) va atenuado y lo dice; «wired» no siempre es cable, y uno de Windows
  // (heard: null) no se sabe: ese no se marca.
  const notes = (p) => {
    const battery = p.battery === "empty" ? "casi sin batería" : p.battery === "low" ? "batería baja" : null;
    if (p.heard !== false) return battery;
    return battery ? `${battery}, sin usar` : "apagado o sin usar";
  };
  if (players.length === 1) return [count, notes(players[0])].filter(Boolean).join(" · ");
  const groups = new Map();
  for (const p of players) {
    const said = notes(p);
    if (said) groups.set(said, [...(groups.get(said) || []), p.player]);
  }
  return [count, ...[...groups].map(([said, who]) => `Jugador ${who.join(" y ")}: ${said}`)].join(" · ");
}
