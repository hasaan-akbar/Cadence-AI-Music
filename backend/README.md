# Cadence AI Backend

Independent server-side Dart backend for **Cadence AI**, built with **Shelf** and **MongoDB** (including native **GridFS** media storage via `mongo_dart`).

## Architecture Overview

- **Runtime & Language:** Dart (independent from the Flutter frontend in `../pubspec.yaml`)
- **HTTP Framework:** `shelf` + `shelf_router`
- **Database:** MongoDB (`mongo_dart`)
- **Media Storage:** MongoDB GridFS (native `GridFS` / `GridIn` / `GridOut` in `mongo_dart`)
- **Security Primitives:** JWT (`dart_jsonwebtoken`) and Argon2id password hashing (`cryptography`)
- **Configuration:** Environment variables loaded via `dotenv` + process environment

> **Architectural Boundary:** The Flutter mobile application communicates exclusively with this backend over REST APIs (`lib/core/network/`). The Flutter app must never connect directly to MongoDB or hold database credentials.

## Directory Structure

```text
backend/
├── bin/server.dart                 # HTTP server entrypoint
├── lib/
│   ├── backend.dart                # Public library barrel
│   └── src/
│       ├── config/                 # Environment, app, and security configuration
│       ├── database/               # MongoDB lifecycle, collections, indexes, health, GridFS
│       ├── middleware/             # CORS, logging, error handling, auth/authz middleware
│       ├── modules/
│       │   ├── auth/               # Authentication module (planned)
│       │   ├── users/              # User profile & account module (planned)
│       │   ├── media/              # GridFS audio/media module (planned)
│       │   └── health/             # Service & database health endpoint
│       ├── routing/                # Root API router and route registry
│       └── shared/                 # Shared API constants, exceptions, responses, validators, utils
├── scripts/                        # Operational CLI scripts (indexes, health check)
└── test/                           # Backend unit and middleware tests
```

## Setup

1. Copy `.env.example` to `.env` and fill in local values (never commit `.env`):
   ```bash
   cp .env.example .env
   ```
2. Install backend dependencies:
   ```bash
   dart pub get
   ```
3. Run static analysis and tests:
   ```bash
   dart analyze
   dart test
   ```
4. Start the server (after configuring MongoDB):
   ```bash
   dart run bin/server.dart
   ```
5. Operational scripts:
   ```bash
   dart run scripts/database_health_check.dart
   dart run scripts/create_indexes.dart
   ```
