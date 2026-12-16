/**
 * TV en vivo, los botones (F6, R3: salió de main.js sin cambiar nada de lo que hace): moverse por los canales, LT/RT
 * categorías, LB/RB secciones, A sintonizar, X volver a buscar, Y en «Tus canales» y B volver. La sección la pinta
 * `components/tv.js`; aquí, qué hace cada botón.
 */
import { api } from "../core/api.js";
import { onBar } from "../core/bar.js";
import { mainMenu, mineChannelMenu } from "../core/menus.js";
import { failure, retry } from "../core/notices.js";
import { sound } from "../core/sound.js";

export function createTvScreen({ state, ui, glyphs, inTv, barFocus = () => {}, searchDetour = () => {}, renderHints, goToSection, stepSection, openSearch, openMenu, traktLinked, resumeRunning,
  playChannel, runCommand }) {
  /** El fondo es el espacio del Inicio; lo único que cambia al enfocar es el pie (Ver / Elegir). */
  function tvFocused() {
    if (!inTv()) return;
    barFocus(onBar(ui.tv.focusId)); // BR-C: subir a la barra hace asomar LB/RB
    renderHints();
  }

  /** A: sintoniza el canal enfocado, o aplica la categoría de la píldora enfocada; en la barra de arriba (en la tele, ↑ desde
   *  las pestañas), lo mismo que en el Inicio: Buscar, Alexa o Jugadores. */
  function tvActivate(target) {
    if (!target) return;
    if (target.kind === "search") { searchDetour(); return openSearch(); } // AR-2: el camino largo
    if (target.kind === "running") return runCommand({ type: "resume" }); // PL-A: lo abierto, en la barra
    if (target.kind === "alexa") return runCommand({ type: "alexa-menu" });
    if (target.kind === "pads") return runCommand({ type: "players" });
    if (target.kind === "filter") { // una categoría: ↑↓ ya la eligen; A pasa a sus canales
      sound.play("select");
      if (!ui.tv.setCategory(target.value)) ui.tv.handle(ui.tv.into); // en la tele las pestañas van en renglón: A baja (no cambia de pestaña)
      return renderHints();
    }
    ui.tv.remember(target.channel);
    if (target.channel.id === ui.tv.playing) return resumeRunning(); // ya está al aire: se vuelve a él (no se sintoniza otra vez)
    return playChannel(target.channel, ui.tv.category);
  }

  /** X: volver a buscar la lista y revisar cuáles canales abren (el aviso de que terminó llega por SSE). */
  async function tvRefresh() {
    sound.play("select");
    ui.toast.show("Buscando canales…");
    try {
      await api.tvRefresh();
      setTimeout(() => ui.tv.load({ force: true }), 600); // ya dice «revisando cuáles abren»
    } catch (err) {
      sound.play("error");
      ui.toast.show("No pude buscar los canales", failure(retry(tvRefresh), { err }));
    }
  }

  /** Botones en TV en vivo: moverse por los canales, LT/RT categorías, LB/RB secciones, A sintonizar, X actualizar, B volver. */
  function handleTv(action, { repeat = false } = {}) {
    const moved = ui.tv.handle(action === "home" ? "back" : action, { repeat });
    if (moved === true) {
      sound.play(action === "pageleft" || action === "pageright" ? "open" : "move");
      return renderHints();
    }
    if (moved === "edge") return;
    if (moved === "exit") return goToSection("home", -1);
    switch (action) {
      case "select": return ui.tv.failed ? (sound.play("select"), ui.tv.load({ force: true })) : tvActivate(ui.tv.current); // el error: su botón enfocado
      case "alt": if (onBar(ui.tv.focusId)) return sound.play("error"); // en la barra, X no hace nada
        return ui.tv.failed ? (sound.play("select"), ui.tv.load({ force: true })) : tvRefresh(); // con el error a la vista, X es su «Reintentar»
      case "options": { // Y en uno de «Tus canales»: ver la serie o quitarlo (con Trakt); en los demás, nada
        const channel = ui.tv.current?.channel;
        const mine = channel?.categories?.includes("Tus canales") && String(channel.id).startsWith("mine:") ? channel.id.slice(5) : null;
        if (!mine) return sound.play("error");
        return openMenu(mineChannelMenu(channel.name, mine, traktLinked()));
      }
      case "prevsection": return stepSection(-1); // LB/RB: siempre la sección de al lado
      case "nextsection": return stepSection(1);
      case "search": return openSearch();
      case "menu": return openMenu(mainMenu({ running: state.running, hiddenCount: state.hidden, canExit: state.canExit, alexa: state.alexa, glyphs: glyphs() }));
      case "refresh": return tvRefresh();
    }
  }

  return { tvFocused, tvActivate, handleTv, tvRefresh };
}
