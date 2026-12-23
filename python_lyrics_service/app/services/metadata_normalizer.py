"""Metadata normalization utilities for accurate song identification.

Preserves original metadata for display while generating clean normalized forms
for provider queries and similarity matching. Carefully avoids stripping
meaningful title words.
"""

from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass

from app.schemas.lyrics import SongMetadata

_WHITESPACE_RE = re.compile(r"\s+")
# Matches parenthetical or bracketed featuring clauses, e.g. "(feat. Artist)" or "[ft. X]".
_BRACKETED_FEAT_RE = re.compile(
    r"[\(\[\{]\s*(?:feat\.?|ft\.?|featuring|with)\s+([^\)\]\}]+)[\)\]\}]",
    flags=re.IGNORECASE,
)
# Matches trailing featuring clauses outside brackets, e.g. "Song Title feat. Artist".
_TRAILING_FEAT_RE = re.compile(
    r"\s+(?:feat\.?|ft\.?|featuring)\s+(.+)$",
    flags=re.IGNORECASE,
)
# Matches common artist separators while avoiding splitting words like "R&B".
_ARTIST_SPLIT_RE = re.compile(
    r"\s*(?:,|;|&|\bx\b|\bfeat\.?\b|\bft\.?\b|\bfeaturing\b|\bwith\b)\s*",
    flags=re.IGNORECASE,
)
# Matches non-alphanumeric punctuation (keeps Unicode letters/digits and spaces).
_PUNCTUATION_RE = re.compile(r"[^\w\s]", flags=re.UNICODE)
_UNDERSCORE_RE = re.compile(r"_+")

_UNKNOWN_PLACEHOLDERS: frozenset[str] = frozenset(
    {
        "",
        "unknown",
        "unknown artist",
        "unknown title",
        "unknown album",
        "untitled",
        "untitled track",
        "various artists",
        "n/a",
        "none",
        "null",
    }
)


def _fold_unicode(text: str) -> str:
    """Normalize Unicode compatibility forms and strip combining diacritics."""
    nfkc = unicodedata.normalize("NFKC", text)
    # Replace smart quotes/dashes with ASCII equivalents before stripping.
    nfkc = (
        nfkc.replace("\u2019", "'")
        .replace("\u2018", "'")
        .replace("\u201c", '"')
        .replace("\u201d", '"')
        .replace("\u2013", "-")
        .replace("\u2014", "-")
    )
    decomposed = unicodedata.normalize("NFKD", nfkc)
    return "".join(ch for ch in decomposed if not unicodedata.combining(ch))


def normalize_text(value: str | None) -> str:
    """Normalize free text for comparison: Unicode fold, lowercase, strip punctuation."""
    if not value:
        return ""
    folded = _fold_unicode(value).lower()
    no_punct = _PUNCTUATION_RE.sub(" ", folded)
    no_underscore = _UNDERSCORE_RE.sub(" ", no_punct)
    return _WHITESPACE_RE.sub(" ", no_underscore).strip()


def clean_display_text(value: str | None) -> str:
    """Trim and collapse repeated whitespace while preserving casing and punctuation."""
    if not value:
        return ""
    return _WHITESPACE_RE.sub(" ", unicodedata.normalize("NFKC", value)).strip()


def is_meaningful_metadata(value: str | None) -> bool:
    """Return True if a metadata value is non-empty and not an 'Unknown' placeholder."""
    normalized = normalize_text(value)
    return bool(normalized) and normalized not in _UNKNOWN_PLACEHOLDERS


def extract_title_and_featured_artists(raw_title: str) -> tuple[str, list[str]]:
    """Extract featured artists from a title without removing meaningful title words.

    Examples:
        "Blinding Lights (feat. Rosalía)" -> ("Blinding Lights", ["Rosalía"])
        "Starboy ft. Daft Punk"           -> ("Starboy", ["Daft Punk"])
        "Bohemian Rhapsody (Remastered)"  -> ("Bohemian Rhapsody (Remastered)", [])
    """
    cleaned = clean_display_text(raw_title)
    featured: list[str] = []

    def _collect_bracketed(match: re.Match[str]) -> str:
        raw_feat = match.group(1).strip()
        if raw_feat:
            featured.extend(
                part.strip() for part in _ARTIST_SPLIT_RE.split(raw_feat) if part.strip()
            )
        return " "

    without_bracketed = _BRACKETED_FEAT_RE.sub(_collect_bracketed, cleaned)
    trailing_match = _TRAILING_FEAT_RE.search(without_bracketed)
    if trailing_match:
        raw_feat = trailing_match.group(1).strip()
        if raw_feat:
            featured.extend(
                part.strip() for part in _ARTIST_SPLIT_RE.split(raw_feat) if part.strip()
            )
        without_bracketed = without_bracketed[: trailing_match.start()]

    core_title = _WHITESPACE_RE.sub(" ", without_bracketed).strip(" -")
    return (core_title or cleaned), featured


def split_artists(
    raw_artist: str, extra_featured: list[str] | None = None
) -> tuple[str, list[str]]:
    """Split an artist string into ``(primary_artist, all_normalized_artists)``."""
    cleaned = clean_display_text(raw_artist)
    parts = [part.strip() for part in _ARTIST_SPLIT_RE.split(cleaned) if part.strip()]
    if extra_featured:
        parts.extend(extra_featured)

    normalized_all: list[str] = []
    seen: set[str] = set()
    for part in parts:
        norm = normalize_text(part)
        if norm and norm not in seen:
            seen.add(norm)
            normalized_all.append(norm)

    primary = normalized_all[0] if normalized_all else ""
    return primary, normalized_all


@dataclass(frozen=True, slots=True)
class NormalizedSongMetadata:
    """Normalized representation used for provider queries and candidate matching."""

    original: SongMetadata
    query_title: str
    query_artist: str
    query_album: str | None
    normalized_title: str
    normalized_primary_artist: str
    normalized_artists: tuple[str, ...]
    normalized_album: str | None
    duration_seconds: float | None
    release_year: int | None
    isrc: str | None
    source_id: str | None
    source_provider: str | None
    language: str | None

    @property
    def has_sufficient_identification(self) -> bool:
        """Require either a reliable exact identifier or both meaningful title and artist."""
        if self.isrc:
            return True
        return is_meaningful_metadata(self.normalized_title) and is_meaningful_metadata(
            self.normalized_primary_artist
        )

    @property
    def cache_key(self) -> str:
        """Build a stable lookup identity from normalized metadata and ISRC."""
        if self.isrc:
            return f"isrc:{self.isrc}"
        duration_bucket = (
            str(round(self.duration_seconds / 2.0) * 2)
            if self.duration_seconds is not None
            else "none"
        )
        return (
            f"meta:{self.normalized_title}|{self.normalized_primary_artist}|"
            f"{self.normalized_album or ''}|{duration_bucket}"
        )


def normalize_song_metadata(song: SongMetadata) -> NormalizedSongMetadata:
    """Produce normalized query and matching fields while preserving ``song``."""
    raw_title = song.title or _extract_audio_meta_str(song.audio_metadata, "title")
    raw_artist = song.artist or _extract_audio_meta_str(song.audio_metadata, "artist")
    raw_album = song.album or _extract_audio_meta_str(song.audio_metadata, "album")

    core_title, title_featured = extract_title_and_featured_artists(raw_title)
    primary_artist, all_artists = split_artists(raw_artist, extra_featured=title_featured)

    # Use album_artist as a fallback artist if primary artist is missing.
    if not primary_artist and song.album_artist:
        primary_artist, all_artists = split_artists(
            song.album_artist,
            extra_featured=title_featured,
        )

    clean_artist_query = clean_display_text(raw_artist)
    if not clean_artist_query and song.album_artist:
        clean_artist_query = clean_display_text(song.album_artist)
    # For provider queries, prefer the primary artist segment when featured artists are embedded.
    artist_segments = [p.strip() for p in _ARTIST_SPLIT_RE.split(clean_artist_query) if p.strip()]
    query_artist = artist_segments[0] if artist_segments else clean_artist_query

    normalized_album = normalize_text(raw_album) or None

    return NormalizedSongMetadata(
        original=song,
        query_title=core_title,
        query_artist=query_artist,
        query_album=clean_display_text(raw_album) or None,
        normalized_title=normalize_text(core_title),
        normalized_primary_artist=primary_artist,
        normalized_artists=tuple(all_artists),
        normalized_album=normalized_album,
        duration_seconds=song.duration_seconds,
        release_year=song.release_year,
        isrc=song.isrc,
        source_id=clean_display_text(song.source_id) or None,
        source_provider=normalize_text(song.source_provider) or None,
        language=song.language,
    )


def _extract_audio_meta_str(
    audio_metadata: dict[str, str | int | float | bool | None] | None,
    key: str,
) -> str:
    if not audio_metadata:
        return ""
    value = audio_metadata.get(key)
    return str(value).strip() if isinstance(value, str) else ""
