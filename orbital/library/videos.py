"""Reglas pequeñas de películas y series que no dependen de ningún servicio: cuándo algo ya se vio, el arte de metahub
por id de IMDb y el error de «no hay a quién pedirle versiones».

Antes vivían junto al cliente de la cuenta de Stremio (stremio_api.py), que se quitó el 3 dic 2026 (Fernando: Stremio
fuera de la TV, como el iPhone en E1): lo tuyo sale de Trakt y las versiones de tu lista de complementos.
"""

from __future__ import annotations

from .models import LibraryItem

METAHUB_BACKGROUND = "https://images.metahub.space/background/medium/{id}/img"
METAHUB_POSTER = "https://images.metahub.space/poster/medium/{id}/img"

# Sin complementos que den versiones: qué hacer, en una frase (se muestra tal cual).
NO_ADDONS = "No tienes complementos prendidos · Ajustes › Fuentes y claves"

WATCHED_AT = 0.9  # películas: a partir de aquí se da por vista
# Episodios: visto solo en el último tramo (el 5 %, entre 45 s y 90 s). El 90 % de un episodio de Los Simpson (22 min) son
# los últimos 2 min 12 s, en plena escena final: el 28 de octubre uno quedó visto y salió de Seguir viendo antes de los
# créditos. En una película el 10 % sí son los créditos.
EPISODE_TAIL, EPISODE_TAIL_MIN, EPISODE_TAIL_MAX = .05, 45.0, 90.0


class SourcesError(Exception):
    """No se pudo preguntar por versiones (sin complementos, o ninguno contestó). Su texto se muestra tal cual."""


def finished(position: float, duration: float, kind: str | None) -> bool:
    """¿Con esta posición ya se da por visto? (Segundos; sin duración, no.)"""
    if not duration or duration <= 0:
        return False
    if kind == "series":
        tail = min(max(duration * EPISODE_TAIL, EPISODE_TAIL_MIN), EPISODE_TAIL_MAX)
        return position >= duration - tail
    return position >= duration * WATCHED_AT


def search_item() -> LibraryItem:
    """«Buscar» en Películas y series: abre la búsqueda de Orbital (teclado para mando, dictado y resultados vivos)."""
    return LibraryItem(id="media:search", title="Buscar", category="media", source="search", subtitle="Películas y series",
                       extra={"description": "Escribe 2 o 3 letras o díctalo: los resultados aparecen solos."})
