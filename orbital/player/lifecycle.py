"""Cuando arranca, falla o se cierra un tramo: el doblaje, los canales de Orbital, Trakt y el avance guardado."""

from __future__ import annotations

import math
import threading
import time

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
    SLOW_WINDOW,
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
    too_slow,
    track_properties,
    wrong_audio,
)
from ..scrobble import not_the_video
from ..trakt_sync import CHANNEL_DONE
from .base import SYNTHETIC_RESYNC_AFTER, _num, log
from .pip import _Pip


def _timer(seconds: float, fn) -> None:
    timer = threading.Timer(seconds, fn)
    timer.daemon = True
    timer.start()


class _Lifecycle(_Pip):
    """Arranque, fallas, Trakt y el avance."""

    def _started(self, segment: Segment) -> None:
        """Primera imagen de este archivo: avisos, subtítulos, capítulos y la barra."""
        if not segment.live:
            self._lift_curtain(segment)
            self._end_loading(target=segment)  # «Cargando…» se desvanece mientras el episodio aparece
        if self._filler(segment):
            return self._fail(segment, filler=True)
        self._measure_tone(segment.meta)  # CL-C: el color del arte, listo antes de abrir un panel
        tracks = self.mpv.get("track-list")
        tracks = tracks if isinstance(tracks, list) else []  # una respuesta rara de mpv nunca tumba al vigilante
        chapters = self.mpv.get("chapter-list")
        chapters = chapters if isinstance(chapters, list) else []
        segment.chapters = [c for c in chapters if isinstance(c, dict) and isinstance(c.get("time"), (int, float))]
        if segment.meta.get("synthetic"):
            if segment.duration and segment.start > 5 and segment.position >= segment.duration - 10:
                return self._at_end(segment)  # lo que iba al aire ya acabó (duraba menos de lo estimado): el siguiente
            return self._synthetic_started(segment, tracks)
        self._find_scares(segment)
        if segment.duration and segment.start > 5 and segment.position >= segment.duration - 30:
            # Donde ibas queda más allá del final de este archivo (otra fuente, otra edición): desde el
            # principio, en vez de saltar al final y dar la película por vista.
            self.mpv.command("seek", 0, "absolute")
            segment.position, segment.start = 0.0, 0.0
            self.toast("Esta versión es más corta · empieza desde el principio", 4)
            self._ensure_subtitles(self._subs_lang, self._fallback_subs)
            self.show_hud()
            return
        # PI-C (Fernando, 15 dic 2026): las pistas con que arranca, sin frases: el audio y los subtítulos con su bandera y, si
        # no es lo que pediste, por qué en ámbar. Se dice cuando ya quedaron puestos (el doblaje y lo de «Continuar»).
        self._tracks_for = (segment, None)  # desde ya: una razón que llegue tarde (`tracks_reason`) se guarda aquí
        reason = self._safe(self.on_tracks, segment.meta, tracks) if self.on_tracks else None
        if not (isinstance(reason, str) and reason) and wrong_audio(tracks, self._audio_lang):
            # El archivo dice ser de otro idioma (un doblaje mal etiquetado): avisa en vez de callar.
            reason = f"No hay en {(player_ui.language(self._audio_lang) or 'tu idioma').lower()}"
        self._pick_dub(segment, tracks)
        if not self._apply_sub_pick(tracks):
            self._ensure_subtitles(self._subs_lang, self._fallback_subs)
        self._say_tracks(segment, reason if isinstance(reason, str) else None)
        self.show_hud()  # al empezar: qué estás viendo y qué hace cada botón

    TRACKS_NOTICE, TRACKS_NOTICE_WARN = 4.0, 6.0  # s: las pistas al empezar; con la línea en ámbar, más
    TRACKS_WAIT = 3.0  # s: lo que se espera a los subtítulos que se están bajando antes de decir las pistas
    RESUME_NOTICE = "Sigues donde te quedaste · {left:Regresar|−10 s para regresar}"

    def _say_tracks(self, segment: Segment, reason: str | None) -> None:
        """Las pistas al empezar (PI-C) y, si sigues donde ibas, «Sigues donde te quedaste» justo después (en fila, no en
        vez de ellas). Un tráiler no dice sus pistas. Si los subtítulos se están bajando, se espera a que lleguen (hasta
        `TRACKS_WAIT`) para no decir «Sin subtítulos» de algo que está por llegar."""
        stored = self.__dict__.get("_tracks_for")
        late = stored[1] if stored and stored[0] is segment else None
        self._tracks_for = (segment, reason or late)  # la razón puede llegar tarde (`tracks_reason`): no se pierde

        def say() -> None:
            if self.segment is not segment:
                return
            self._tracks_done = segment
            told = not segment.meta.get("clip") and self._tracks_notice(segment, self._tracks_for[1])
            if segment.start > 5:
                if told:
                    self._after_tracks(segment, self.RESUME_NOTICE, 3.5)
                else:
                    self.toast(self.RESUME_NOTICE, 3.5)

        if segment.meta.get("clip") or not self._subs_pending():
            return say()

        def wait() -> None:
            until = time.monotonic() + self.TRACKS_WAIT
            while self._subs_pending() and time.monotonic() < until and self.segment is segment:
                time.sleep(.1)
            say()
        threading.Thread(target=wait, daemon=True, name="tracks-notice").start()

    def _subs_pending(self) -> bool:
        """¿Se están bajando subtítulos de este video (los que se ponen solos)? Cada bajada tiene su ficha (`_subs_job`):
        una que termina no borra a otra que sigue."""
        jobs = self.__dict__.get("_subs_jobs") or {}
        current = getattr(self, "current", None)
        return any(playback is current for playback in list(jobs.values()))

    def _tracks_coming(self) -> bool:
        """¿Las pistas al empezar de este video están por salir o a la vista? Lo que avisarían por su cuenta (que no hay
        subtítulos en tu idioma) va con ellas, en su renglón ámbar, en vez de taparlas."""
        segment = getattr(self, "segment", None)
        said = self.__dict__.get("_tracks_for")
        if segment is None or not said or said[0] is not segment or segment.meta.get("clip"):
            return False
        if self.__dict__.get("_tracks_done") is not segment:
            return True  # todavía esperan (a los subtítulos que bajan)
        shown = self.__dict__.get("_tracks_shown")
        return bool(shown and shown[0] is segment and time.monotonic() < shown[1]
                    and self.__dict__.get("_toast_serial") == shown[3])

    RESUME_PATIENCE = 10.0  # s: cuánto puede esperar «Sigues donde te quedaste» a que se vayan otros avisos

    def _after_tracks(self, segment: Segment, message: str, seconds: float) -> None:
        """Un aviso en fila detrás de las pistas: sale cuando se van. Si las pistas se alargan o otro aviso llega encima,
        espera a que ese también se vaya (hasta `RESUME_PATIENCE`): un aviso tardío no se lo come."""
        give_up = time.monotonic() + self.RESUME_PATIENCE

        def fire() -> None:
            shown = self.__dict__.get("_tracks_shown")
            if self.segment is not segment or not shown or shown[0] is not segment:
                return
            now = time.monotonic()
            busy = shown[1]
            if self.__dict__.get("_toast_serial") != shown[3]:  # otro aviso a la vista: hasta que se vaya
                reach = self.__dict__.get("_toast_reach")
                busy = max(busy, reach[1]) if reach else busy
            if busy - now > .05:
                if now < give_up:
                    _timer(busy - now, fire)
                return
            self.toast(message, seconds)
        shown = self.__dict__.get("_tracks_shown")
        _timer(max(.05, (shown[1] - time.monotonic()) if shown else 0), fire)

    def tracks_reason(self, video_id: str, reason: str) -> bool:
        """La razón ámbar llegó después de la primera imagen (`Watch.play_best`: «El latino tarda en llegar» se calcula
        mientras el video ya arrancó): se vuelve a decir con ella. False si ese video todavía no dice sus pistas (entonces
        la toma `on_tracks`)."""
        segment = self.segment
        said = self.__dict__.get("_tracks_for")
        if segment is None or segment.meta.get("video_id") != video_id or not said or said[0] is not segment:
            return False
        self._tracks_for = (segment, reason)
        if self.__dict__.get("_tracks_done") is segment and not segment.meta.get("clip"):
            self._tracks_notice(segment, reason, late=True)  # ya se dijeron: otra vez, con la razón (salvo si ya la sabías)
        return True

    def _tracks_notice(self, segment: Segment, reason: str | None = None, *, refresh: bool = False, late: bool = False) -> bool:
        """PI-C: «{audio}{flag:mx}Español latino» y «{cc}Sin subtítulos» (y «{dot}No hay latino · se puso castellano»),
        arriba a la derecha, como todo aviso (`player_ui.notice`). Al continuar donde ibas no se repite si nada cambió (el
        audio, la razón y los subtítulos que pediste: no el texto, que cambia cuando llegan los de internet).
        `refresh`: los subtítulos llegaron (o no) mientras se ve: se vuelve a pintar con lo que le queda de tiempo, solo si
        sigue a la vista. `late`: la razón llegó tarde: se dice de nuevo, completo. True si se enseñó."""
        tracks = self.mpv.get("track-list")
        tracks = tracks if isinstance(tracks, list) else []
        audio, sub = player_ui.mentions.selected(tracks, "audio"), player_ui.mentions.selected(tracks, "sub")
        if audio is None and not any(isinstance(t, dict) and t.get("type") == "audio" for t in tracks):
            return False  # sin pistas de audio (o mpv no contestó): nada que decir
        shown = self.__dict__.get("_tracks_shown")
        if refresh:
            if (not shown or shown[0] is not segment or time.monotonic() >= shown[1]
                    or self.__dict__.get("_toast_serial") != shown[3]):
                return False  # ya se fue, o otro aviso la tapó
            reason = shown[2]
        lines = [player_ui.track_line("audio", audio)]
        if sub is not None or not _Lifecycle._subs_pending(self):
            lines.append(player_ui.track_line("sub", sub))  # mientras bajan los de internet, nada de «Sin subtítulos»
        auto = getattr(self, "_sub_auto", None)
        missing = (auto.get("said") if isinstance(auto, dict) and auto.get("playback") is getattr(self, "current", None)
                   else None)
        if reason:  # un solo renglón ámbar: lo del audio manda
            named = audio is not None and player_ui.mentions.track_name("audio", audio)[1] != player_ui.mentions.UNTAGGED["audio"]
            put = player_ui.mentions.spoken(lines[0], reason) if named else ""
            lines.append("{dot}" + reason + (f" · se puso {put}" if put else ""))
        elif sub is None and missing:  # «No hay en español · hay en inglés», bajo «Sin subtítulos»
            lines.append("{dot}" + missing)
        warn = lines[-1].startswith("{dot}")
        said = "\n".join(lines)
        key = segment.meta.get("video_id") or segment.meta.get("meta_id") or segment.title
        stable = (lines[0], reason or "", str(getattr(self, "_subs_lang", "") or ""))
        memory = self.__dict__.setdefault("_tracks_said", {})
        known = memory.get(key)
        if not refresh and segment.start > 5 and known is not None:
            # Sigues donde ibas y suena lo mismo: ya lo sabes. Sin razón todavía (puede llegar tarde, `tracks_reason`), se
            # compara sin ella: si llega y es la de antes, tampoco se repite.
            if known == stable or (not reason and not late and known[0] == stable[0] and known[2] == stable[2]):
                return False
        if not refresh:
            memory[key] = stable
        if refresh and shown:
            seconds = max(.5, shown[1] - time.monotonic())
        else:
            seconds = self.TRACKS_NOTICE_WARN if warn else self.TRACKS_NOTICE
        self.toast(said, seconds)
        self._tracks_shown = (segment, time.monotonic() + seconds, reason, self.__dict__.get("_toast_serial"))
        return True

    def _find_scares(self, segment: Segment) -> None:
        """PA7-B: los sustos de la película (Where's The Jump), en su hilo (la red no toca el video); llegan a la barra la
        siguiente vez que se dibuja. Solo una película de verdad: ni series, ni canales, ni tráileres."""
        provider = self.scares_provider
        if provider is None or segment.meta.get("kind") != "movie" or segment.meta.get("clip") or segment.scares:
            return

        def find() -> None:
            found = self._safe(provider, segment.meta)
            if isinstance(found, list) and self.segment is segment:
                segment.scares = found

        threading.Thread(target=find, daemon=True, name="scares").start()

    def _pick_dub(self, segment: Segment, tracks: list) -> None:
        """Un archivo con dos pistas en español (latino y castellano, las dos «spa»): la del doblaje que quieres. mpv elige
        por idioma y no sabe cuál es cuál; el título de la pista sí lo dice. «Continuar» (el audio con que lo dejaste) va
        después y manda."""
        if self._audio_lang != "es" or self.spanish_provider is None:
            return
        variant = self._safe(self.spanish_provider, segment.meta)
        if variant not in ("es-419", "es-ES"):
            return
        pick = dub_track(tracks, "latino" if variant == "es-419" else "castellano")
        selected = next((t.get("id") for t in tracks if t.get("type") == "audio" and t.get("selected")), None)
        if isinstance(pick, int) and not isinstance(pick, bool) and pick != selected:
            self.mpv.command("set_property", "aid", pick)

    def _synthetic_tick(self, segment: Segment, now: float, paused: bool) -> None:
        """Un canal de Orbital va al aire aunque no lo veas: tras una pausa de más de un minuto, al seguir, regresa a lo
        que va a esta hora (como la tele en vivo). Y la programación aprende cuánto dura de verdad cada episodio."""
        if segment.duration and not segment.duration_told and self.on_synthetic_duration:
            segment.duration_told = True
            self._safe(self.on_synthetic_duration, segment.meta, segment.duration)
        if paused:
            segment.paused_at = segment.paused_at or now
            return
        away, segment.paused_at = (now - segment.paused_at if segment.paused_at else 0), None
        if away > SYNTHETIC_RESYNC_AFTER and self.on_synthetic_resync and not segment.next_loading:
            segment.next_loading = time.monotonic()
            self.toast(f"De vuelta al aire · {segment.title}", 4)
            self._in_background(self._synthetic_resync, segment, failed="No pude volver a lo que va al aire")

    def _synthetic_resync(self, segment: Segment) -> bool:
        """Si no se pudo volver al aire, sigue lo que ya veías y su final vuelve a pedir lo que sigue (antes quedaba
        marcado como «cargando» y, al acabar el episodio, el canal se quedaba en el último cuadro)."""
        ok = False
        try:
            ok = bool(self.on_synthetic_resync and self.on_synthetic_resync(segment.meta))
        finally:
            if not ok:
                segment.next_loading = 0.0
        return ok

    def _synthetic_started(self, segment: Segment, tracks: list) -> None:
        """Un canal de Orbital: la pista del doblaje del canal (si el archivo no la trae, otra fuente) y qué va."""
        pick = dub_track(tracks, segment.meta.get("dub") or "latino")
        if pick is False:
            log.info("%s no trae audio %s: otra fuente", segment.meta.get("detail"), segment.meta.get("dub"))
            return self._fail(segment)
        if pick is not None:
            self.mpv.command("set_property", "aid", pick)
        self.mpv.command("set_property", "sid", "no")
        self.toast(f"Al aire · {segment.meta.get('detail') or segment.title}", 4)
        self.show_hud()

    def _fail_channel(self, segment: Segment) -> None:
        """Un canal no abrió o se cortó: se marca y, si hay otro, se pasa a él (tv.py decide cuál)."""
        was_playing = segment.playing
        log.info("El canal %s %s", segment.title, "se cortó" if was_playing else "no abrió")
        retrying = bool(self.on_channel_failed and self._safe(self.on_channel_failed, segment.meta, was_playing))
        if not retrying and self.segment is segment:
            self.toast("Sin señal en este canal · {updown:para cambiar|Canal + o Canal −}", 5)
            self.show_hud()  # «Sin señal», a la vista hasta que hagas algo

    def _filler(self, segment: Segment) -> bool:
        """Lo que da imagen dura tan poco que no puede ser el título: el video de aviso de la fuente (Real-Debrid manda uno de
        ~30 s cuando aún no lo tiene). Antes se veía entero, «terminaba» y saltaba al siguiente episodio."""
        return (not segment.live and not segment.failed and not segment.meta.get("clip")
                and not_the_video(segment.meta, segment.duration))

    def _fail(self, segment: Segment, filler: bool = False) -> None:
        if segment.failed or segment.closed:
            return
        segment.failed = True
        if filler:  # la otra versión, desde donde ibas (no desde el segundo del relleno)
            log.info("%s: la fuente mandó un relleno de %d s, no el video", segment.title, segment.duration)
            segment.position = segment.start
        if segment.live:
            return self._fail_channel(segment)
        if segment.meta.get("synthetic"):
            return self._fail_synthetic(segment)
        if segment.meta.get("clip"):  # un tráiler no tiene otra versión que probar
            log.info("El tráiler de %s %s", segment.title, "se cortó" if segment.playing else "no arrancó")
            self.toast("No pude reproducir el tráiler", 4)
            timer = threading.Timer(4, lambda: self.segment is segment and self._quit())
            timer.daemon = True
            timer.start()
            return None
        log.info("La fuente de %s %s", segment.title, "se cortó" if segment.playing else "no arrancó")
        retrying = False
        if self.on_failed:
            self.toast("Esa versión no abrió · vuelves a la de antes" if segment.meta.get("back_to") is not None
                       else "Esa versión todavía no está en la nube · probando otra…" if filler
                       else "Esa versión no abrió · probando otra…", 6)
            retrying = bool(self._safe(self.on_failed, segment.meta, segment.position, True))
        if not retrying:
            self._end_loading(target=segment)
            if not self.on_failed:  # con on_failed, Orbital ya dijo por qué y qué hacer (watch.give_up_words)
                self.toast("No abrió ninguna versión · {Y:Versión} para elegir otra" if getattr(self, "versions_provider", None)
                           else "No abrió ninguna versión", 4)
            self._quit_soon(segment)

    def _quit_soon(self, segment: Segment, seconds: float = 4.0) -> None:
        """Se cierra en `seconds` si nada abrió; mientras un panel está abierto (eligiendo otra versión con Y), espera."""
        def check() -> None:
            if self.segment is not segment:
                return  # ya se eligió otra cosa
            if getattr(self, "menu", None) is not None:
                return _timer(1.0, check)
            self._quit()
        _timer(seconds, check)

    def _fail_synthetic(self, segment: Segment) -> None:
        """Un episodio de un canal de Orbital no abrió: el canal prueba otra fuente u otro episodio (en su hilo)."""
        log.info("%s: la fuente de %s %s", segment.title, segment.meta.get("detail"), "se cortó" if segment.playing else "no arrancó")
        handler = self.on_synthetic_failed

        def retry() -> None:
            if not (handler and self._safe(handler, segment.meta)) and self.segment is segment:
                self.toast(f"No pude seguir con {segment.title}", 4)
                timer = threading.Timer(4, lambda: self.segment is segment and self._quit())
                timer.daemon = True
                timer.start()

        threading.Thread(target=retry, daemon=True, name="synthetic-retry").start()

    def _scrobble(self, action: str, segment: Segment) -> None:
        """Avisa a Trakt (en su propio hilo: la red no toca el video). Nunca un canal en vivo."""
        if segment.live or segment.meta.get("synthetic") or segment.meta.get("clip") or not self.on_scrobble or not segment.duration:
            return  # un canal de Orbital tampoco (es la tele de fondo), ni un tráiler
        if action == "start":
            segment.scrobbling = True
            segment.last_checkpoint = time.monotonic()
        elif not segment.scrobbling:
            return  # pausar o parar algo que Trakt nunca supo que empezó
        elif action == "stop":
            segment.scrobbling = False
        meta = {**segment.meta, "finished": True} if segment.finished else segment.meta  # créditos o «Ver ahora»: visto
        self._safe(self.on_scrobble, action, meta, segment.position, segment.duration)

    def _channel_progress(self, segment: Segment, closing: bool) -> None:
        """V2: un episodio de un canal de Orbital no guarda en Stremio ni avisa a Trakt mientras lo ves (es la tele de fondo),
        pero lo que dejas a medias se puede retomar y lo terminado queda visto, sin mover tu orden (trakt_sync.ChannelDetours)."""
        if not self.on_channel or not segment.duration or not segment.meta.get("video_id"):
            return
        done = segment.finished or segment.position >= segment.duration * CHANNEL_DONE
        if not closing and done:
            return  # el final se dice una sola vez, al cerrar
        threading.Thread(target=self._safe, args=(self.on_channel, segment.meta, segment.position, segment.duration,
                                                   segment.watched, closing and done), daemon=True).start()

    def _save_progress(self, segment: Segment) -> None:
        segment.last_save = time.monotonic()
        if segment.meta.get("synthetic") and not segment.live:
            return self._channel_progress(segment, closing=False)
        delta = segment.watched - segment.saved_watched
        if segment.live or segment.meta.get("synthetic") or segment.meta.get("clip") or not self.on_progress \
                or not segment.duration or delta <= 0:
            return
        segment.saved_watched = segment.watched
        threading.Thread(target=self._safe, args=(self.on_progress, segment.meta, segment.position,
                                                   segment.duration, delta), daemon=True).start()

    def _close_segment(self, segment: Segment) -> None:
        """Lo que se vio de este archivo, a Stremio (al salir o al pasar al siguiente)."""
        with self._closing:  # el vigilante y play() a la vez: lo visto se guarda una sola vez
            if segment.closed:
                return
            segment.closed = True
        if segment.playing and not segment.live:  # cómo se vio: para saber, si «se trabó», si fue la red o la imagen (#12)
            self._drops_tick(segment, paused=True)  # lo último que haya (si mpv aún contesta), sin contarlo como tirón
            log.info("%s: %d min vistos, %d esperas de búfer (%.0f s), %d cuadros perdidos (%d al decodificar), %d tirones",
                     segment.title, int(segment.watched // 60), segment.waits, segment.waited, segment.drops,
                     segment.decoder_drops, segment.stutters)
        if segment.meta.get("synthetic") and not segment.live:
            return self._channel_progress(segment, closing=True)  # V2: lo de un canal, aparte
        if segment.live or segment.meta.get("clip"):
            return  # la tele en vivo y un tráiler no guardan dónde ibas ni entran en «Seguir viendo»
        self._scrobble("stop", segment)  # Trakt: lo que llevabas (≥ 80 % lo marca visto)
        if self.on_finished and segment.duration and not (segment.watched < 20 and segment.position >= segment.duration * .9):
            # (Casi nada visto y «al final»: un salto raro, no la película vista de principio a fin.)
            self._safe(self.on_finished, segment.meta, segment.duration if segment.finished else segment.position,
                       segment.duration, segment.watched - segment.saved_watched)

    def _in_background(self, fn, *args, failed: str) -> None:
        """Algo que tarda (cargar otro episodio, otra fuente) en su hilo; si falla, se avisa en pantalla."""
        def run() -> None:
            try:
                ok = fn(*args)
            except Exception:  # noqa: BLE001
                log.exception("Error en %s", getattr(fn, "__name__", fn))
                ok = False
            if ok is False:
                self.toast(failed, 4)

        threading.Thread(target=run, daemon=True, name="player-task").start()

    @staticmethod
    def _safe(fn, *args):
        try:
            return fn(*args)
        except Exception:  # noqa: BLE001
            log.exception("Error en %s", getattr(fn, "__name__", fn))
            return None

    def _buffering_state(self, paused: bool) -> None:
        waiting = bool(self.mpv.get("paused-for-cache")) and not paused
        if waiting and not self._buffering:
            self._wait_started = time.monotonic()  # una espera nueva: al terminar se anota cuánto duró (ver abajo)
        if waiting:
            percent = self.mpv.get("cache-buffering-state")
            self._buffering = True
            # CA-1 (11 dic 2026): al centro, con su anillo; si la espera se alarga, por qué y qué hacer (player_ui.buffer_ass).
            known = isinstance(percent, (int, float)) and math.isfinite(percent) and percent >= 1
            speed = self.mpv.get("cache-speed")
            mbps = speed * 8 / 1e6 if isinstance(speed, (int, float)) and math.isfinite(speed) else None
            segment = self.segment
            self._show_notice(player_ui.buffer_ass(float(percent) if known else None, time.monotonic() - self._wait_started, mbps,
                                                   switching=bool(segment and segment.slow_switched)), 2, layer=self.BUFFER)
        elif self._buffering:
            self._buffering = False
            self._overlay(self.BUFFER, None)  # solo el «Cargando…»: el aviso que estaba sigue
            self._log_wait()

    def _log_wait(self) -> None:
        """Cada «Cargando…» a media reproducción, en el registro: cuánto duró, cuánto quedaba por delante y a qué velocidad
        bajaba. Antes solo se veía en pantalla: cuando algo «se trababa», no había cómo saber por qué (#12)."""
        segment = self.segment
        lasted = time.monotonic() - getattr(self, "_wait_started", time.monotonic())
        if segment is not None:
            segment.waits += 1
            segment.waited += lasted
        speed = self.mpv.get("cache-speed")
        mbps = speed * 8 / 1e6 if isinstance(speed, (int, float)) and math.isfinite(speed) else None
        log.info("Esperó al búfer %.1f s en %s (min %s): por delante %s s, bajando a %s Mbps", lasted,
                 segment.title if segment else "?", int(segment.position // 60) if segment else "?",
                 _num(self.mpv.get("demuxer-cache-duration")), _num(mbps) if mbps is not None else "?")
        if segment is not None:
            self._maybe_too_slow(segment, mbps)

    def _maybe_too_slow(self, segment: Segment, mbps: float | None) -> None:
        """SL-1: una versión que se traba seguido se cambia sola por otra (en su hilo: buscar versiones es internet)."""
        now = time.monotonic()
        segment.slow_waits.append(now)
        handler = self.on_slow
        # La que elegiste tú no se cambia sola (como el iPhone, `playingYourPick`): ni se intenta ni se avisa.
        if segment.slow_switched or segment.live or segment.meta.get("clip") or segment.meta.get("synthetic") or handler is None \
                or segment.meta.get("source_chosen") \
                or not too_slow(segment.slow_waits, now, mbps):
            return
        segment.slow_switched = True
        log.info("%s va lenta (%d esperas en %d s, %s Mbps): pruebo otra versión", segment.title, len(segment.slow_waits),
                 int(SLOW_WINDOW), _num(mbps))
        self.toast("Esta versión va lenta · busco otra más rápida…", 5)
        self._in_background(handler, segment.meta, segment.position, failed="No encontré otra versión más rápida · {Y:Versión}")
