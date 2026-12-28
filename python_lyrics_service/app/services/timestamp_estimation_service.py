"""Stage 10.6 — Estimated Lyrics Synchronization Timestamps Engine.

Computes honest, validated line-level synchronization timestamps for translated
lyrics by projecting reliable timestamps from the corresponding original
synchronized lyrics (1-to-1 section and line mapping).

Key guarantees:
- Never invents precise timing when the original lyrics lack usable timestamps.
- Never mutates the original sections or translated lyric text.
- Validates against negative, inverted, or out-of-order timestamps.
- Clearly marks derived timing as ``estimated_from_original`` rather than
  claiming exact or verified synchronization.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from enum import StrEnum

from app.schemas.generation import GeneratedLyricsLine, GeneratedLyricsSection


class TimingStatus(StrEnum):
    """Synchronization timing status for a lyrics variant."""

    ESTIMATED_FROM_ORIGINAL = "estimated_from_original"
    UNAVAILABLE = "unavailable"


class TimestampProvenance(StrEnum):
    """Provenance of timestamps attached to a lyrics variant or line."""

    ORIGINAL = "original"
    ESTIMATED_FROM_ORIGINAL = "estimated_from_original"
    UNAVAILABLE = "unavailable"


@dataclass(frozen=True, slots=True)
class TimestampEstimationResult:
    """Validated outcome of Stage 10.6 timestamp estimation."""

    sections: list[GeneratedLyricsSection]
    is_synchronized: bool
    timing_status: TimingStatus
    timestamp_provenance: TimestampProvenance
    timed_line_count: int
    total_line_count: int
    warnings: list[str] = field(default_factory=list)


class LyricsTimestampEstimationService:
    """Projects reliable original lyric timestamps onto 1-to-1 translated lines."""

    def estimate_for_translation(
        self,
        *,
        source_sections: list[GeneratedLyricsSection],
        translated_sections: list[GeneratedLyricsSection],
    ) -> TimestampEstimationResult:
        """Estimate timestamps for ``translated_sections`` from ``source_sections``.

        Preserves any valid timestamps already present on translated lines
        without overwriting them, and falls back cleanly to ``unavailable``
        when source timing is absent, incomplete, or invalid.
        """
        total_lines = sum(len(sec.lines) for sec in translated_sections)
        if not translated_sections or total_lines == 0:
            return TimestampEstimationResult(
                sections=translated_sections,
                is_synchronized=False,
                timing_status=TimingStatus.UNAVAILABLE,
                timestamp_provenance=TimestampProvenance.UNAVAILABLE,
                timed_line_count=0,
                total_line_count=0,
            )

        if len(source_sections) != len(translated_sections):
            return self._unavailable(
                translated_sections=translated_sections,
                total_lines=total_lines,
                warnings=[
                    "Section count mismatch prevented timestamp alignment with original lyrics."
                ],
            )

        for src_sec, tgt_sec in zip(source_sections, translated_sections, strict=True):
            if len(src_sec.lines) != len(tgt_sec.lines):
                return self._unavailable(
                    translated_sections=translated_sections,
                    total_lines=total_lines,
                    warnings=[
                        "Line count mismatch prevented timestamp alignment with original lyrics."
                    ],
                )

        # Extract flat timeline from source sections and validate ordering/bounds.
        flat_source_lines: list[GeneratedLyricsLine] = [
            line for sec in source_sections for line in sec.lines
        ]
        validation_warnings: list[str] = []
        valid_source_timings: list[tuple[int, int] | None] = []
        last_valid_start: int = -1
        has_any_usable_timing = False
        has_ordering_error = False

        for idx, src_line in enumerate(flat_source_lines):
            start = src_line.start_time_ms
            end = src_line.end_time_ms

            if start is None and end is None:
                valid_source_timings.append(None)
                continue

            resolved_start = start if start is not None else 0
            resolved_end = end if end is not None else 0

            if resolved_start < 0 or resolved_end < 0:
                validation_warnings.append(
                    f"Ignored negative source timestamp at line index {idx}."
                )
                valid_source_timings.append(None)
                continue

            if resolved_end > 0 and resolved_end < resolved_start:
                validation_warnings.append(
                    f"Ignored inverted source timestamp range at line index {idx}."
                )
                valid_source_timings.append(None)
                continue

            # Ignore untimed placeholder (0, 0) unless it is the very first line
            # and subsequent lines carry real timestamps.
            if resolved_start == 0 and resolved_end == 0:
                valid_source_timings.append(None)
                continue

            if last_valid_start >= 0 and resolved_start < last_valid_start:
                has_ordering_error = True
                validation_warnings.append(
                    f"Out-of-order source timestamp detected at line index {idx}."
                )
                valid_source_timings.append(None)
                continue

            last_valid_start = resolved_start
            has_any_usable_timing = True
            valid_source_timings.append((resolved_start, resolved_end))

        if not has_any_usable_timing or has_ordering_error:
            return self._unavailable(
                translated_sections=translated_sections,
                total_lines=total_lines,
                warnings=validation_warnings,
            )

        # Fill missing end_time_ms safely from the next timed line's start_time_ms.
        resolved_timings: list[tuple[int, int] | None] = list(valid_source_timings)
        for idx, entry in enumerate(resolved_timings):
            if entry is None:
                continue
            start_ms, end_ms = entry
            if end_ms == 0:
                next_start = self._find_next_start_ms(resolved_timings, idx + 1)
                if next_start is not None and next_start > start_ms:
                    resolved_timings[idx] = (start_ms, next_start)

        # Project validated timestamps onto translated lines without mutating text.
        mapped_sections: list[GeneratedLyricsSection] = []
        flat_cursor = 0
        timed_count = 0

        for tgt_sec in translated_sections:
            mapped_lines: list[GeneratedLyricsLine] = []
            for tgt_line in tgt_sec.lines:
                projected = resolved_timings[flat_cursor]
                flat_cursor += 1

                # Preserve valid existing timestamps on translated lines without overwriting.
                if (
                    tgt_line.start_time_ms is not None
                    and tgt_line.start_time_ms >= 0
                    and (tgt_line.start_time_ms > 0 or (tgt_line.end_time_ms or 0) > 0)
                    and (
                        tgt_line.end_time_ms is None
                        or tgt_line.end_time_ms == 0
                        or tgt_line.end_time_ms >= tgt_line.start_time_ms
                    )
                ):
                    timed_count += 1
                    mapped_lines.append(
                        GeneratedLyricsLine(
                            text=tgt_line.text,
                            start_time_ms=tgt_line.start_time_ms,
                            end_time_ms=tgt_line.end_time_ms,
                            timestamp_source=tgt_line.timestamp_source
                            or TimestampProvenance.ESTIMATED_FROM_ORIGINAL.value,
                        )
                    )
                elif projected is not None:
                    start_ms, end_ms = projected
                    timed_count += 1
                    mapped_lines.append(
                        GeneratedLyricsLine(
                            text=tgt_line.text,
                            start_time_ms=start_ms,
                            end_time_ms=end_ms,
                            timestamp_source=TimestampProvenance.ESTIMATED_FROM_ORIGINAL.value,
                        )
                    )
                else:
                    mapped_lines.append(
                        GeneratedLyricsLine(
                            text=tgt_line.text,
                            start_time_ms=None,
                            end_time_ms=None,
                            timestamp_source=TimestampProvenance.UNAVAILABLE.value,
                        )
                    )

            mapped_sections.append(
                GeneratedLyricsSection(
                    section_type=tgt_sec.section_type,
                    title=tgt_sec.title,
                    lines=mapped_lines,
                )
            )

        if timed_count == 0:
            return self._unavailable(
                translated_sections=translated_sections,
                total_lines=total_lines,
                warnings=validation_warnings,
            )

        return TimestampEstimationResult(
            sections=mapped_sections,
            is_synchronized=True,
            timing_status=TimingStatus.ESTIMATED_FROM_ORIGINAL,
            timestamp_provenance=TimestampProvenance.ESTIMATED_FROM_ORIGINAL,
            timed_line_count=timed_count,
            total_line_count=total_lines,
            warnings=validation_warnings,
        )

    @staticmethod
    def _find_next_start_ms(
        timings: list[tuple[int, int] | None],
        start_idx: int,
    ) -> int | None:
        for idx in range(start_idx, len(timings)):
            item = timings[idx]
            if item is not None:
                return item[0]
        return None

    @staticmethod
    def _unavailable(
        *,
        translated_sections: list[GeneratedLyricsSection],
        total_lines: int,
        warnings: list[str],
    ) -> TimestampEstimationResult:
        untimed_sections = [
            GeneratedLyricsSection(
                section_type=sec.section_type,
                title=sec.title,
                lines=[
                    GeneratedLyricsLine(
                        text=line.text,
                        start_time_ms=None,
                        end_time_ms=None,
                        timestamp_source=TimestampProvenance.UNAVAILABLE.value,
                    )
                    for line in sec.lines
                ],
            )
            for sec in translated_sections
        ]
        return TimestampEstimationResult(
            sections=untimed_sections,
            is_synchronized=False,
            timing_status=TimingStatus.UNAVAILABLE,
            timestamp_provenance=TimestampProvenance.UNAVAILABLE,
            timed_line_count=0,
            total_line_count=total_lines,
            warnings=warnings,
        )
