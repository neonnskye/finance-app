# Dhare Secure SMS Interpretation Backend

Hardened, minimal pure-Dart HTTP gateway mediating PII-redacted SMS interpretation requests between Dhare and **NaraRouter**.

## 1. Security Model & Protections

- **Secret isolation**: `NARAROUTER_API_KEY` is read strictly from backend environment variables (`NARAROUTER_API_KEY`). It is never stored in Flutter source, Android resources, assets, or binaries, never echoed by `/health` or `/v1/metrics`, and stripped from error diagnostics.
- **Loopback-by-default network binding**: Binds exclusively to `127.0.0.1` by default (`DHARE_BACKEND_HOST=127.0.0.1`). Binding to all interfaces (`0.0.0.0`) or a LAN IP is refused on startup unless `DHARE_ALLOW_LAN_BINDING=true` is explicitly set in `development` mode **and** `DHARE_BACKEND_CLIENT_TOKEN` is configured.
- **Constant-time client authentication**:
  - When `DHARE_BACKEND_CLIENT_TOKEN` is configured (or when `DHARE_BACKEND_ENV=production` / non-loopback host), `POST /v1/sms/interpret` and `GET /v1/metrics` require `Authorization: Bearer <DHARE_BACKEND_CLIENT_TOKEN>`, verified via constant-time UTF-8 comparison.
  - `production` mode fails closed (`503`) if `DHARE_BACKEND_CLIENT_TOKEN` is missing.
  - Note: Any static token compiled into a mobile Flutter binary via `--dart-define` is a **client-identifying/abuse-friction token only, not a permanent secret** — it can be extracted from a compiled app binary. Never treat a mobile client token as equivalent to server-side `NARAROUTER_API_KEY` protection or per-user OAuth/JWT authentication.
- **HTTP hardening**:
  - Enforces `Content-Type: application/json` (`415` otherwise).
  - Streams and caps request bodies at `DHARE_MAX_REQUEST_BYTES` with an overall upload timeout (`413` on overflow; `408` on upload timeout).
  - Enforces strict JSON key allowlisting, valid ISO-8601 notification timestamps, trusted bank formats (`!= unknown`), `idempotency_key` pattern (`^[A-Za-z0-9_.:-]{6,128}$`), 3-letter `expected_currency_hint` validation, control-character checks, and `NARAROUTER_MAX_INPUT_CHARS` (`600` default).
  - Enforces non-bypassable gateway upper bounds (`maxRetries <= 3`, `maxOutputTokens <= 1500`, `maxResponseBytes <= 131072`) and rejects upstream responses exceeding `maxOutputTokens` or `maxResponseBytes`.
  - Denies browser cross-origin access & `OPTIONS` preflights by default (`403`), rejects wildcard `*` in `DHARE_ALLOWED_ORIGIN`, and sets `X-Content-Type-Options: nosniff`, `Cache-Control: no-store`, `X-Frame-Options: DENY`.
  - Rejects path traversal (`..`), double-encoded null bytes (`%00`), control characters, oversized/duplicate auth/content-type headers, unexpected query parameters, and never returns stack traces or raw SMS content in responses or logs.

## 2. Environment Configuration

Copy `backend/.env.example` into your local environment (`.env` is gitignored; never commit real keys):

| Variable | Default | Purpose |
|---|---|---|
| `DHARE_BACKEND_ENV` | `development` | `development` or `production` (fails closed without client token in production) |
| `NARAROUTER_API_KEY` | *(unset)* | Required NaraRouter API key (`Authorization: Bearer ...` upstream) |
| `NARAROUTER_BASE_URL` | `https://router.bynara.id/v1` | NaraRouter OpenAI-compatible base URL |
| `NARAROUTER_MODEL` | `deepseek/deepseek-chat` | Configurable default model identifier |
| `NARAROUTER_ALLOWED_MODELS` | *(see `.env.example`)* | Optional allowlist when clients request overrides |
| `DHARE_BACKEND_HOST` | `127.0.0.1` | Server bind address (loopback only by default) |
| `DHARE_ALLOW_LAN_BINDING` | `false` | Development-only explicit opt-in required for non-loopback binding |
| `DHARE_BACKEND_PORT` | `8080` | Listening TCP port |
| `DHARE_BACKEND_CLIENT_TOKEN` | *(unset)* | Shared client bearer token (mandatory in production / LAN mode) |
| `DHARE_ALLOWED_ORIGIN` | *(unset)* | Optional CORS origin; cross-origin disabled when empty |
| `NARAROUTER_TIMEOUT_MS` | `15000` | Upstream timeout per attempt (`1000..60000`) |
| `NARAROUTER_MAX_RETRIES` | `2` | Bounded retries (`0..3`) for timeouts / 429 / 5xx |
| `NARAROUTER_MAX_INPUT_CHARS` | `600` | Maximum `redacted_body` length accepted |
| `DHARE_MAX_REQUEST_BYTES` | `8192` | Maximum streamed HTTP request body size |
| `NARAROUTER_MAX_OUTPUT_TOKENS` | `450` | Upstream `max_tokens` cap |
| `NARAROUTER_MAX_RESPONSE_BYTES` | `32768` | Maximum upstream completion payload byte cap |
| `DHARE_RATE_LIMIT_PER_MIN` | `30` | Requests per minute per socket client IP |
| `DHARE_BACKEND_DB_PATH` | `data/dhare_backend.sqlite` | Persistent backend SQLite file path (outside temp dirs) |
| `DHARE_SQLITE_BUSY_TIMEOUT_MS` | `5000` | SQLite `busy_timeout` lock wait (`100..60000` ms) |
| `DHARE_IDEMPOTENCY_TTL_SECONDS` | `86400` | Idempotency record retention (`60..2592000` s) |
| `DHARE_PROCESSING_LEASE_SECONDS` | `60` | Processing lease timeout before stale recovery (`5..600` s) |
| `DHARE_RATE_LIMIT_RETENTION_SECONDS` | `300` | Rate-limit hit retention before cleanup (`60..86400` s) |
| `DHARE_CLEANUP_INTERVAL_SECONDS` | `60` | Background expired-record cleanup interval (`5..3600` s) |

## 3. Local Setup & Running Locally (Loopback Default)

### Prerequisites
- Dart SDK `^3.14.0` and Flutter SDK installed on Windows.
- Android Debug Bridge (`adb`, included with Android SDK Platform-Tools) for physical Android USB debugging.
- A valid **NaraRouter** API key stored **only** in your local backend environment or gitignored `backend/.env` file (never in Flutter source, `--dart-define`, or Git).

### Dependency Installation
```powershell
Set-Location backend
dart pub get
```

### NaraRouter Credential & Environment Setup
1. Copy `backend/.env.example` to `backend/.env` (`.env` is gitignored).
2. Set `NARAROUTER_API_KEY` and a local `DHARE_BACKEND_CLIENT_TOKEN` in `backend/.env` or directly in your PowerShell session (never commit real secrets).
3. SQLite persistence defaults to `backend/data/dhare_backend.sqlite` (outside temporary directories; created automatically on startup).

### Starting the Backend
Option A — using the provided local startup script (loads gitignored `backend/.env` if present, applies safe loopback defaults, and never prints secrets):
```powershell
Set-Location backend
.\scripts\start_local.ps1
```

Option B — setting variables directly in PowerShell:
```powershell
$env:DHARE_BACKEND_ENV = "development"
$env:NARAROUTER_API_KEY = "<your-nararouter-api-key>"
$env:NARAROUTER_MODEL = "deepseek/deepseek-chat"
$env:DHARE_BACKEND_CLIENT_TOKEN = "<your-local-client-token>"
Set-Location backend
dart run bin/server.dart
```

### Graceful Shutdown
Press `Ctrl+C` in the backend terminal (`SIGINT`). The server stops accepting new HTTP connections, cancels the periodic cleanup timer immediately, marks any in-flight `processing` leases owned by that process as `uncertain`, runs `PRAGMA wal_checkpoint(TRUNCATE)`, and closes the SQLite connection cleanly.

## 4. Connecting a Physical Android Device or Emulator Safely

**Recommended (Zero LAN Exposure)**: Keep the backend bound strictly to loopback `127.0.0.1:8080` on Windows and tunnel your USB-connected Android device over ADB reverse port forwarding (`localhost` on Android does **not** refer to your Windows host without `adb reverse`):

```powershell
# 1. Create reverse tunnel (Android 127.0.0.1:8080 -> Windows 127.0.0.1:8080)
adb reverse tcp:8080 tcp:8080

# 2. Verify active port forwarding
adb reverse --list

# 3. Launch Dhare on the connected Android device (debug build)
flutter run --dart-define=DHARE_SMS_BACKEND_URL=http://127.0.0.1:8080 --dart-define=DHARE_SMS_BACKEND_TOKEN=<your-local-client-token>

# 4. Remove port forwarding when finished
adb reverse --remove tcp:8080
```

- **Debug vs Production Network Separation**:
  - Debug builds use `android/app/src/debug/res/xml/network_security_config.xml`, which keeps `cleartextTrafficPermitted="false"` globally and allows `http://` **only** for `127.0.0.1` and `localhost`.
  - Release builds use `android/app/src/main/res/xml/network_security_config.xml` (`cleartextTrafficPermitted="false"`) and `LlmBackendConfig` rejects all `http://` URLs when `dart.vm.product` is `true`, enforcing HTTPS in production.
  - When `DHARE_SMS_BACKEND_URL` is omitted, `LlmBackendConfig.isConfigured` is `false` and Flutter safely uses `NoOpLlmSmsApiClient` (preserving offline deterministic & learned-template parsing).
- **Android Emulator** (without ADB reverse): can reach host loopback via `http://10.0.2.2:8080`, though ADB reverse (`http://127.0.0.1:8080`) works identically on both physical devices and emulators without changing the backend bind host.
- **Physical device over local Wi-Fi (fallback only)**: requires setting `DHARE_ALLOW_LAN_BINDING=true`, `DHARE_BACKEND_HOST=0.0.0.0`, and a strong `DHARE_BACKEND_CLIENT_TOKEN` on the backend, plus `--dart-define=DHARE_ALLOW_LAN_HTTP=true` in Flutter debug builds, behind a local firewall allowing only your subnet. Never use LAN binding on untrusted/public Wi-Fi.

## 5. Health Check, Verification & Troubleshooting

### Health & Operational Verification
Run the verification script in a second PowerShell window while the backend is running (checks `/health`, SQLite `storage_ready`, unauthenticated `401` rejection, authenticated `/v1/metrics` when `DHARE_BACKEND_CLIENT_TOKEN` is set in the shell, and `adb reverse --list`):
```powershell
Set-Location backend
.\scripts\verify_local.ps1
```
Or check `/health` directly:
```powershell
Invoke-RestMethod http://127.0.0.1:8080/health
```
Expected fields: `status: "ok"`, `environment`, `auth_required`, `credentials_configured`, `storage_ready: true`, and `model`. Neither `/health` nor `/v1/metrics` ever exposes API keys, bearer tokens, raw SMS content, or file paths.

### Endpoints
- `GET /health` — Safe readiness & SQLite storage check (`200 ok` when ready, `503 degraded` if storage is uninitialized).
- `GET /v1/metrics` — Anonymized counters and token usage (protected by `DHARE_BACKEND_CLIENT_TOKEN` when configured or in `production`).
- `POST /v1/sms/interpret` — Interprets a validated, PII-redacted SMS payload from a trusted bank format.

### Troubleshooting
- **Android fails with `SocketException` / connection refused to `127.0.0.1:8080`**: Verify the backend is running on Windows (`verify_local.ps1`) and re-run `adb reverse tcp:8080 tcp:8080` (ADB reverse tunnels drop if USB disconnects or the device reboots).
- **HTTP `401 unauthorized`**: Ensure `--dart-define=DHARE_SMS_BACKEND_TOKEN` matches `DHARE_BACKEND_CLIENT_TOKEN` on the backend.
- **HTTP `503 missingCredentials`**: `NARAROUTER_API_KEY` is unset in the backend environment; `/health` reports `credentials_configured: false`.
- **HTTP `502 networkError` / `providerError`**: NaraRouter is unreachable or returned an upstream error; Dhare defers the SMS cleanly for retry without losing data.
- **HTTP `409 idempotency_uncertain`**: A prior request with that `idempotency_key` was interrupted by shutdown or lease timeout; submit with a fresh `idempotency_key` rather than auto-replaying an uncertain billing state.
- **Release build rejects `http://` URL**: Expected — production builds (`dart.vm.product`) and `main/res/xml/network_security_config.xml` require `https://`.

## 6. Persistent SQLite Storage (Phase B4.1B)

- **Dedicated SQLite architecture**: Powered by `package:sqlite3` (`SqliteBackendDatabase`) completely separate from Flutter's local Drift financial database. No external database server is required for local development.
- **Database location & initialization**:
  - Defaults to `data/dhare_backend.sqlite` (outside system temp directories, gitignored via `backend/.gitignore`).
  - Rejects `:memory:`, `file:` URIs, `..` traversal, control characters, directory paths, and corrupted files.
  - Parent directories are created automatically. Storage initializes with `PRAGMA foreign_keys = ON`, `PRAGMA busy_timeout`, `PRAGMA journal_mode = WAL`, `PRAGMA synchronous = FULL`, and `PRAGMA quick_check(1)` **before** binding the HTTP port.
  - Startup fails closed (`exitCode = 2`) if SQLite cannot initialize — it never falls back silently to in-memory storage.
- **Persistent idempotency (`idempotency_records`)**:
  - Stores `idempotency_key`, a SHA-256 `request_fingerprint` (never raw SMS bodies, API keys, or bearer tokens), `status` (`processing`, `completed`, `failed_retryable`, `uncertain`), sanitized `response_json`, lease metadata, and timestamps.
  - State transitions run atomically inside `BEGIN IMMEDIATE` transactions:
    - Matching key + matching fingerprint + `completed` -> returns stored response (`cached: true`, zero upstream NaraRouter call).
    - Matching key + different fingerprint -> `409 idempotency_key_conflict`.
    - Concurrent duplicate while lease is active -> `409 request_in_progress`.
    - Confirmed upstream failure -> `failed_retryable` (safe for deferred client retry).
- **Restart & recovery behaviour (`uncertain` state)**:
  - Graceful shutdown (`stop()`) cancels cleanup timers immediately, transitions any in-flight `processing` rows owned by that instance to `uncertain` (`interrupted_on_shutdown`), checkpoints WAL, and closes SQLite.
  - On startup (and during `acquireOrLookup`), expired `processing` leases transition to `uncertain` (`stale_processing_lease`).
  - Requests in `uncertain` return `409 idempotency_uncertain` rather than automatically replaying an upstream LLM call whose billing/completion status is ambiguous; clients must supply a new `idempotency_key` if re-submission is desired.
- **Persistent rate limiting (`rate_limit_hits`)**:
  - `SqliteRateLimiterStore` implements `RateLimiterStore` using `BEGIN IMMEDIATE` transactions, preserving sliding-window counts across restarts and across multiple local backend processes sharing one SQLite file.
  - Preserves canonicalized TCP peer-IP identity (ignoring `X-Forwarded-For`, `X-Real-IP`, and `Forwarded`), separate `auth_fail:` throttling, and bounded table growth.
- **Cleanup & retention**:
  - Expired idempotency and rate-limit rows are purged on startup and on a non-blocking periodic `Timer` (`DHARE_CLEANUP_INTERVAL_SECONDS`), which is cancelled cleanly during `stop()` so shutdown never hangs.
- **Backup considerations**:
  - Never copy `.sqlite` / `-wal` / `-shm` files while writes are active without checkpointing. Stop the server cleanly (which runs `PRAGMA wal_checkpoint(TRUNCATE)`) or use SQLite's online `.backup` API before backing up `data/dhare_backend.sqlite`. Never commit `.sqlite` files to Git.

## 7. Known Limitations & Future Cloud Migration Considerations

- **Single-node SQLite scope**: SQLite WAL supports concurrent local readers/writers on a single host filesystem, making it ideal for local development and single-VM deployments, but it does not replicate across distributed multi-region cloud instances (e.g., stateless Cloud Run replicas).
- **Cloud migration path**: `IdempotencyStore` and `RateLimiterStore` are abstracted cleanly behind interfaces so future cloud deployment (Phase B4.1C+) can swap in PostgreSQL / Cloud SQL / Redis without changing HTTP handlers or Flutter contracts.
- **Rate-limit client identity & auth throttling**: Uses canonicalized verified TCP remote socket IP directly (`connectionInfo.remoteAddress`) and ignores spoofable proxy headers (`X-Forwarded-For`, `X-Real-IP`, `Forwarded`). Production deployments behind a trusted HTTPS load balancer / Cloud Run should resolve the verified proxy peer header explicitly alongside TLS termination (`HTTPS`).
- **Pre-user-auth client token**: Because Dhare currently has no cloud user accounts, `DHARE_BACKEND_CLIENT_TOKEN` provides transport-layer gatekeeping rather than per-user authentication; production should migrate to TLS (`https://`), per-install/App-Check attestation or user sessions, and persistent quota tracking.
