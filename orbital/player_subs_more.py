"""Buscar más subtítulos: la lista completa para el iPhone, «Este no quedó», «Ajustar tiempo» y el mejor al empezar.

Fernando, 28 nov 2026 (fases 1, 2 y 3), desde el control del iPhone: «sale solamente un subtítulo, estás buscando más y no
descarga más y no encuentras más». Antes el iPhone solo veía las pistas que mpv ya tenía cargadas.

- `subtitle_choices()`: los del video y los de internet (la API de OpenSubtitles si hay clave, y los complementos), en el
  orden de siempre (tu copia exacta, tu misma versión, los más bajados) y sin esconder ninguno: los de sordos, los
  forzados, los que no quedaron y los de otros idiomas van con `more` («Más opciones» en el iPhone). Buscar no gasta
  cuota: solo se baja el que eliges.
- `apply_subtitle_choice(id)`: lo baja (ahí sí gasta cuota), lo pone en mpv y lo recuerda.
- `reject_subtitle()`: «Este no quedó»: lo anota para este título y pone el siguiente.
- `nudge_subtitle_delay(±0,5)`: «Ajustar tiempo» (`sub-delay` de mpv), recordado con los subtítulos de este título.
- `auto_pick_subtitles(lang)`: al empezar, el mejor de tu idioma y 3 de respaldo; si no hay en tu idioma, lo dice: «No hay
  en español; hay en inglés» (en la TV y en la API).
"""

from __future__ import annotations

import hashlib
import logging

from . import player_ui
from .library import subtitles as subtitle_lib
from .playback import base_language
from .player_subs import SubtitleTrial

log = logging.getLogger(__name__)

FALLBACKS = 3  # de respaldo al empezar (fase 3)
DELAY_LIMIT = 30.0  # s: «Ajustar tiempo» no pasa de aquí (como el iPhone)


def candidate_id(url: str) -> str:
    """El id estable de un subtítulo de internet (su dirección puede llevar llaves: no se manda tal cual)."""
    return "u:" + hashlib.sha1(url.encode("utf-8")).hexdigest()[:12]


def missing_notice(langs: list[str], lang: str, offline: bool, *, player: bool = False) -> str:
    """«No hay en español; hay en inglés»: lo que dice la API (el iPhone lo muestra tal cual) si no hay subtítulos en tu
    idioma. `player`: el aviso del reproductor, con el patrón de todos sus avisos («No hay en español · hay en inglés»,
    «Sin internet · solo los del video»)."""
    name = (player_ui.language(lang) or lang).lower()
    others = [c for c in dict.fromkeys(langs) if c and c != lang]
    if others:
        first = "en" if "en" in others else others[0]
        return f"No hay en {name}{' · ' if player else '; '}hay en {(player_ui.language(first) or first).lower()}"
    if offline:
        return "Sin internet · solo los del video" if player else "Sin internet: solo los subtítulos del video"
    return f"No encontré subtítulos en {name}"


class SubtitleChoices(SubtitleTrial):
    """Se mezcla en PlayerScreen/OrbitalPlayer (como SubtitleTrial)."""

    bad_subtitles = None  # (meta) -> [dirección o «t:idioma:nombre»]: los que dijiste «Este no quedó» en este título
    on_bad_subtitle = None  # (meta, clave): recordarlo
    _sub_search: dict | None = None  # {"playback", "options", "offline"}: lo buscado de este video (una vez)
    _sub_auto: dict | None = None  # {"playback", "fallbacks": [url], "notice": str | None}: lo que se eligió solo al empezar
    _bad_here: dict | None = None  # {"playback", "keys": set}: también sin título (un video de tu carpeta)

    def _meta_now(self) -> dict:
        segment = getattr(self, "segment", None)
        return (getattr(segment, "meta", None) if segment is not None else None) or getattr(self.current, "meta", None) or {}

    def _wanted_language(self) -> str:
        wanted = self._subs_lang if self._subs_lang not in ("", "forced") else ""
        return base_language(wanted) or getattr(self, "HOME_LANGUAGE", "es")

    # --- buscar (una vez por video) ---------------------------------------------------------------------------------
    def _internet_options(self, refresh: bool = False) -> tuple[list[dict], bool]:
        """Los de internet de todos los idiomas y si no hubo internet. Se busca una vez por video (bajar es lo que gasta)."""
        playback = self.current
        cached = self._sub_search
        if cached is not None and cached["playback"] is playback and not refresh:
            return cached["options"], cached["offline"]
        options: list[dict] = []
        offline = False
        try:
            if self.subtitle_search is not None:
                found = self.subtitle_search(self._meta_now(), getattr(self.segment, "url", None))
                offline = found is None
                options = found or []
            elif self._fallback_subs is not None:  # sin buscador (pruebas, tu carpeta): los de tu complemento
                lang = self._wanted_language()
                options = [{"url": u, "lang": lang, "release": None, "downloads": None}
                           for u in dict.fromkeys(self._fallback_subs() or []) if isinstance(u, str)]
        except Exception:  # noqa: BLE001 - sin internet o el complemento no contestó
            log.info("No pude buscar subtítulos", exc_info=True)
            options, offline = [], True
        options = [o for o in options if isinstance(o, dict) and isinstance(o.get("url"), str)]
        if self.current is playback:
            self._sub_search = {"playback": playback, "options": options, "offline": offline}
        return options, offline

    def _bad_keys(self) -> set[str]:
        here = self._bad_here
        keys = set(here["keys"]) if here is not None and here["playback"] is self.current else set()
        if self.bad_subtitles is not None:
            saved = self._safe(self.bad_subtitles, self._meta_now())
            keys |= {k for k in saved or [] if isinstance(k, str)}
        return keys

    @staticmethod
    def _track_key(track: dict) -> str:
        return f"t:{base_language(track.get('lang')) or ''}:{track.get('title') or ''}"

    # --- la lista -----------------------------------------------------------------------------------------------------
    def _choices(self, refresh: bool = False) -> tuple[list[dict], dict]:
        """(candidatos para el iPhone, lo de cada id para ponerlo: {"track"} o {"url", "lang", "key"})."""
        lang = self._wanted_language()
        options, offline = self._internet_options(refresh)
        bad = self._bad_keys()
        tracks = self._sub_tracks()
        selected = next((t for t in tracks if t.get("selected")), None)
        selected_url = self._sub_url(selected) if selected is not None and selected.get("external") else ""
        urls = {o["url"] for o in options}
        out: list[dict] = []
        how: dict[str, dict] = {}
        for t, label in zip(tracks, player_ui.track_labels(tracks), strict=True):
            if t.get("external") and self._sub_url(t) in urls:
                continue  # uno de internet ya bajado: sale con los de internet (con su copia y sus descargas)
            code = base_language(t.get("lang")) or None
            kind, key = player_ui.sub_kind(t), self._track_key(t)
            ident = f"t:{t['id']}"
            how[ident] = {"track": t["id"], "lang": code or "", "key": key}
            out.append({"id": ident, "origin": "video", "lang": code, "language": player_ui.language(code) or None,
                        "label": label, "release": None, "exact": False, "badge": "", "downloads": None, "source": None,
                        "sdh": kind == "sdh", "forced": kind == "forced", "selected": bool(t.get("selected")),
                        "bad": key in bad, "more": code != lang or kind != "normal" or key in bad})
        for o in subtitle_lib.ranked_all(options, lang, self._release_wanted(), bad):
            ident = candidate_id(o["url"])
            if ident in how:
                continue
            code = subtitle_lib.language(o.get("lang"))
            sdh, forced = subtitle_lib.kinds(o)
            exact = bool(o.get("exact"))
            how[ident] = {"url": o["url"], "lang": code or o.get("lang") or "", "key": o["url"]}
            out.append({"id": ident, "origin": "internet", "lang": code, "language": player_ui.language(code) or None,
                        "label": player_ui.language(code) or "Otro idioma", "release": o.get("release"), "exact": exact,
                        "badge": subtitle_lib.EXACT if exact else subtitle_lib.badge(o["match"]),
                        "downloads": o.get("downloads"), "source": o.get("source"), "sdh": sdh, "forced": forced,
                        "selected": bool(selected_url) and o["url"] == selected_url, "bad": o["url"] in bad,
                        "more": bool(o["more"])})
        # Los del video primero dentro de cada grupo (como «Probar otros»): tu idioma, luego «Más opciones».
        out.sort(key=lambda c: c["more"])
        return out, how

    def subtitle_choices(self, refresh: bool = False) -> dict:
        """Buscar más subtítulos (GET /api/companion/subtitles): todo lo que hay para lo que ves."""
        if self.current is None or self._is_live():
            raise ValueError("No hay un video abierto")
        lang = self._wanted_language()
        candidates, _ = self._choices(refresh)
        offline = bool(self._sub_search and self._sub_search["playback"] is self.current and self._sub_search["offline"])
        main = [c for c in candidates if not c["more"]]
        notice = None if main else missing_notice([c["lang"] for c in candidates if c["lang"] and not c["bad"]], lang, offline)
        auto = self._sub_auto if self._sub_auto is not None and self._sub_auto["playback"] is self.current else None
        selected = next((c["id"] for c in candidates if c["selected"]), "no")
        return {"language": lang, "language_name": player_ui.language(lang) or lang, "offline": offline, "notice": notice,
                "selected": selected, "delay": self.sub_delay, "delay_label": player_ui.delay_label(self.sub_delay),
                "fallbacks": [candidate_id(u) for u in (auto or {}).get("fallbacks", [])],
                "candidates": candidates}

    # --- poner uno --------------------------------------------------------------------------------------------------
    def _put_choice(self, ident: str, how: dict, label: str) -> None:
        """Lo pone en mpv. Uno de internet se baja aquí (solo este: es lo que gasta tu cuota de OpenSubtitles)."""
        if "track" in how:
            self.mpv.command("set_property", "sid", how["track"])
        else:
            loaded = next((t["id"] for t in self._sub_tracks() if t.get("external") and self._sub_url(t) == how["url"]), None)
            if loaded is not None:
                self.mpv.command("set_property", "sid", loaded)
            else:
                try:
                    path = self.fetch_subtitle(how["url"])
                except (OSError, ValueError) as exc:
                    log.info("No pude bajar el subtítulo: %s", exc)
                    raise ValueError("No pude bajar ese subtítulo (¿sin internet?)") from exc
                self._sub_urls[path] = how["url"]
                self.mpv.command("sub-add", path, "select", label, how["lang"])
                self.auto_sync(path)
        if abs(self.sub_delay) >= .05:
            self._set_sub_delay(0.0)  # la sincronía era del subtítulo de antes
        self._sub_chosen = True  # del iPhone o «Este no quedó»: los elegiste tú
        self._remember_subtitle(how.get("lang") or "")

    def _remember_subtitle(self, lang: str) -> None:
        meta = self._meta_now()
        self._keep_delay = True
        if lang and self.on_language:
            self._safe(self.on_language, meta, "subtitles", lang)
        if self.on_sub_kept:
            self._safe(self.on_sub_kept, meta)

    def apply_subtitle_choice(self, ident: str) -> dict:
        """Del iPhone: pone ese subtítulo («no»: sin subtítulos)."""
        if self.current is None or self._is_live():
            raise ValueError("No hay un video abierto")
        if ident == "no":
            self.mpv.command("set_property", "sid", "no")
            self._sub_chosen = True  # apagados a mano (SA-2)
            self._remember_subtitle("")
            self.toast(player_ui.track_line("sub", None), player_ui.TRACK_CHANGE)
            return self.subtitle_choices()
        candidates, how = self._choices()
        chosen = next((c for c in candidates if c["id"] == ident), None)
        if chosen is None:
            raise ValueError("Ese subtítulo ya no está")
        self._put_choice(ident, how[ident], chosen["label"])
        line = player_ui.track_line("sub", {"type": "sub", "lang": chosen.get("lang"), "title": chosen.get("language") or ""})
        self.toast(f"{line} · {chosen['badge']}" if chosen["badge"] else line, player_ui.TRACK_CHANGE)
        return self.subtitle_choices()

    def reject_subtitle(self) -> dict:
        """«Este no quedó»: se recuerda para este título (no vuelve a salir primero) y se pone el siguiente."""
        if self.current is None or self._is_live():
            raise ValueError("No hay un video abierto")
        candidates, how = self._choices()
        here = next((c for c in candidates if c["selected"]), None)
        if here is None:
            raise ValueError("No hay subtítulos puestos")
        key = how[here["id"]]["key"]
        if self._bad_here is None or self._bad_here["playback"] is not self.current:
            self._bad_here = {"playback": self.current, "keys": set()}
        self._bad_here["keys"].add(key)
        if self.on_bad_subtitle is not None:
            self._safe(self.on_bad_subtitle, self._meta_now(), key)
        candidates, how = self._choices()
        auto = self._sub_auto if self._sub_auto is not None and self._sub_auto["playback"] is self.current else None
        order = [candidate_id(u) for u in (auto or {}).get("fallbacks", [])] + [c["id"] for c in candidates if not c["more"]]
        good = {c["id"]: c for c in candidates if not c["more"] and not c["bad"]}
        following = next((good[i] for i in order if i in good and i != here["id"]), None)
        if following is None:
            listing = self.subtitle_choices()
            self.toast("No hay más en " + listing["language_name"].lower(), 3)
            return {**listing, "message": "No hay más en " + listing["language_name"].lower()}
        self._put_choice(following["id"], how[following["id"]], following["label"])
        self.toast("Este no quedó · el siguiente", 2.5)
        return self.subtitle_choices()

    def reject_from_panel(self) -> None:
        """«Este no quedó» desde el panel de la TV (en su hilo): el motivo, si no se pudo, en pantalla."""
        try:
            self.reject_subtitle()
        except ValueError as exc:
            self.toast(str(exc), 3)

    # --- Ajustar tiempo -----------------------------------------------------------------------------------------------
    def nudge_subtitle_delay(self, delta: float) -> dict:
        """«Ajustar tiempo»: ±0,5 s (0: a tiempo). Se recuerda con los subtítulos de este título."""
        if self.current is None or self._is_live():
            raise ValueError("No hay un video abierto")
        value = 0.0 if not delta else max(-DELAY_LIMIT, min(DELAY_LIMIT, self.sub_delay + float(delta)))
        self._set_sub_delay(value)
        self._remember_subtitle("")
        self._refresh_look()
        self.toast("{cc}" + player_ui.delay_label(self.sub_delay), 2)  # «{cc}0,5 s antes», «{cc}A tiempo»
        return {"delay": self.sub_delay, "delay_label": player_ui.delay_label(self.sub_delay)}

    # --- el mejor al empezar (fase 3) ---------------------------------------------------------------------------------
    def auto_pick_subtitles(self, lang: str) -> None:
        """El video no trae subtítulos en tu idioma: el mejor de internet (tu copia exacta, tu versión, los más bajados) y
        3 de respaldo (si uno no baja, el siguiente). Si no hay en tu idioma, lo dice. Corre en su hilo (es internet)."""
        playback = self.current
        lang = base_language(lang) or self._wanted_language()
        options, offline = self._internet_options()
        if self.current is not playback:
            return
        best, fallbacks = subtitle_lib.auto_pick(options, lang, self._release_wanted(), self._bad_keys(), FALLBACKS)
        if best is None:
            found = [c for c in (subtitle_lib.language(o.get("lang")) for o in options) if c]
            notice = missing_notice(found, lang, offline)
            said = missing_notice(found, lang, offline, player=True) if options else None  # sin nada configurado, nada
            self._sub_auto = {"playback": playback, "fallbacks": [], "notice": notice, "said": said}
            coming = getattr(self, "_tracks_coming", None)
            if said and not (callable(coming) and coming()):  # con las pistas al empezar, va en su renglón ámbar (PI-C)
                self.toast(said, 5)
            return
        self._sub_auto = {"playback": playback, "fallbacks": [o["url"] for o in fallbacks], "notice": None, "said": None}
        for option in [best, *fallbacks]:
            try:
                path = self.fetch_subtitle(option["url"])
            except (OSError, ValueError) as exc:
                log.info("No pude bajar el subtítulo (sigue el de respaldo): %s", exc)
                continue
            if self.current is not playback:
                return
            self._sub_urls[path] = option["url"]
            self.mpv.command("sub-add", path, "select", "Subtítulos", option["lang"])
            self.auto_sync(path)
            log.info("Subtítulos de internet: el mejor de %d (%s)", len(options), option.get("release") or "sin copia")
            return

    def subtitle_notice(self) -> str | None:
        auto = self._sub_auto
        return auto["notice"] if auto is not None and auto["playback"] is self.current else None
