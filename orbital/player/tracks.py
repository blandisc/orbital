"""Audio y subtítulos, pausa, buscar, detener y qué se está viendo."""

from __future__ import annotations

import math
import subprocess
from pathlib import Path
from urllib.parse import quote

from .. import player_ui
from ..gamepad import (  # noqa: F401 - las pruebas los piden a player
    A_BUTTON,
    B_BUTTON,
    BACK,
    DPAD_DOWN,
    DPAD_LEFT,
    DPAD_RIGHT,
    DPAD_UP,
    GUIDE,
    LT,
    RT,
    START,
    X_BUTTON,
    Y_BUTTON,
)
from ..library import opensubtitles
from ..mpv import PIPE, Mpv  # noqa: F401 - se importan desde aquí
from ..playback import (  # noqa: F401 - el resto de Orbital y las pruebas las piden a player
    CHAPTER_SEEK,
    CREDITS,
    INTRO,
    LANGS,
    LB,
    LIVE_SETTLE,
    LIVE_STARTUP_TIMEOUT,
    LIVE_USER_AGENT,
    MOUSE_SCRIPT,
    MOUSE_SCRIPT_NAME,
    OSD_STYLE,
    RB,
    RECAP,
    SAVE_EVERY,
    SCROBBLE_SEEK,
    SKIP_VISIBLE,
    STARTUP_TIMEOUT,
    STILL_WATCHING_AFTER,
    TOUCH_BINDINGS,
    UPNEXT_AT,
    UPNEXT_COUNTDOWN,
    UPNEXT_LOOKAHEAD,
    Playback,
    PlayerRemote,
    Segment,
    base_language,
    build_command,
    build_lang_list,
    chapter_kind,
    dub_track,
    find_mpv,
    has_language,
    idle_expired,
    input_conf,
    seek_step,
    stream_url,
    subtitle_options,
    track_properties,
    wrong_audio,
)
from . import subsync
from .base import log
from .upnext import _UpNext


class _Tracks(_UpNext):
    """Audio, subtítulos, pausa, buscar y qué se ve."""

    # --- subtítulos ------------------------------------------------------------------------------
    def current_subtitle(self) -> dict | None:
        """Los subtítulos que tienes puestos ahora: {"off": True}, o idioma, nombre de la pista y, si son de un
        complemento, su dirección. Se recuerda lo último que se vio (al cerrar mpv ya no se puede preguntar)."""
        try:
            tracks = self.mpv.get("track-list")
        except Exception:  # noqa: BLE001 - mpv ya cerró
            tracks = None
        if isinstance(tracks, list) and tracks:
            chosen = next((t for t in tracks if isinstance(t, dict) and t.get("type") == "sub" and t.get("selected")), None)
            if chosen is None:
                self._last_sub = {"off": True}
            else:
                self._last_sub = {"off": False, "lang": str(chosen.get("lang") or ""), "title": str(chosen.get("title") or ""),
                                  "url": self._sub_url(chosen) if chosen.get("external") else ""}
                if self._keep_delay and abs(self.sub_delay) >= .05:  # «Este va bien» con su sincronía, para esta versión
                    segment = self.segment
                    self._last_sub |= {"delay": self.sub_delay,
                                       "delay_source": str((segment.meta if segment else {}).get("source_key") or "")}
            self._last_sub["chosen"] = bool(self._sub_chosen)  # SA-2: los pusiste tú (o los apagaste tú), o la regla
        return getattr(self, "_last_sub", None)

    def current_audio(self) -> dict | None:
        """El audio que suena ahora: {"lang", "title"} (para «Continuar» y para pasarlo al iPhone), o None."""
        try:
            tracks = self.mpv.get("track-list")
        except Exception:  # noqa: BLE001 - mpv ya cerró
            tracks = None
        if isinstance(tracks, list) and tracks:
            chosen = next((t for t in tracks if isinstance(t, dict) and t.get("type") == "audio" and t.get("selected")), None)
            self._last_audio = {"lang": str(chosen.get("lang") or ""), "title": str(chosen.get("title") or "")} if chosen else None
            if self._last_audio is not None:
                self._last_audio["chosen"] = bool(self._audio_chosen)
        return getattr(self, "_last_audio", None)

    @staticmethod
    def _same_track(tracks: list, kind: str, saved: dict, exact_only: bool = False) -> dict | None:
        """La misma pista (idioma y nombre); si en este archivo se llama distinto (otra fuente, o viene del iPhone, que las
        etiqueta de otra forma), la del mismo idioma que no sea de forzados."""
        mine = [t for t in tracks if isinstance(t, dict) and t.get("type") == kind and "id" in t]
        lang, title = str(saved.get("lang") or ""), str(saved.get("title") or "")
        exact = next((t for t in mine if str(t.get("lang") or "") == lang and str(t.get("title") or "") == title), None)
        if exact is not None or exact_only or not base_language(lang):
            return exact
        return next((t for t in mine if base_language(t.get("lang")) == base_language(lang) and not t.get("forced")
                     and "forced" not in str(t.get("title") or "").lower()), None)

    def _apply_sub_pick(self, tracks: list) -> bool:
        """«Continuar» (o lo que venía viendo el iPhone): el mismo audio y los mismos subtítulos (la misma pista:
        Latinoamérica y no España, los forzados, o los que se buscaron en tu complemento). True si los subtítulos
        quedaron puestos; si no, lo de siempre."""
        pick, self._sub_pick = getattr(self, "_sub_pick", None), None
        if not isinstance(pick, dict):
            return False
        audio = self._same_track(tracks, "audio", pick["audio"]) if isinstance(pick.get("audio"), dict) else None
        if audio is not None and not audio.get("selected"):
            self.mpv.command("set_property", "aid", audio["id"])
        if audio is not None and pick["audio"].get("chosen") is True:
            self._audio_chosen = True  # el que pusiste tú sigue siendo tuyo
        if "off" not in pick:
            return False  # solo el audio: los subtítulos, con la regla de siempre
        # SA-2: lo que decidió la regla o el motor (`chosen` falso) no vuelve como tuyo: «apagados» nunca, y con el audio en tu
        # idioma tampoco unos completos (Los Simpson en latino volvían con subtítulos en español). Lo tuyo sí. Sin la marca
        # (guardado antes, o un iPhone de antes), como siempre: como el `nil` del iPhone.
        yours = pick.get("chosen")
        if pick.get("off") and yours is False:
            return False
        picked_with = base_language((pick.get("audio") or {}).get("lang")) if isinstance(pick.get("audio"), dict) else None
        now = self.mpv.get("track-list") or tracks
        if not pick.get("off") and self._audio_needs_no_subtitles(now if isinstance(now, list) else tracks, "") \
                and (yours is False or picked_with != base_language(next((t.get("lang") for t in tracks if isinstance(t, dict)
                                                                     and t.get("type") == "audio" and t.get("selected")), None))):
            return False  # no los pusiste tú, o eran de cuando sonaba otro idioma: el audio va en el tuyo (la regla)
        self._sub_chosen = yours is True
        if pick.get("off"):
            self.mpv.command("set_property", "sid", "no")
            return True
        delay = pick.get("delay")
        segment = self.segment
        here = str((segment.meta if segment else {}).get("source_key") or "")
        if isinstance(delay, (int, float)) and not isinstance(delay, bool) and math.isfinite(delay) \
                and (not pick.get("delay_source") or pick["delay_source"] == here):
            self._set_sub_delay(float(delay))  # la sincronía que dejaste en «Probar otros», con esta misma versión
            self._keep_delay = True
        # La pista exacta; si no, los mismos de tu complemento (su dirección); si no, otros del mismo idioma.
        same = self._same_track(tracks, "sub", pick, exact_only=bool(pick.get("url")))
        if same is not None:
            self.mpv.command("set_property", "sid", same["id"])
            return True
        if pick.get("url"):
            self.add_sub(pick["url"], pick.get("title") or "Subtítulos", pick.get("lang") or "")
            return True
        self._sub_chosen = False  # no están: decide la regla
        return False

    # El idioma de la interfaz: un audio en tu idioma no lleva subtítulos (26 nov 2026: una película en español arrancaba
    # con subtítulos en inglés). Los forzados, los que traduce solo lo que se dice en otro idioma, sí se quedan.
    HOME_LANGUAGE = "es"

    def _audio_needs_no_subtitles(self, tracks: list, lang: str) -> bool:
        """¿Lo que suena está en español? SA-1 (Fernando, 11 dic 2026): español sin subtítulos; cualquier otro audio, con
        los subtítulos de tu idioma de subtítulos (inglés con inglés). Antes el inglés también contaba como «lo entiendes»
        y salía sin subtítulos."""
        audio = next((t for t in tracks if isinstance(t, dict) and t.get("type") == "audio" and t.get("selected")), None)
        return base_language((audio or {}).get("lang")) == self.HOME_LANGUAGE

    def follow_audio(self) -> None:
        """SA-1: cambiaste el audio a media película (el panel X o el iPhone): los subtítulos lo siguen. A español, se van
        los completos (quedan los forzados); a otro idioma, los de tu idioma de subtítulos (los que trae el video o, si no
        trae, los de internet)."""
        tracks = self.mpv.get("track-list") or []
        tracks = tracks if isinstance(tracks, list) else []
        chosen = next((t for t in tracks if t.get("type") == "sub" and t.get("selected")), None)
        if chosen is None and self._sub_chosen:
            return  # SA-2: los apagaste tú: cambiar el audio no los vuelve a encender (como el iPhone, 14 dic 2026)
        if self._audio_needs_no_subtitles(tracks, self._subs_lang):
            if chosen is not None and not (chosen.get("forced") or "forced" in str(chosen.get("title") or "").lower()):
                self._sub_chosen = False  # los quita la regla: lo que queda ya no es tuyo
            self._drop_full_subtitles(tracks)
            return
        codes = {c.lower() for c in build_lang_list(self._subs_lang)} if self._subs_lang else set()
        if chosen is not None and str(chosen.get("lang") or "").lower() in codes:
            return
        self._sub_chosen = False  # los pone la regla, no tú
        same = next((t for t in tracks if t.get("type") == "sub" and "id" in t and str(t.get("lang") or "").lower() in codes
                     and not (t.get("forced") or "forced" in str(t.get("title") or "").lower())), None)
        if same is not None:
            self.mpv.command("set_property", "sid", same["id"])
            return
        self._ensure_subtitles(self._subs_lang, self._fallback_subs)

    def _drop_full_subtitles(self, tracks: list) -> None:
        """Quita los subtítulos completos que mpv puso solo (por --slang); deja los forzados."""
        chosen = next((t for t in tracks if isinstance(t, dict) and t.get("type") == "sub" and t.get("selected")), None)
        if chosen is None or chosen.get("forced") or "forced" in str(chosen.get("title") or "").lower():
            return
        forced = next((t for t in tracks if isinstance(t, dict) and t.get("type") == "sub" and "id" in t
                       and (t.get("forced") or "forced" in str(t.get("title") or "").lower())
                       and base_language(t.get("lang")) == self.HOME_LANGUAGE), None)
        self.mpv.command("set_property", "sid", forced["id"] if forced else "no")

    def _ensure_subtitles(self, lang: str, fallback_subs) -> None:
        tracks = self.mpv.get("track-list") or []
        if self._audio_needs_no_subtitles(tracks if isinstance(tracks, list) else [], lang):
            self._drop_full_subtitles(tracks)
            return
        if not lang or fallback_subs is None:
            return
        codes = {c.lower() for c in build_lang_list(lang)}
        if has_language(self.mpv.get("track-list") or [], "sub", codes):
            return  # el video ya trae subtítulos en tu idioma (mpv los eligió por --slang)
        if self.subtitle_search is not None and self._meta_now().get("video_id"):
            # Fase 3 (28 nov 2026): el mejor de internet (tu copia exacta, tu versión, los más bajados) y 3 de respaldo,
            # en su hilo; si no hay en tu idioma, la TV y el iPhone lo dicen («No hay en español; hay en inglés»).
            self._subs_job(lambda: self.auto_pick_subtitles(lang))
            return
        try:
            urls = fallback_subs()
        except Exception:  # noqa: BLE001
            log.exception("No pude buscar subtítulos")
            return
        if urls:
            self.add_sub(urls[0], "Subtítulos", lang)
            log.info("Subtítulos de un addon (%d disponibles)", len(urls))

    def _sub_url(self, track: dict) -> str:
        name = str(track.get("external-filename") or "")
        return self._sub_urls.get(name, name)

    def add_sub(self, url: str, title: str, lang: str, done: str | None = None) -> None:
        """Agrega y elige un subtítulo. Uno de internet se baja aparte (en segundo plano) y mpv recibe el archivo:
        así nunca se queda sin contestar mientras lo baja. `done`: el aviso cuando ya está puesto."""
        playback = self.current

        def work() -> None:
            path = url
            if url.startswith(("http://", "https://", opensubtitles.SCHEME)):
                try:
                    path = self.fetch_subtitle(url)
                except (OSError, ValueError) as exc:
                    log.info("No pude bajar los subtítulos: %s", exc)
                    if done and self.current is playback:
                        self.toast("No pude bajar esos subtítulos", 2.5)
                    return
                self._sub_urls[path] = url
            if self.current is not playback:
                return  # mientras se bajaba se abrió otro video: ya no van
            self.mpv.command("sub-add", path, "select", title, lang)
            if done:
                self.toast(done, player_ui.TRACK_CHANGE)
            if path != url:  # de internet: se pone a tiempo solo (ST2)
                self.auto_sync(path)

        if done:
            self.background(work)
        else:  # los que se ponen solos al empezar: las pistas esperan a que lleguen (PI-C)
            self._subs_job(work)

    def _subs_job(self, work) -> None:
        """Bajar los subtítulos que se ponen solos (en su hilo), con su ficha en `_subs_jobs`. Mientras bajan, las pistas al
        empezar no dicen «Sin subtítulos» (`_subs_pending`); al terminar el último (lleguen o no) se dice lo que quedó: si
        las pistas siguen a la vista se vuelven a pintar, y si los pidió un cambio de audio, ese aviso con los dos renglones."""
        playback = self.current
        token = object()
        jobs = self.__dict__.setdefault("_subs_jobs", {})
        jobs[token] = playback

        def run() -> None:
            try:
                work()
            finally:
                jobs.pop(token, None)
                if self.current is playback and not self._subs_pending():
                    audio = self.__dict__.get("_audio_said")
                    segment = self.segment
                    if audio and audio[0] is playback:
                        self._audio_said = None
                        self._safe(lambda: self._say_audio(audio[1], audio[2]))
                    elif segment is not None:
                        self._safe(lambda: self._tracks_notice(segment, refresh=True))

        self.background(run)

    def _selected_sub(self) -> dict | None:
        tracks = self.mpv.get("track-list")
        return player_ui.mentions.selected(tracks if isinstance(tracks, list) else [], "sub")

    def _say_audio(self, track: dict | None, sub_before: dict | None) -> None:
        """El audio que se puso, como al empezar; si con él cambiaron los subtítulos (SA-1: los siguen), los dos renglones
        (PI-C). Mientras bajan los de internet, solo el audio, y al llegar (`_subs_job`) se dice otra vez con los dos."""
        lines = [player_ui.track_line("audio", track)]
        sub = self._selected_sub()
        if sub is None and self._subs_pending():
            self._audio_said = (self.current, track, sub_before)  # se dice completo cuando lleguen
        elif (sub or {}).get("id") != (sub_before or {}).get("id"):
            lines.append(player_ui.track_line("sub", sub))
        self.toast("\n".join(lines), player_ui.TRACK_CHANGE)

    def auto_sync(self, path: str, force: bool = False) -> None:
        """ST2: oye la película y, si ese subtítulo de internet va corrido, lo pone a tiempo con un aviso. Solo mientras
        siga puesto y nadie mueva la sincronía (tus ↑ ↓ en «Probar otros» mandan). RP-1 c: `force` es «Acomodar solo» (lo
        pediste tú en «Cómo se ven»): oye desde la sincronía que ya tiene y lo que encuentre lo dice el renglón."""
        playback, delay = self.current, self.sub_delay
        state = {"playback": playback, "path": path, "state": "listening", "heard": 0.0, "shift": 0.0, "force": force}
        self._autosync = state

        def mine() -> bool:  # que otro «Acomodar solo» (o el de otro subtítulo) no pise este renglón
            return self.__dict__.get("_autosync") is state

        def still() -> bool:
            here = self.mpv.get("current-tracks/sub/external-filename")
            return self.current is playback and self.sub_delay == delay and (here is None or str(here) == path) and mine()

        def apply(shift: float) -> None:
            self.sub_delay = round(delay + shift, 1)
            self.mpv.command("set_property", "sub-delay", self.sub_delay)
            state["shift"] = shift
            self.toast("{cc}Acomodados · " + player_ui.delay_label(self.sub_delay).lower(), 3.0)

        def progress(heard: float) -> None:  # la raya del renglón: se pinta de nuevo cada 5 % (no a cada vistazo)
            if int(heard * 20) != int(state["heard"] * 20) and mine():
                state["heard"] = heard
                self._refresh_look()
            state["heard"] = heard

        def report(outcome: str) -> None:
            if not mine():
                return
            if outcome == "stopped":  # cambiaste de subtítulo o moviste el tiempo: el renglón vuelve a ofrecerlo
                self._autosync = None
            else:
                state["state"] = outcome
                if force and outcome != "adjusted":  # lo pediste tú: también en palabras si no lo movió
                    self.toast("{cc}Ya iban a tiempo" if outcome == "fine" else
                               "No supe si van a tiempo · prueba con Tiempo", 3.0)
            self._refresh_look()

        self._refresh_look()
        self.background(lambda: subsync.listen_and_fix(path, self.mpv.get, self.mpv.command, still, apply,
                                                       offset=delay, progress=progress, report=report))

    def autosync_status(self) -> dict:
        """RP-1 c: en qué va «Acomodar solo» con el subtítulo puesto, para su renglón en «Cómo se ven». `state`: «off» (sin
        subtítulos), «inside» (vienen dentro del video: no hay archivo que medir), «ready», «listening», «adjusted»,
        «fine» o «unsure»; con `heard` (0–1) y `shift` (s)."""
        tracks = self.mpv.get("track-list")
        chosen = next((t for t in tracks if isinstance(t, dict) and t.get("type") == "sub" and t.get("selected")), None)             if isinstance(tracks, list) else None
        if chosen is None:
            return {"state": "off"}
        path = str(chosen.get("external-filename") or "") if chosen.get("external") else ""
        if not path or path.startswith(("http://", "https://")) or not Path(path).is_file():
            return {"state": "inside"}
        state = self.__dict__.get("_autosync")
        if state and state["playback"] is self.current and state["path"] == path:
            return {key: state[key] for key in ("state", "heard", "shift")}
        return {"state": "ready"}

    def resync(self) -> bool:
        """«Acomodar solo» (RP-1 c, como el iPhone): oye otra vez el subtítulo puesto y lo pone a tiempo. False si no se
        puede (apagados o dentro del video: el renglón dice por qué) o si ya está oyendo."""
        status = self.autosync_status()
        if status["state"] in ("off", "inside", "listening") or self.current is None or self._is_live():
            return False
        here = self.mpv.get("current-tracks/sub/external-filename")
        tracks = self.mpv.get("track-list") or []
        chosen = next((t for t in tracks if isinstance(t, dict) and t.get("type") == "sub" and t.get("selected")), {})
        self.auto_sync(str(here or chosen.get("external-filename") or ""), force=True)
        return True

    def pause(self) -> None:
        if self._is_live():
            # Home: un canal en vivo no se pausa (al volver estaría atrasado): se deja sin sonido y sigue al aire.
            self._away = True
            self._restore_sound = not bool(self._value("mute"))  # si ya lo habías silenciado tú, se queda como lo dejaste
            self.mpv.command("set_property", "mute", True)
            return
        self.mpv.command("set_property", "pause", True)

    def show_progress(self) -> None:
        if self._away:  # volviste al canal
            self._away = False
            if self._restore_sound:
                self.mpv.command("set_property", "mute", False)
                self._want.pop("mute", None)
            self._restore_sound = False
        self.show_hud()

    # --- para la voz -----------------------------------------------------------------------
    def set_pause(self, paused: bool) -> None:
        self.mpv.command("set_property", "pause", paused)
        self.show_hud()

    def seek_to(self, seconds: float) -> None:
        """A un punto exacto (voz: «desde el principio», «ve al minuto 20»; el iPhone, al soltar su barra)."""
        target = max(0.0, seconds)
        self.mpv.command("seek", target, "absolute")
        self._ask("time-pos", target)  # lo que contesta now_playing ya es el punto nuevo (ver abajo)
        self.show_hud(position=target)

    def seek(self, seconds: float) -> None:
        """Adelantar o regresar (el iPhone: ±10 s). Antes el iPhone recibía el minuto de antes del salto (la TV lo anota una
        vez por segundo) y parecía que el botón no hacía nada."""
        self.show_hud(position=self._expected_position(seconds))
        self.mpv.command("seek", seconds, "relative")

    def select_language(self, kind: str, lang: str, variant: str = "") -> bool:
        """Cambia a la pista de audio o subtítulos en ese idioma, si el video la trae. `variant` («es-419» / «es-ES»,
        «pon el audio en latino»): la pista de ese doblaje (con las dos «spa», no la primera); False si solo trae la
        del otro. Es solo para esta vez: si este video cambia de versión, la nueva sigue en ese doblaje."""
        tracks = self.mpv.get("track-list") or []
        if kind == "audio" and variant in ("es-419", "es-ES"):
            pick = dub_track(tracks, "latino" if variant == "es-419" else "castellano")
            if pick is False:
                return False
            if isinstance(pick, int) and not isinstance(pick, bool):
                sub_before = self._selected_sub()
                self.mpv.command("set_property", "aid", pick)
                self._audio_chosen = True
                segment = self.segment
                if segment is not None:
                    asked = segment.meta.get("asked")
                    asked = asked if isinstance(asked, dict) else {}
                    segment.meta["asked"] = {**asked, "audio": "es", "spanish": variant}
                picked = next((t for t in tracks if isinstance(t, dict) and t.get("id") == pick), None)
                # PI-C: el doblaje que pediste, con su nombre y su bandera («pon latino» → «Español latino»), aunque la pista
                # no lo diga en su título.
                self._say_audio({**(picked or {"type": "audio"}), "lang": variant}, sub_before)
                return True
        codes = {c.lower() for c in build_lang_list(lang)}
        track = next((t for t in tracks if t.get("type") == kind and str(t.get("lang") or "").lower() in codes), None)
        if track is None:
            return False
        sub_before = self._selected_sub()
        self.mpv.command("set_property", "aid" if kind == "audio" else "sid", track["id"])
        if kind == "audio":
            self._audio_chosen = True  # por voz también es tuyo (SA-2)
        else:
            self._sub_chosen = True
        if kind == "audio":
            self._say_audio(track, sub_before)  # PI-C: con su ícono y su bandera, como al empezar
        else:
            self.toast(player_ui.track_line(kind, track), player_ui.TRACK_CHANGE)
        return True

    def add_subtitles(self, url: str, lang: str) -> None:
        self._sub_chosen = True  # los pediste («pon subtítulos en inglés»)
        self.add_sub(url, "Subtítulos", lang, done=player_ui.track_line("sub", {"type": "sub", "lang": lang}))

    def subtitles_off(self) -> None:
        self.mpv.command("set_property", "sid", "no")
        self._sub_chosen = True  # «quita los subtítulos»: apagados a mano (SA-2)
        self.toast(player_ui.track_line("sub", None), player_ui.TRACK_CHANGE)

    def stop(self) -> None:
        current = self.current  # una sola lectura: el vigilante puede ponerlo en None a la mitad
        if current and current.process.poll() is None:
            self._user_quit = True
            self._quit()
            try:
                current.process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                current.process.kill()

    @property
    def playing(self) -> bool:
        current = self.current
        return current is not None and current.process.poll() is None

    # --- «Viendo en la TV» (el iPhone) ----------------------------------------------------------
    def now_playing(self) -> dict | None:
        """Lo que se está viendo ahora, para la tarjeta del iPhone. None si no hay nada abierto."""
        current, segment = self.current, self.segment
        if current is None or segment is None:
            return None
        meta = segment.meta
        logo = f"/api/tv/logo?id={quote(meta['channel_id'], safe='')}" if meta.get("channel_id") else None
        # El póster nunca va vacío si se sabe qué es (13 nov 2026: el iPhone pintaba la pastilla sin arte): lo descargado, lo
        # de tu carpeta, un tráiler o un Cinemeta que no contestó al abrir no traían `poster`; ahí va el de metahub.
        imdb = meta.get("meta_id") or meta.get("trailer_of")
        fallback = f"https://images.metahub.space/poster/medium/{imdb}/img" if isinstance(imdb, str) and imdb.startswith("tt") else None
        if meta.get("synthetic"):  # un canal de Orbital, para el iPhone, es tele: el canal y lo que va
            return {"kind": "tv", "live": True, "channel": current.title, "title": meta.get("detail") or current.title,
                    "number": None, "category": "Orbital 24/7", "paused": bool(self.mpv.get("pause")),
                    "muted": self._muted(), "logo": logo, "poster": meta.get("still") or meta.get("poster") or fallback,
                    "meta_id": meta.get("meta_id")}
        if segment.live:
            return {"kind": "tv", "live": True, "channel": meta.get("title") or current.title,
                    "title": meta.get("title") or current.title, "number": meta.get("number"),
                    "category": meta.get("category") or "", "paused": False,
                    "muted": self._muted(), "logo": logo}
        from ..companion import episode_numbers  # aquí: companion no se carga con el reproductor
        label = (meta.get("detail") or "").split(" · ", 1)[0]
        parts = label.split()
        episode_label = f"{parts[0]} · {parts[1]}" if len(parts) == 2 else ""
        return {"kind": meta.get("kind") or "movie", "live": False, "meta_id": meta.get("meta_id"),
                "video_id": meta.get("video_id"), "title": meta.get("title") or current.title,
                "episode_label": episode_label, "poster": meta.get("poster") or fallback,
                # El nombre del capítulo: el iPhone lo pone en grande en la actividad en vivo (Fernando, 25 nov 2026).
                "episode_title": (meta.get("detail") or "").split(" · ", 1)[1] if " · " in (meta.get("detail") or "") else "",
                **episode_numbers(meta.get("video_id") if meta.get("kind") == "series" else None),
                "position": self._reported_position(segment), "duration": segment.duration,
                "paused": bool(self._value("pause"))}

    def _reported_position(self, segment: Segment) -> float:
        """Dónde va, contando un salto recién pedido (mpv lo confirma un instante después)."""
        want = self._value("time-pos")
        return float(want) if isinstance(want, (int, float)) and not isinstance(want, bool) else segment.position
