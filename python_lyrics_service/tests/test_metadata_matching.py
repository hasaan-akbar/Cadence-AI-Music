"""Metadata normalization and song-matching unit tests (Stage 2)."""

from __future__ import annotations

from app.providers.base_provider import ProviderCandidate
from app.schemas.lyrics import LyricsContentAccess, LyricsSource, MatchStatus, SongMetadata
from app.services.metadata_normalizer import (
    extract_title_and_featured_artists,
    normalize_song_metadata,
    normalize_text,
)
from app.services.song_matcher import SongMatcher


def _cand(
    *,
    title: str,
    artist: str,
    album: str | None = None,
    duration_seconds: float | None = None,
    isrc: str | None = None,
    provider_track_id: str = "c1",
) -> ProviderCandidate:
    return ProviderCandidate(
        provider="lrclib",
        source=LyricsSource.LRCLIB,
        provider_track_id=provider_track_id,
        title=title,
        artist=artist,
        album=album,
        duration_seconds=duration_seconds,
        isrc=isrc,
        plain_lyrics="Sample line 1\nSample line 2",
        content_access=LyricsContentAccess.FULL,
        allows_full_lyrics=True,
        allows_caching=True,
    )


def test_metadata_normalization_handles_whitespace_unicode_and_punctuation() -> None:
    assert normalize_text("  Café   Del  Mar’s — Theme!  ") == "cafe del mar s theme"

    core_title, featured = extract_title_and_featured_artists(
        "  Blinding   Lights  (feat. Rosalía & The Weeknd)  "
    )
    assert core_title == "Blinding Lights"
    assert featured == ["Rosalía", "The Weeknd"]

    # Meaningful parenthetical words that are not featured artists must be preserved.
    preserved_title, no_feat = extract_title_and_featured_artists("Bohemian Rhapsody (Remastered)")
    assert preserved_title == "Bohemian Rhapsody (Remastered)"
    assert no_feat == []


def test_normalization_preserves_original_display_metadata_and_handles_missing_fields() -> None:
    song = SongMetadata(
        track_id="t1",
        title="  Starboy   ft. Daft Punk ",
        artist=" The Weeknd ",
        isrc="us-ug1-16-00976",
    )
    normalized = normalize_song_metadata(song)

    assert normalized.original.title == "Starboy   ft. Daft Punk"
    assert normalized.query_title == "Starboy"
    assert normalized.normalized_primary_artist == "the weeknd"
    assert "daft punk" in normalized.normalized_artists
    assert normalized.isrc == "USUG11600976"
    assert normalized.has_sufficient_identification is True

    incomplete = normalize_song_metadata(
        SongMetadata(track_id="t2", title="Track 01", artist="Unknown Artist")
    )
    assert incomplete.has_sufficient_identification is False


def test_exact_case_insensitive_and_punctuation_matching() -> None:
    matcher = SongMatcher(confidence_threshold=0.72)
    req = normalize_song_metadata(
        SongMetadata(
            track_id="t1",
            title="don't stop me now!",
            artist="QUEEN",
            album="Jazz",
            duration_seconds=209.0,
        )
    )
    evaluation = matcher.evaluate(
        req,
        [
            _cand(
                title="Don’t Stop Me Now",
                artist="Queen",
                album="Jazz",
                duration_seconds=210.0,
            )
        ],
    )

    assert evaluation.selected is not None
    assert evaluation.result.status == MatchStatus.MATCHED
    assert evaluation.result.confidence >= 0.95


def test_featured_artist_variation_matches_reliably() -> None:
    matcher = SongMatcher(confidence_threshold=0.72)
    req = normalize_song_metadata(
        SongMetadata(
            track_id="t1",
            title="Starboy (feat. Daft Punk)",
            artist="The Weeknd",
            duration_seconds=230.0,
        )
    )
    evaluation = matcher.evaluate(
        req,
        [
            _cand(
                title="Starboy",
                artist="The Weeknd, Daft Punk",
                duration_seconds=230.0,
            )
        ],
    )

    assert evaluation.selected is not None
    assert evaluation.result.status == MatchStatus.MATCHED
    assert evaluation.result.confidence >= 0.90


def test_duration_matching_prefers_compatible_recording_and_rejects_mismatch() -> None:
    matcher = SongMatcher(confidence_threshold=0.72)
    req = normalize_song_metadata(
        SongMetadata(
            track_id="t1",
            title="Midnight City",
            artist="M83",
            duration_seconds=243.0,
        )
    )

    evaluation = matcher.evaluate(
        req,
        [
            _cand(
                title="Midnight City",
                artist="M83",
                duration_seconds=410.0,
                provider_track_id="long",
            ),
            _cand(
                title="Midnight City",
                artist="M83",
                duration_seconds=244.0,
                provider_track_id="exact",
            ),
        ],
    )
    assert evaluation.selected is not None
    assert evaluation.selected.provider_track_id == "exact"

    # Only a wildly mismatched duration (>35s off) should be rejected.
    rejected = matcher.evaluate(
        req,
        [_cand(title="Midnight City", artist="M83", duration_seconds=360.0)],
    )
    assert rejected.selected is None
    assert rejected.result.status == MatchStatus.REJECTED
    assert rejected.result.rejection_reason is not None


def test_isrc_match_takes_priority_over_text_similarity() -> None:
    matcher = SongMatcher(confidence_threshold=0.72)
    req = normalize_song_metadata(
        SongMetadata(
            track_id="t1",
            title="Localized Title Variant",
            artist="Artist Alias",
            isrc="USUG11904206",
        )
    )
    evaluation = matcher.evaluate(
        req,
        [
            _cand(
                title="Localized Title Variant",
                artist="Artist Alias",
                isrc="OTHER0000001",
                provider_track_id="text-only",
            ),
            _cand(
                title="Blinding Lights",
                artist="The Weeknd",
                isrc="USUG11904206",
                provider_track_id="isrc-hit",
            ),
        ],
    )

    assert evaluation.selected is not None
    assert evaluation.selected.provider_track_id == "isrc-hit"
    assert evaluation.result.available_metadata["matched_by"] == "isrc"
    assert evaluation.result.confidence >= 0.99


def test_incorrect_artist_match_is_rejected_even_with_identical_title() -> None:
    matcher = SongMatcher(confidence_threshold=0.72)
    req = normalize_song_metadata(SongMetadata(track_id="t1", title="Hello", artist="Adele"))
    evaluation = matcher.evaluate(
        req,
        [_cand(title="Hello", artist="Lionel Richie")],
    )

    assert evaluation.selected is None
    assert evaluation.result.status == MatchStatus.REJECTED
    assert "artist" in (evaluation.result.rejection_reason or "").lower()


def test_ambiguous_candidates_return_ambiguous_status() -> None:
    matcher = SongMatcher(confidence_threshold=0.72)
    req = normalize_song_metadata(SongMetadata(track_id="t1", title="Sunrise Echo", artist="Nova"))
    evaluation = matcher.evaluate(
        req,
        [
            _cand(
                title="Sunrise Echo", artist="Nova", duration_seconds=180.0, provider_track_id="a"
            ),
            _cand(
                title="Sunrise Echo", artist="Nova", duration_seconds=260.0, provider_track_id="b"
            ),
        ],
    )

    assert evaluation.selected is None
    assert evaluation.result.status == MatchStatus.AMBIGUOUS
    assert evaluation.result.rejection_reason is not None
