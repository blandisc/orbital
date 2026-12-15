import assert from "node:assert/strict";
import test from "node:test";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { dayMonth, dayMonthClock, duration, lastPlayed, sentenceAgo, shortAgo, shortMonth, softHyphens } from "../../orbital/web/js/core/format.js";

const NOW = 1_800_000_000_000;
const ago = (seconds) => NOW / 1000 - seconds;

test("lastPlayed en lenguaje natural", () => {
  assert.equal(lastPlayed(null, NOW), null);
  assert.equal(lastPlayed(ago(30), NOW), "Jugado ahora");
  assert.equal(lastPlayed(ago(25 * 60), NOW), "Jugado hace 25 min");
  assert.equal(lastPlayed(ago(2 * 3600), NOW), "Jugado hace 2 h");
  assert.equal(lastPlayed(ago(26 * 3600), NOW), "Jugado ayer");
  assert.equal(lastPlayed(ago(5 * 86400), NOW), "Jugado hace 5 d"); // el mismo formato que shortAgo
});

test("duration", () => {
  assert.equal(duration(0), null);
  assert.equal(duration(45), null);
  assert.equal(duration(25 * 60), "25 min");
  assert.equal(duration(3600 + 20 * 60), "1 h 20 min");
  assert.equal(duration(14 * 3600 + 5 * 60), "14 h");
});

test("verbo para multimedia y porcentaje", async () => {
  const { percent } = await import("../../orbital/web/js/core/format.js");
  assert.equal(lastPlayed(ago(2 * 3600), NOW, "Visto"), "Visto hace 2 h");
  assert.equal(percent(1 / 3), "33 %");
  assert.equal(percent(0), null);
  assert.equal(percent(.001), null); // abrir y cerrar no es "0 % visto"
});

test("shortAgo para la etiqueta de Jugado recientemente", () => {
  const now = Date.UTC(2026, 9, 9, 12);
  const ago = (s) => now / 1000 - s;
  assert.equal(shortAgo(null, now), null);
  assert.equal(shortAgo(ago(30), now), "ahora");
  assert.equal(shortAgo(ago(15 * 60), now), "15 min");
  assert.equal(shortAgo(ago(3 * 3600), now), "3 h");
  assert.equal(shortAgo(ago(26 * 3600), now), "ayer");
  assert.equal(shortAgo(ago(4 * 86400), now), "4 d");
});

test("géneros de Cinemeta en español", async () => {
  const { genres } = await import("../../orbital/web/js/core/format.js");
  assert.deepEqual(genres(["Sci-Fi", "Thriller", "Raro"]), ["Ciencia ficción", "Suspenso", "Raro"]);
  assert.deepEqual(genres(), []);
});

test("bytes: tamaño en disco legible", async () => {
  const { bytes } = await import("../../orbital/web/js/core/format.js");
  assert.equal(bytes(3_696_370_087), "3,7 GB");
  assert.equal(bytes(93_500_000_000), "94 GB");
  assert.equal(bytes(850_000_000), "850 MB");
  assert.equal(bytes(0), null);
});

test("al volver: un video no se juega", async () => {
  const { closedMessage } = await import("../../orbital/web/js/core/format.js");
  assert.equal(closedMessage({ id: "media:player", title: "The Simpsons · T8 E23", seconds: 900 }), "Guardé dónde ibas en The Simpsons · T8 E23");
  assert.equal(closedMessage({ id: "app:x", seconds: 0 }), "De vuelta"); // sin título: nunca «De vuelta de undefined»
  assert.equal(closedMessage({ id: "media:player", title: "Interstellar", finished: true }), "Terminaste Interstellar");
  assert.equal(closedMessage({ id: "media:player", title: "Azteca 7", live: true }), "De vuelta de la TV en vivo"); // la tele no guarda dónde ibas
  assert.equal(closedMessage({ id: "app:youtube", title: "YouTube", seconds: 900 }), "De vuelta de YouTube");
  assert.equal(closedMessage({ id: "steam:1", title: "Hades", seconds: 1800 }), "De vuelta. Jugaste Hades 30 min");
  const { closedSummary } = await import("../../orbital/web/js/core/format.js");
  // El aviso con portada: el título en su renglón y qué pasó abajo.
  assert.deepEqual(closedSummary({ id: "steam:1", title: "Hades", seconds: 1800 }), { heading: "Hades", message: "Jugaste 30 min" });
  assert.deepEqual(closedSummary({ id: "media:player", title: "Interstellar", finished: true }), { heading: "Interstellar", message: "Lo terminaste" });
  assert.deepEqual(closedSummary({ id: "app:youtube", title: "YouTube" }), { heading: "YouTube", message: "De vuelta en Orbital" });
  assert.deepEqual(closedSummary({ id: "media:player", title: "Azteca 7", live: true }), { heading: "", message: "De vuelta de la TV en vivo" });
  // FI-16/17 (24 nov): cuál episodio terminaste y cuál sigue; en qué minuto quedaste y de cuánto.
  assert.deepEqual(closedSummary({ id: "media:player", title: "Severance · T2 E7", finished: true, episode: "T2 E7", next: "E8" }),
    { heading: "Severance", message: "Terminaste T2 E7 · Sigue el E8" });
  assert.deepEqual(closedSummary({ id: "media:player", title: "Severance · T2 E10", finished: true, episode: "T2 E10" }),
    { heading: "Severance", message: "Terminaste T2 E10" }); // el último: no hay «Sigue»
  assert.deepEqual(closedSummary({ id: "media:player", title: "Oppenheimer", position: 2400, duration: 9960 }),
    { heading: "Oppenheimer", message: "Guardé dónde ibas: 40 min de 2 h 46" });
  assert.deepEqual(closedSummary({ id: "media:player", title: "Severance · T2 E7", position: 1500, duration: 3120, episode: "T2 E7" }),
    { heading: "Severance", message: "Guardé dónde ibas en T2 E7: 25 min de 52 min" });
  assert.deepEqual(closedSummary({ id: "media:player", title: "Oppenheimer", position: 20, duration: 9960 }),
    { heading: "Oppenheimer", message: "Guardé dónde ibas" }); // menos de un minuto: no hay minuto que decir
});

test("si un juego se cierra enseguida, el aviso dice qué revisar según de dónde es", async () => {
  const { crashMessage } = await import("../../orbital/web/js/core/format.js");
  assert.match(crashMessage({ title: "Be My Horde", kind: "steam" }), /Steam/);
  assert.doesNotMatch(crashMessage({ title: "Be My Horde", kind: "steam" }), /ROM/);
  assert.match(crashMessage({ title: "Zelda", kind: "emulator" }), /ROM, firmware/);
  assert.match(crashMessage({ title: "Fortnite", kind: "geforcenow" }), /GeForce NOW/);
});

test("la hora va en 12 horas, como se dice en México", async () => {
  const { clock } = await import("../../orbital/web/js/core/format.js");
  assert.equal(clock(new Date(2026, 9, 16, 21, 5)), "9:05\u00a0p.\u00a0m."); // espacios que no se parten (TV-3)
  assert.equal(clock(new Date(2026, 9, 16, 0, 30)), "12:30\u00a0a.\u00a0m.");
  assert.equal(clock(new Date(2026, 9, 16, 12, 0)), "12:00\u00a0p.\u00a0m.");
});

test("lo que dura un video: «169 min» de Cinemeta se dice «2 h 49 min»", async () => {
  const { runtime } = await import("../../orbital/web/js/core/format.js");
  assert.equal(runtime("169 min"), "2 h 49 min");
  assert.equal(runtime("45 min"), "45 min");
  assert.equal(runtime("2h 10min"), "2h 10min"); // otro formato: se deja como viene
  assert.equal(runtime(""), null);
});

test("¿Qué vemos? dice cuánto dura: «42 min por episodio», no «2520 por episodio»", async () => {
  // runtime() espera el texto de Cinemeta («42 min»); con segundos devolvía el número tal cual (visto en la tele).
  const { pickFacts } = await import("../../orbital/web/js/components/decide.js");
  // BL-15 (25 nov 2026): sin el porqué, que ya va en la etiqueta de arriba («En tendencia» salía dos veces).
  assert.equal(pickFacts({ kind: "series", minutes: 42, why: "Porque viste Fargo" }), "42 min por episodio");
  assert.equal(pickFacts({ kind: "movie", minutes: 107, imdb_rating: "7.1" }), "1 h 47 min · IMDb 7.1");
  assert.equal(pickFacts({ kind: "series" }), "Serie");
  assert.equal(pickFacts({ kind: "series", minutes: 42, episode: "T2 E5" }), "42 min por episodio", "la serie completa, sin el episodio en que vas");
});

test("¿Qué vemos? no dice que caben si no caben", async () => {
  const { decideLead } = await import("../../orbital/web/js/components/decide.js");
  const fit = { fits: true }, long = { fits: false };
  assert.equal(decideLead([fit, fit, fit], "media hora"), "Tres de tus sugerencias que caben en media hora.");
  assert.equal(decideLead([long, long, long], "media hora"), "Nada de lo tuyo cabe en media hora: estas son las más cortas.");
  assert.equal(decideLead([fit, long, long], "media hora"), "Una cabe en media hora; las otras, las más cortas.");
  assert.equal(decideLead([fit, fit, long], "una hora"), "Dos caben en una hora; la otra es la más corta.");
  assert.equal(decideLead([{}, {}], "media hora"), "Dos de tus sugerencias que caben en media hora."); // un Orbital sin «fits»
  assert.equal(decideLead([], "media hora"), "Nada de lo tuyo cabe en media hora."); // DT-A: elegiste el tiempo y nada cabe
});

test("guiones suaves: las palabras largas se parten por sílaba (una tarjeta angosta de Explorar), las cortas no", () => {
  const show = (text) => softHyphens(text).replace(/\u00AD/g, "-");
  assert.equal(show("Scary Movie: Terroríficamente incorrecta"), "Scary Movie: Terro-rí-fi-ca-men-te incorrecta");
  assert.equal(show("Extraordinario"), "Extraor-di-na-rio");
  assert.equal(show("Chernobyl"), "Chernobyl");
  assert.equal(softHyphens(""), "");
});

test("la batería: sin el cargador siempre se ve; cargando, solo debajo de 95 % (Fernando, 3 nov)", async () => {
  const { batteryHidden } = await import("../../orbital/web/js/components/status-bar.js");
  assert.equal(batteryHidden(100, false), false); // desconectada y llena: se ve
  assert.equal(batteryHidden(40, false), false);
  assert.equal(batteryHidden(94, true), false); // cargando y debajo de 95: se ve
  assert.equal(batteryHidden(95, true), true); // cargando y casi llena: no dice nada
  assert.equal(batteryHidden(100, true), true);
});

test("PT20 (4 nov): en una frase, horas y días completos; «min» se queda", () => {
  const now = 1_800_000_000_000;
  const ago = (s) => now / 1000 - s;
  assert.equal(sentenceAgo(ago(3 * 3600), now), "3 horas");
  assert.equal(sentenceAgo(ago(3600), now), "1 hora");
  assert.equal(sentenceAgo(ago(4 * 86400), now), "4 días");
  assert.equal(sentenceAgo(ago(15 * 60), now), "15 min");
  assert.equal(sentenceAgo(ago(26 * 3600), now), "ayer");
});

test("R2-8: el idioma de una reseña se reconoce por sus palabras comunes; sin bastantes, no se adivina", async () => {
  const { textLanguage } = await import("../../orbital/web/js/core/format.js");
  assert.equal(textLanguage("my favourite part is how he doesn't give an absolute shit about his son"), "en");
  assert.equal(textLanguage("Una de las mejores películas que he visto, pero el final es muy largo"), "es");
  assert.equal(textLanguage("Oh. My. God."), null);
  assert.equal(textLanguage(""), null);
});

test("Decide: con «Cualquier duración» no promete que caben", async () => {
  const { decideLead } = await import("../../orbital/web/js/components/decide.js");
  assert.equal(decideLead([{}, {}, {}], ""), "Tres de tus sugerencias para hoy.");
});

test("Decide por mí suma «Qué tan buena» como el iPhone (3 dic 2026): con cualquiera de ellas ya no es el trío del día", async () => {
  const { hasFilters, filtersSummary } = await import("../../orbital/web/js/components/decide.js");
  const base = { time: "any", mood: "", kind: "", rating: "", sources: "imdb,trakt", letterboxd: "", fame: "", awards: "" };
  assert.equal(hasFilters(base), false);
  assert.equal(hasFilters({ ...base, sources: "tmdb" }), false, "«según» sola no filtra");
  // Las palabras de DecideWords.activeSummary del iPhone: «7+», «3,5★ Letterboxd», «Joyas ocultas», «Premios».
  for (const [key, value, text] of [["rating", "7", "7+"], ["letterboxd", "3.5", "3,5★ Letterboxd"], ["fame", "gems", "Joyas ocultas"],
    ["awards", "oscar,palm", "Premios"]]) {
    assert.equal(hasFilters({ ...base, [key]: value }), true, key);
    assert.deepEqual(filtersSummary({ ...base, [key]: value }), { count: 1, text });
  }
});

test("Decide por mí, como el iPhone (Fernando, 3 dic 2026): varios premios a la vez y la calificación según IMDb, Trakt o TMDB, al menos una", async () => {
  const { toggle, warmFor } = await import("../../orbital/web/js/components/decide.js");
  const awards = { id: "awards", multi: true, options: [["oscar"], ["emmy"], ["palm"]] };
  assert.equal(toggle(awards, { awards: "" }, "palm"), "palm");
  assert.equal(toggle(awards, { awards: "palm" }, "oscar"), "oscar,palm", "en el orden de las opciones");
  assert.equal(toggle(awards, { awards: "oscar,palm" }, "oscar"), "palm");
  assert.equal(toggle(awards, { awards: "palm" }, "palm"), "", "los premios sí se pueden quitar todos");
  const sources = { id: "sources", multi: true, atLeastOne: true, options: [["imdb"], ["trakt"], ["tmdb"]] };
  assert.equal(toggle(sources, { sources: "imdb,trakt" }, "tmdb"), "imdb,trakt,tmdb");
  assert.equal(toggle(sources, { sources: "trakt" }, "trakt"), "trakt", "«Con que cumpla una basta»: al menos una");
  assert.deepEqual(warmFor({ letterboxd: "4", sources: "imdb,trakt" }), { letterboxd: true, tmdb: false, imdb: false });
  assert.deepEqual(warmFor({ rating: "7", sources: "trakt,tmdb" }), { letterboxd: false, tmdb: true, imdb: false });
  assert.deepEqual(warmFor({ fame: "gems", sources: "imdb,trakt" }), { letterboxd: false, tmdb: true, imdb: false });
});

test("RT-B: Decide recuerda el tiempo elegido el resto del día; al siguiente, el de siempre", async () => {
  const { rememberedTime } = await import("../../orbital/web/js/components/decide.js");
  const now = new Date(2026, 11, 7, 22, 30);
  assert.equal(rememberedTime({ time: "short", day: "2026-12-07" }, now), "short");
  assert.equal(rememberedTime({ time: "any", day: "2026-12-07" }, now), "any"); // «Cualquier duración» elegida también cuenta
  assert.equal(rememberedTime({ time: "short", day: "2026-12-06" }, now), "any"); // otro día: el de siempre
  assert.equal(rememberedTime({ time: "raro", day: "2026-12-07" }, now), "any");
  assert.equal(rememberedTime(null, now), "any");
});

// Un solo formato de día y mes (coordinador, 15 dic 2026: «17 dic» y «7.ene» en la misma fila; registro de paridad): «7 ene»,
// «17 dic», «Jan 7», sin punto, como el iPhone (Vocabulary.dayMonthShort).
test("dayMonth: «7 ene», «17 dic», «7 sep» (no «sept.»), «Jan 7»; el año solo si se pide", () => {
  assert.equal(dayMonth(new Date(2027, 0, 7)), "7 ene");
  assert.equal(dayMonth(new Date(2026, 11, 17)), "17 dic");
  assert.equal(dayMonth(new Date(2026, 8, 7)), "7 sep");
  assert.equal(dayMonth(new Date(2027, 0, 7), { lang: "en" }), "Jan 7");
  assert.equal(dayMonth(new Date(2027, 0, 7), { year: true }), "7 ene 2027");
  assert.equal(dayMonth(new Date(2027, 0, 7), { year: true, lang: "en" }), "Jan 7, 2027");
  const now = new Date(2026, 11, 15).getTime();
  assert.equal(dayMonth(new Date(2026, 0, 7), { year: "other", now }), "7 ene");
  assert.equal(dayMonth(new Date(2029, 11, 31), { year: "other", now }), "31 dic 2029");
  assert.equal(shortMonth(new Date(2026, 8, 1)), "sep");
  assert.equal(dayMonth(new Date("x")), "");
  assert.match(dayMonthClock(new Date(2025, 2, 14, 21, 30), now), /^14 mar 2025 · 9:30 p\. m\.$/);
  assert.match(shortAgo(NOW / 1000 - 90 * 86400, NOW), /^\d{1,2} (ene|feb|mar|abr|may|jun|jul|ago|sep|oct|nov|dic)$/);
  assert.doesNotMatch(lastPlayed(NOW / 1000 - 90 * 86400, NOW), /\//, "«Jugado el 3/9/2026» ya no: «Jugado el 3 sep»");
});

test("Un solo formato de día y mes: ninguna pantalla escribe su fecha corta a mano (todas pasan por dayMonth)", () => {
  const web = fileURLToPath(new URL("../../orbital/web/js/", import.meta.url));
  const files = readdirSync(web, { recursive: true }).filter((f) => f.endsWith(".js") && !f.endsWith("format.js"));
  const offenders = [];
  for (const file of files) {
    const text = readFileSync(join(web, file), "utf8");
    text.split("\n").forEach((line, i) => {
      // `month: "short"` y `dateStyle` dejan a Chromium decidir («sept.», «7 ene.»); un arreglo de meses cortos es otra copia.
      if (/month:\s*"short"|dateStyle|\["ene",\s*"feb"/.test(line)) offenders.push(`${file}:${i + 1} ${line.trim().slice(0, 90)}`);
    });
  }
  assert.deepEqual(offenders, [], `Usa dayMonth / dayMonthClock / shortMonth de core/format.js:\n${offenders.join("\n")}`);
});
