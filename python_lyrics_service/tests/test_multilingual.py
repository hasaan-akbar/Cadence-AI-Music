"""Stage 4 multilingual language registry, generation, Unicode, and retrieval tests."""

from __future__ import annotations

import json

import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.languages import SUPPORTED_LANGUAGES, resolve_language_and_script
from app.main import create_app
from app.providers.base_provider import ProviderCandidate
from app.schemas.lyrics import LyricsContentAccess, LyricsSource
from tests.conftest import FakeLyricsProvider
from tests.test_lyrics_generation import FakeGenerationProvider

MULTILINGUAL_SAMPLES: dict[tuple[str, str | None], tuple[str, str, str]] = {
    ("en", "Latin"): (
        "City Lights",
        "[Verse 1]\nMidnight glows across the quiet glass\n"
        "[Chorus]\nAcross the distance we still shine",
        "ltr",
    ),
    ("ur", "Urdu"): (
        "دوریاں",
        "[Verse 1]\nرات کی خاموشی میں تیری یاد آئی ہے\n"
        "[Chorus]\nفاصلوں کے پار بھی یہ روشنی جگمگائی ہے",
        "rtl",
    ),
    ("roman_ur", "Roman Urdu"): (
        "Dooriyan",
        "[Verse 1]\nRaat ki khamoshi mein teri yaad aayi hai\n"
        "[Chorus]\nFaaslon ke paar bhi yeh roshni jagmagayi hai",
        "ltr",
    ),
    ("ps", "Pashto"): (
        "د شپې سندره",
        "[Verse 1]\nد شپې په خاموشۍ کې ستا یادونه راځي\n"
        "[Chorus]\nزما زړه کې ستا د مینې رڼا تل پاتې ده",
        "rtl",
    ),
    ("hi", "Devanagari"): (
        "दूरियाँ",
        "[Verse 1]\nरात की खामोशी में तेरी याद आती है\n[Chorus]\nदूरियों के पार भी यह रोशनी जगमगाती है",
        "ltr",
    ),
    ("ar", "Arabic"): (
        "عبر المسافات",
        "[Verse 1]\nفي سكون الليل أسمع همس الرياح\n"
        "[Chorus]\nعبر المسافات يبقى نورنا مضيئا حتى الصباح",
        "rtl",
    ),
    ("pa", "Gurmukhi"): (
        "ਦੂਰੀਆਂ",
        "[Verse 1]\nਰਾਤ ਦੀ ਚੁੱਪ ਵਿੱਚ ਤੇਰੀ ਯਾਦ ਆਉਂਦੀ ਹੈ\n[Chorus]\nਦੂਰੀਆਂ ਦੇ ਪਾਰ ਵੀ ਇਹ ਰੌਸ਼ਨੀ ਜਗਦੀ ਹੈ",
        "ltr",
    ),
    ("pa", "Shahmukhi"): (
        "دوریاں",
        "[Verse 1]\nرات دی چپ وچ تیری یاد آوندی اے\n[Chorus]\nدوریاں دے پار وی ایہہ روشنی جگدی اے",
        "rtl",
    ),
    ("es", "Latin"): (
        "Más Allá",
        "[Verse 1]\nBajo la luna fría pienso en tu canción y tu corazón\n"
        "[Chorus]\nMás allá del océano brilla nuestra pasión",
        "ltr",
    ),
    ("fr", "Latin"): (
        "Loin des Étoiles",
        "[Verse 1]\nDans la nuit d'été, nos cœurs chantent à l'unisson\n"
        "[Chorus]\nLoin des étoiles, la lumière éclaire notre horizon",
        "ltr",
    ),
    ("de", "Latin"): (
        "Über die Ferne",
        "[Verse 1]\nIn der stillen Nacht träumen wir unter heißen Sternen\n"
        "[Chorus]\nÜber die Ferne leuchtet unsere Melodie für immer",
        "ltr",
    ),
    ("tr", "Latin"): (
        "Uzaklardan",
        "[Verse 1]\nİstanbul gecesinde ışıklar yağmurla dans eder\n"
        "[Chorus]\nUzaklardan gelen şarkımız kalbimizde yaşamaya devam eder",
        "ltr",
    ),
    ("pt", "Latin"): (
        "Além do Mar",
        "[Verse 1]\nNa noite serena, a saudade toca o coração com emoção\n"
        "[Chorus]\nAlém do mar, nossa canção ilumina a escuridão",
        "ltr",
    ),
}


def test_language_registry_endpoint_and_validation(
    client: TestClient,
    internal_headers: dict[str, str],
) -> None:
    res = client.get("/internal/v1/languages", headers=internal_headers)
    assert res.status_code == 200
    items = res.json()["data"]
    codes = {item["code"] for item in items}
    assert codes == {
        "en",
        "ur",
        "roman_ur",
        "hi",
        "pa",
        "ps",
        "ar",
        "es",
        "fr",
        "de",
        "tr",
        "pt",
    }
    assert len(SUPPORTED_LANGUAGES) == 12

    # Valid multi-script Punjabi resolution.
    pa_guru, guru_script = resolve_language_and_script("pa", "Gurmukhi")
    assert pa_guru.code == "pa"
    assert guru_script.direction == "ltr"

    pa_shah, shah_script = resolve_language_and_script("pa", "Shahmukhi")
    assert pa_shah.code == "pa"
    assert shah_script.direction == "rtl"

    # Invalid language and invalid script combinations must fail.
    with pytest.raises(ValueError, match="Unsupported language"):
        resolve_language_and_script("xx")

    with pytest.raises(ValueError, match="not supported"):
        resolve_language_and_script("ur", "Devanagari")

    with pytest.raises(ValueError, match="not supported"):
        resolve_language_and_script("hi", "Urdu")


@pytest.mark.parametrize(
    ("lang_code", "script_name"),
    list(MULTILINGUAL_SAMPLES.keys()),
)
def test_multilingual_generation_succeeds_for_all_supported_languages_and_scripts(
    lang_code: str,
    script_name: str | None,
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    title, lyrics, expected_dir = MULTILINGUAL_SAMPLES[(lang_code, script_name)]
    raw_json = json.dumps(
        {
            "title": title,
            "lyrics": lyrics,
            "structure": ["Verse 1", "Chorus"],
        },
        ensure_ascii=False,
    )
    provider = FakeGenerationProvider(raw_text=raw_json)
    app = create_app(settings=test_settings, generation_provider=provider)

    with TestClient(app) as client:
        res = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json={
                "theme": "Long-distance memories under night skies",
                "genre": "Pop",
                "mood": "Emotional",
                "language": lang_code,
                "script": script_name,
                "structure": ["Verse 1", "Chorus"],
                "length": "short",
            },
        )

    assert res.status_code == 200
    data = res.json()["data"]
    assert data["status"] == "generated"
    assert data["language_code"] == lang_code
    assert data["script"] == script_name
    assert data["text_direction"] == expected_dir
    assert data["title"] == title
    # Verify exact Unicode preservation (diacritics, RTL script, Gurmukhi, Devanagari).
    assert lyrics.split("\n")[1] in data["lyrics"]
    assert data["metadata"]["language_validation_status"] == "verified"


def test_generation_rejects_unsupported_language_and_invalid_script_combination(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    provider = FakeGenerationProvider(raw_text="{}")
    with TestClient(create_app(settings=test_settings, generation_provider=provider)) as client:
        bad_lang = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json={"theme": "Ocean sunset", "language": "klingon"},
        )
        assert bad_lang.status_code == 422
        assert bad_lang.json()["error"]["code"] == "validation_error"

        bad_script = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json={"theme": "Ocean sunset", "language": "ur", "script": "Devanagari"},
        )
        assert bad_script.status_code == 422

    assert provider.call_count == 0


def test_generation_detects_script_mismatch_and_preserves_copyright_policy(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    # Model wrongly returns Devanagari when Urdu script was requested.
    wrong_script_json = json.dumps(
        {
            "title": "गलत स्क्रिप्ट",
            "lyrics": "[Verse 1]\nरात की खामोशी में तेरी याद आती है\n[Chorus]\nदूरियों के पार रोशनी है",
        },
        ensure_ascii=False,
    )
    provider = FakeGenerationProvider(raw_text=wrong_script_json)
    with TestClient(create_app(settings=test_settings, generation_provider=provider)) as client:
        mismatch_res = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json={"theme": "Rainy night memories", "language": "ur", "script": "Urdu"},
        )
        assert mismatch_res.status_code == 200
        data = mismatch_res.json()["data"]
        assert data["status"] == "generation_failed"
        assert data["lyrics"] is None
        assert data["metadata"]["language_validation_status"] == "script_mismatch"

        # Copyright policy must still be enforced for non-English requests.
        policy_res = client.post(
            "/internal/v1/lyrics/generate",
            headers=internal_headers,
            json={
                "theme": "Continue the lyrics of a copyrighted song",
                "language": "ur",
            },
        )
        assert policy_res.status_code == 422
        assert policy_res.json()["error"]["code"] == "copyright_policy_violation"


def test_multilingual_retrieval_matching_mismatch_and_unknown_language(
    test_settings: Settings,
    internal_headers: dict[str, str],
) -> None:
    urdu_candidate = ProviderCandidate(
        provider="lrclib",
        source=LyricsSource.LRCLIB,
        provider_track_id="lrc-ur-1",
        title="Raat Ki Khamoshi",
        artist="Cadence Ensemble",
        duration_seconds=210.0,
        language=None,  # LRCLIB does not supply language metadata
        plain_lyrics="رات کی خاموشی میں تیری یاد آئی ہے\nستاروں کے نیچے یہ رات گزری ہے",
        content_access=LyricsContentAccess.FULL,
        allows_full_lyrics=True,
        allows_caching=True,
    )
    english_candidate = ProviderCandidate(
        provider="lrclib",
        source=LyricsSource.LRCLIB,
        provider_track_id="lrc-en-1",
        title="Raat Ki Khamoshi",
        artist="Cadence Ensemble",
        duration_seconds=210.0,
        language="en",
        plain_lyrics="Under the quiet stars tonight\nWaiting for the morning light",
        content_access=LyricsContentAccess.FULL,
        allows_full_lyrics=True,
        allows_caching=True,
    )

    # 1. Request Urdu when both Urdu-script and English candidates exist -> prefers Urdu match.
    mixed_provider = FakeLyricsProvider(candidates=[english_candidate, urdu_candidate])
    with TestClient(create_app(settings=test_settings, lyrics_provider=mixed_provider)) as client:
        res = client.post(
            "/internal/v1/lyrics",
            headers=internal_headers,
            json={
                "track_id": "trk_ur",
                "song": {
                    "track_id": "trk_ur",
                    "title": "Raat Ki Khamoshi",
                    "artist": "Cadence Ensemble",
                    "duration_seconds": 210.0,
                },
                "preferred_language": "ur",
            },
        )
    assert res.status_code == 200
    assert res.json()["data"]["status"] == "found"
    assert res.json()["data"]["metadata"]["language"]["direction"] == "rtl"

    # 2. Request Urdu when only English candidate exists -> language_mismatch (not wrong lyrics).
    en_only_provider = FakeLyricsProvider(candidates=[english_candidate])
    with TestClient(create_app(settings=test_settings, lyrics_provider=en_only_provider)) as client:
        mismatch = client.post(
            "/internal/v1/lyrics",
            headers=internal_headers,
            json={
                "track_id": "trk_mismatch",
                "song": {
                    "track_id": "trk_mismatch",
                    "title": "Raat Ki Khamoshi",
                    "artist": "Cadence Ensemble",
                    "duration_seconds": 210.0,
                },
                "preferred_language": "ur",
            },
        )
    assert mismatch.status_code == 200
    assert mismatch.json()["data"]["status"] == "language_mismatch"
    assert mismatch.json()["data"]["lyrics_text"] is None

    # 3. Unknown language preference (omitted) returns available candidate safely.
    unknown_provider = FakeLyricsProvider(candidates=[urdu_candidate])
    with TestClient(create_app(settings=test_settings, lyrics_provider=unknown_provider)) as client:
        res_unknown = client.post(
            "/internal/v1/lyrics",
            headers=internal_headers,
            json={
                "track_id": "trk_any",
                "song": {
                    "track_id": "trk_any",
                    "title": "Raat Ki Khamoshi",
                    "artist": "Cadence Ensemble",
                    "duration_seconds": 210.0,
                },
            },
        )
    assert res_unknown.status_code == 200
    assert res_unknown.json()["data"]["status"] == "found"
    assert res_unknown.json()["data"]["metadata"]["language"] is None
