"""Weighted song-to-candidate matching engine for lyrics identification.

Prefers exact identifiers (ISRC, provider track ID) over text similarity,
requires both title and artist agreement, incorporates album and duration
compatibility, and rejects low-confidence or ambiguous matches.
"""

from __future__ import annotations

from dataclasses import dataclass
from difflib import SequenceMatcher

from app.providers.base_provider import ProviderCandidate
from app.schemas.lyrics import LyricsMatchResult, MatchStatus
from app.services.metadata_normalizer import (
    NormalizedSongMetadata,
    extract_title_and_featured_artists,
    normalize_text,
    split_artists,
)

# Minimum independent similarity thresholds to prevent title-only false positives.
_MIN_TITLE_SCORE = 0.65
_MIN_ARTIST_SCORE = 0.60
# If top two distinct candidates are within this margin, treat as ambiguous.
_AMBIGUITY_MARGIN = 0.04


@dataclass(frozen=True, slots=True)
class ScoredCandidate:
    """A provider candidate paired with its computed match confidence and details."""

    candidate: ProviderCandidate
    confidence: float
    title_score: float
    artist_score: float
    album_score: float | None
    duration_score: float | None
    matched_by: str


@dataclass(frozen=True, slots=True)
class MatchEvaluation:
    """Outcome of evaluating all provider candidates against a normalized request."""

    selected: ProviderCandidate | None
    result: LyricsMatchResult


def _token_and_sequence_similarity(left: str, right: str) -> float:
    """Blend SequenceMatcher ratio with token Jaccard similarity."""
    if not left or not right:
        return 0.0
    if left == right:
        return 1.0

    seq_ratio = SequenceMatcher(None, left, right).ratio()
    left_tokens = set(left.split())
    right_tokens = set(right.split())
    union = left_tokens | right_tokens
    jaccard = len(left_tokens & right_tokens) / len(union) if union else 0.0
    return round((0.65 * seq_ratio) + (0.35 * jaccard), 4)


def _artist_similarity(
    request: NormalizedSongMetadata,
    candidate_primary: str,
    candidate_all: tuple[str, ...],
) -> float:
    """Compare primary and featured artists safely."""
    if not request.normalized_primary_artist or not candidate_primary:
        return 0.0
    if request.normalized_primary_artist == candidate_primary:
        return 1.0

    best = _token_and_sequence_similarity(request.normalized_primary_artist, candidate_primary)

    # Check if the request's primary artist matches any artist listed on the candidate
    # (or vice-versa for featured artist ordering differences).
    req_set = set(request.normalized_artists)
    cand_set = set(candidate_all)
    if req_set and cand_set:
        if request.normalized_primary_artist in cand_set:
            best = max(best, 0.90)
        elif candidate_primary in req_set:
            best = max(best, 0.88)
        else:
            overlap = len(req_set & cand_set) / len(req_set | cand_set)
            best = max(best, round(overlap, 4))

    return round(best, 4)


def _duration_compatibility(
    request_duration: float | None,
    candidate_duration: float | None,
) -> float | None:
    """Return a 0..1 duration compatibility score when both durations are known."""
    if request_duration is None or candidate_duration is None:
        return None
    if request_duration <= 0 or candidate_duration <= 0:
        return None
    diff = abs(request_duration - candidate_duration)
    if diff <= 2.0:
        return 1.0
    if diff <= 5.0:
        return 0.90
    if diff <= 10.0:
        return 0.72
    if diff <= 20.0:
        return 0.45
    if diff <= 35.0:
        return 0.20
    return 0.0


def score_candidate(
    request: NormalizedSongMetadata,
    candidate: ProviderCandidate,
) -> ScoredCandidate:
    """Compute a weighted match confidence score in ``[0.0, 1.0]``."""
    cand_core_title, cand_featured = extract_title_and_featured_artists(candidate.title)
    cand_norm_title = normalize_text(cand_core_title)
    cand_primary_artist, cand_all_artists = split_artists(
        candidate.artist,
        extra_featured=cand_featured,
    )
    cand_norm_album = normalize_text(candidate.album) or None

    title_score = _token_and_sequence_similarity(request.normalized_title, cand_norm_title)
    artist_score = _artist_similarity(request, cand_primary_artist, tuple(cand_all_artists))
    album_score = (
        _token_and_sequence_similarity(request.normalized_album, cand_norm_album)
        if request.normalized_album and cand_norm_album
        else None
    )
    duration_score = _duration_compatibility(request.duration_seconds, candidate.duration_seconds)

    # 1. Exact ISRC match takes precedence over text similarity.
    if request.isrc and candidate.isrc and request.isrc == candidate.isrc.upper():
        return ScoredCandidate(
            candidate=candidate,
            confidence=1.0,
            title_score=max(title_score, 0.95),
            artist_score=max(artist_score, 0.95),
            album_score=album_score,
            duration_score=duration_score,
            matched_by="isrc",
        )

    # 2. Exact provider track ID match when source provider agrees.
    if (
        request.source_id
        and request.source_provider
        and candidate.provider_track_id
        and request.source_provider == normalize_text(candidate.provider)
        and request.source_id == candidate.provider_track_id
    ):
        return ScoredCandidate(
            candidate=candidate,
            confidence=0.98,
            title_score=max(title_score, 0.95),
            artist_score=max(artist_score, 0.95),
            album_score=album_score,
            duration_score=duration_score,
            matched_by="provider_id",
        )

    # 3. Weighted metadata similarity: title (0.45) + artist (0.35) + optional album/duration.
    weighted_sum = (0.45 * title_score) + (0.35 * artist_score)
    total_weight = 0.80

    if album_score is not None:
        weighted_sum += 0.10 * album_score
        total_weight += 0.10

    if duration_score is not None:
        weighted_sum += 0.10 * duration_score
        total_weight += 0.10

    confidence = weighted_sum / total_weight

    # Guardrail: severe duration mismatch (>35s) indicates a different version/song.
    if duration_score is not None and duration_score == 0.0:
        confidence = min(confidence, 0.55)

    # Guardrail: never match on title alone when artist disagrees, or vice-versa.
    if title_score < _MIN_TITLE_SCORE or artist_score < _MIN_ARTIST_SCORE:
        confidence = min(confidence, 0.55)

    return ScoredCandidate(
        candidate=candidate,
        confidence=round(min(max(confidence, 0.0), 1.0), 4),
        title_score=title_score,
        artist_score=artist_score,
        album_score=album_score,
        duration_score=duration_score,
        matched_by="metadata",
    )


class SongMatcher:
    """Selects the best reliable candidate or returns an explicit rejection reason."""

    def __init__(self, *, confidence_threshold: float = 0.72) -> None:
        self._threshold = confidence_threshold

    def evaluate(
        self,
        request: NormalizedSongMetadata,
        candidates: list[ProviderCandidate],
    ) -> MatchEvaluation:
        if not candidates:
            return MatchEvaluation(
                selected=None,
                result=LyricsMatchResult(
                    status=MatchStatus.NO_CANDIDATES,
                    confidence=0.0,
                    rejection_reason="No candidate tracks were returned by the lyrics provider.",
                ),
            )

        id_priority = {"isrc": 2, "provider_id": 1, "metadata": 0}
        scored = [score_candidate(request, cand) for cand in candidates]
        scored.sort(
            key=lambda item: (
                id_priority.get(item.matched_by, 0),
                item.confidence,
                1 if item.candidate.has_lyrics_content else 0,
                1 if item.candidate.synced_lyrics else 0,
            ),
            reverse=True,
        )

        best = scored[0]
        if best.confidence < self._threshold:
            reason = self._build_rejection_reason(best)
            return MatchEvaluation(
                selected=None,
                result=self._to_match_result(best, status=MatchStatus.REJECTED, reason=reason),
            )

        # Check for ambiguity among distinct songs/artists above threshold.
        if len(scored) > 1 and best.matched_by == "metadata":
            runner_up = scored[1]
            if (
                runner_up.confidence >= self._threshold
                and (best.confidence - runner_up.confidence) <= _AMBIGUITY_MARGIN
                and self._are_distinct_recordings(best.candidate, runner_up.candidate)
            ):
                return MatchEvaluation(
                    selected=None,
                    result=self._to_match_result(
                        best,
                        status=MatchStatus.AMBIGUOUS,
                        reason=(
                            "Multiple distinct provider candidates matched with nearly "
                            "identical confidence; refusing to guess."
                        ),
                    ),
                )

        return MatchEvaluation(
            selected=best.candidate,
            result=self._to_match_result(best, status=MatchStatus.MATCHED, reason=None),
        )

    @staticmethod
    def _are_distinct_recordings(first: ProviderCandidate, second: ProviderCandidate) -> bool:
        first_title = normalize_text(first.title)
        second_title = normalize_text(second.title)
        first_artist = normalize_text(first.artist)
        second_artist = normalize_text(second.artist)
        if first_title != second_title or first_artist != second_artist:
            return True
        return bool(
            first.duration_seconds is not None
            and second.duration_seconds is not None
            and abs(first.duration_seconds - second.duration_seconds) > 10.0
        )

    def _build_rejection_reason(self, best: ScoredCandidate) -> str:
        if best.artist_score < _MIN_ARTIST_SCORE:
            return (
                f"Best candidate artist '{best.candidate.artist}' did not sufficiently match "
                f"the requested artist (artist_score={best.artist_score:.2f})."
            )
        if best.title_score < _MIN_TITLE_SCORE:
            return (
                f"Best candidate title '{best.candidate.title}' did not sufficiently match "
                f"the requested title (title_score={best.title_score:.2f})."
            )
        if best.duration_score is not None and best.duration_score == 0.0:
            return (
                "Candidate track duration differs significantly from the requested track duration."
            )
        return (
            f"Best match confidence ({best.confidence:.2f}) is below the required threshold "
            f"({self._threshold:.2f})."
        )

    @staticmethod
    def _to_match_result(
        scored: ScoredCandidate,
        *,
        status: MatchStatus,
        reason: str | None,
    ) -> LyricsMatchResult:
        cand = scored.candidate
        return LyricsMatchResult(
            matched_title=cand.title,
            matched_artist=cand.artist,
            matched_album=cand.album,
            provider=cand.provider,
            provider_track_id=cand.provider_track_id,
            confidence=scored.confidence,
            status=status,
            duration_seconds=cand.duration_seconds,
            isrc=cand.isrc,
            available_metadata={
                "matched_by": scored.matched_by,
                "title_score": scored.title_score,
                "artist_score": scored.artist_score,
                "album_score": scored.album_score,
                "duration_score": scored.duration_score,
                "has_plain_lyrics": bool(cand.plain_lyrics),
                "has_synced_lyrics": bool(cand.synced_lyrics),
                "is_instrumental": cand.is_instrumental,
            },
            rejection_reason=reason,
        )
