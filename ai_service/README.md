# Cadence AI — Independent Python AI Service (DEPRECATED / INACTIVE PLACEHOLDER)

> **Architectural Status (Updated Sprint 0, Stage 2):**  
> This directory (`ai_service/`) is an **inactive, unimplemented legacy placeholder** and is **NOT part of Cadence AI's runtime, backend, or deployment architecture**.  
> The active, tested, production AI Lyrics Service lives in **`python_lyrics_service/`** (FastAPI + LRCLIB/Musixmatch + Gemini/OpenAI + 10-language multilingual registry + Urdu ↔ Roman Urdu transliteration).  
> Do not add new features or deployment configs here. Removal of this legacy directory is tracked for explicit approval.

## Status
**Phase 5 / Stage 1 — Structure Created** (placeholder scaffolding only; no AI models, dependencies, or transcription logic have been implemented yet).

## Purpose
This directory houses Cadence AI's standalone Python AI service for future audio preprocessing, AI transcription, and synchronized lyrics generation.

## Architectural Independence
This service is strictly separate from the existing Flutter client and Dart Shelf backend:

```text
Flutter Application -> Existing Dart Shelf Backend -> Python AI Service -> AI Transcription Engine
```

- **Flutter Application:** User interface, playback, and synchronized lyrics presentation.
- **Dart Shelf Backend (`backend/`):** Primary API server, authentication, business logic, and MongoDB Atlas persistence.
- **Python AI Service (`ai_service/`):** Independent FastAPI microservice for future audio preprocessing, AI transcription, and lyrics formatting.
- **MongoDB Atlas:** Remains owned and managed exclusively through the existing Dart Shelf backend.

Future communication between the Dart Shelf backend and this Python service will occur over an authenticated internal REST API.

## Folder Structure

```text
ai_service/
├── app/
│   ├── __init__.py
│   ├── main.py                        # Future FastAPI application entrypoint
│   ├── config.py                      # Environment & runtime configuration
│   ├── api/
│   │   ├── __init__.py
│   │   └── routes/
│   │       ├── __init__.py
│   │       ├── health.py              # Liveness / readiness routes
│   │       └── lyrics.py              # Internal lyrics transcription routes
│   ├── services/
│   │   ├── __init__.py
│   │   ├── audio_preprocessing.py     # Audio validation & normalization
│   │   ├── transcription_service.py   # AI transcription engine integration
│   │   └── lyrics_formatter.py        # Timestamped lyrics formatting
│   ├── models/
│   │   ├── __init__.py
│   │   └── lyrics_model.py            # Internal lyrics domain models
│   ├── schemas/
│   │   ├── __init__.py
│   │   └── lyrics_schema.py           # REST request/response schemas
│   └── utils/
│       ├── __init__.py
│       └── audio_utils.py             # Audio file and temp buffer helpers
├── tests/
│   ├── test_health.py                 # Future health endpoint tests
│   └── test_lyrics.py                 # Future lyrics endpoint/service tests
├── requirements.txt                   # Future Python dependencies
├── .env.example                       # Placeholder environment variables
├── .gitignore                         # Python-specific ignore rules
├── Dockerfile                         # Placeholder container image definition
└── README.md                          # Service overview and documentation
```
