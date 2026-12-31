# DT-PT-XM · Yushi (喻式法)

An offline-first, evidence-linked pet-care companion for dogs and cats, covering **feeding (DT)**,
**medication safety (PT)** and **training/behaviour (XM)**. The theoretical basis is the three
species-general sheets of Yu Ma Fen (喻马分): U-DTC, UPS and UXMC.

> **Status:** v1.0.1 · 212 tests passing · release-signed Android APK published · Web build verified in Chrome (incl. one-click update)
> **Download:** [v1.0.1 Release · APK](https://github.com/ymf-vet/DT-PT-XM/releases/tag/v1.0.1) (sha256 `26881409bc40a7e1391561b79be4dc8f2339675fdd728964459e21a410c5704f`)
> Release notes: [CHANGELOG.md](CHANGELOG.md) · Licences: [LICENSE](LICENSE) / [NOTICE.md](NOTICE.md)
> Usage guide: [English](USAGE_EN.md) / [中文](USAGE.md) · 中文文档：[README.md](README.md)

## Relationship with Yu Ma Fen (喻马分)

**Yu Ma Fen (喻马分, YMF)** is a body of species-general feeding / medication / behaviour
theory built on three sheets: **U-DTC** (diet therapy), **UPS** (medication therapy) and
**UXMC** ("xiang-mu" behaviour). **Yushi (喻式法)** in this repository is the
**public-facing pet-care implementation** of that theory (for dogs and cats):

- **Theory**: the three rule engines (DT / PT / XM) and their parameter packs are derived from
  Yu Ma Fen's three general sheets. Following the dosage red line, the public app gives
  contraindications and direction only — never specific drug dosages.
- **Brand & mark**: the name "Yushi (喻式法)" and the "person and horse" ink seal originate
  from Yu Ma Fen (YMF); the icon is used with permission and all rights remain with the Yu Ma
  Fen project (see [NOTICE.md](NOTICE.md)).
- **Boundary**: this is an independent educational reference app, not a veterinary prescription
  or diagnosis; the exam preview and knowledge base carry their own sources and licences and do
  not represent an official Yu Ma Fen position.

## What it does

- **Three rule engines** (`app/lib/core/`): DT diet therapy, PT medication therapy and XM
  "xiang-mu" behaviour guidance. Pure functions, no IO; parameter-pack driven.
- **Knowledge base** `kb-1.1.0`: 583 curated entries in 12 categories (breeds, life stages,
  toxins, infectious disease, parasites, emergencies, symptoms, diseases, nutrition, care,
  behaviour, card reading), focused on dogs and cats. Sources are MSD Veterinary Manual and
  other veterinary authorities, FCI/CFA official breed standards, and peer-reviewed papers
  (with DOI); Wikipedia is no longer used. Each entry carries source, URL, ref, licence and
  evidence level.
- **Visual explainer**: 114 point/line/area/curve/arrow scenes across eight categories,
  answering *why* and *how* a rule applies.
- **Learn-by-playing**: 323 quiz / threshold / slider / ordering items with scoring, explanations and sources.
- **Veterinary exam preview** (past questions + official syllabus): 337 past exam questions from 2021/2023/2024 (basic / preventive / clinical subjects, compiled from public recollected versions — not official releases), plus the 2025 CVMA syllabus (24 courses, 4,313 test points) parsed from the official PDF. Played as link-matching, match-3, Taiji Bagua, quiz snake and a syllabus browser; filter by subject.
- **Local ledger** (`LedgerStore` interface): SQLite on mobile/desktop, localStorage on Web,
  optional HTTP backend; cards are append-only, pet profiles are revision-only.
- **Recheck reminders and "same drug last time"**: derived from the source sheets, never
  exposed as a prescription.
- **Updates**: signed parameter packs (channel A) and automatic app-version detection
  (channel B — notification only, never replaces the binary).

## Quick start

**Android:** download `yushi-1.0.1-release.apk` from the [v1.0.1 Release](https://github.com/ymf-vet/DT-PT-XM/releases/tag/v1.0.1) page and sideload
it ("install unknown apps" must be allowed). Since v1.0.1 the APK uses a dedicated release certificate and cannot overwrite the v1.0.0 debug-signed build: export your ledger JSON backup per [USAGE_EN.md](USAGE_EN.md) before uninstalling the old version.

**Web:** `cd app && flutter pub get && flutter run -d chrome`, or build with
`flutter build web` and serve `app/build/web` with any static server.

**From source** (Flutter 3.50 / Dart 3.5+):

```bash
cd app
flutter pub get
flutter test                  # 212 tests
dart test/run_golden.dart     # 35 pure-Dart golden checks
flutter build apk --release   # needs Android SDK + NDK
flutter build web
```

The local `_toolchain/` (Flutter / Android SDK / JDK) is intentionally not part of the
repository; if present, add `../_toolchain/flutter/bin` to `PATH`.

## Repository layout

```
00_设计总纲.md   Design specification (Chinese, v0.4 + addenda)
USAGE_EN.md     Usage guide (English); USAGE.md is the Chinese version
docs/            Architecture, update module, remote storage contract, test & acceptance report
params/          Versioned parameter packs + knowledge base (copied into app/assets)
schema/          SQLite / MySQL / PostgreSQL DDL
tools/           Knowledge-base pipeline, reference backend, icon generator
app/             Flutter project (lib, test, assets, android, ios, web, tool)
update/          Parameter-pack hot-update hosting (manifest.json + params-pack.json)
dist/deploy/     Self-hosted update-service templates (placeholder values only)
```

## Data layer

Business code depends only on the `LedgerStore` interface (`app/lib/data/ledger_store.dart`):

| Implementation | Use case |
|---|---|
| `SqliteLedgerStore` (default) | Single-user, offline-first; native `sqflite` on Android/iOS, FFI on desktop/tests |
| `LocalStorageLedgerStore` | Web with no remote configured; data stays in the browser |
| `HttpLedgerStore` | Multi-device / institutional; REST, with SQLite / MySQL / MariaDB / PostgreSQL backends |

```dart
final store = await createLedgerStore(sqlitePath: 'yushi_ledger.db');
// or, with zero business-logic changes:
final store = await createLedgerStore(baseUrl: 'https://api.example.com', token: '...');
```

At runtime, **History → cloud icon → "Data on server"** lets the user switch between local
storage and an HTTP backend (MariaDB / PostgreSQL) without rebuilding: the app probes
`GET {base}/pets` first and keeps the previous store if the server is unreachable.
Leaving the address empty switches back to local storage (local data is untouched).
A reference backend is included in `tools/ref_backend/server.py`; contract and DDL are in
`docs/03_远端存储接口.md` and `schema/`.

## Updates

**Channel A — parameter packs.** A static `manifest.json` plus sha256 and Ed25519 signature,
atomic switch and rollback. Packs are hosted in this repository under `update/`
(`manifest.json` + `params-pack.json`), and release APKs are built with:

```bash
flutter build apk --release \
  --dart-define=YUSHI_UPDATE_MANIFEST=https://raw.githubusercontent.com/ymf-vet/DT-PT-XM/main/update/manifest.json \
  --dart-define=YUSHI_UPDATE_PUBKEY=<base64-ed25519-public-key>
```

To publish a new parameter pack, rebuild `update/params-pack.json`
(`dart tool/build_param_pack.dart --out ../update/params-pack.json --version params-x.y.z`),
re-sign `update/manifest.json` with the private key (kept out of the repository), commit and
push; users then pick it up via "one-tap update". GitHub raw serves
`Access-Control-Allow-Origin: *`, so the Web build can update across origins as well.
Without configuration the "check for updates" button explains the situation and makes no
network request.

**Channel B — app version.** On startup the app silently checks the latest GitHub Release,
at most once every 24 hours (timestamp cached on device / in localStorage). If a newer
version exists, a banner appears on the home page; tapping it opens the release page.
Nothing is downloaded or installed automatically, and network failures are ignored.

- Default source: `https://api.github.com/repos/ymf-vet/DT-PT-XM/releases/latest`
- Override: `--dart-define=YUSHI_APP_RELEASE_URL=<static JSON or Releases API>`
- Disable: `--dart-define=YUSHI_AUTO_VERSION_CHECK=false`
- Supported JSON: a GitHub Releases array, or a single object with `version`, `url`, `notes`.

## Safety boundaries

- Public PT cards **never** show dosages; forbidden substances are not stored in the app.
- XM entry/exit gates are hard constraints (young age, brachycephalic breeds, heart/lung
  conditions, flood-desensitisation ban, heat stress above 28 °C).
- No A-grade evidence claim for locally uncalibrated dog/cat parameters (currently C).
- This app is **not** a veterinary prescription or diagnosis. Decisions belong to a licenced
  veterinarian. Offline-first: all features except the checks above work without a network.

## Licence

- Source code: **Apache License 2.0** — see [LICENSE](LICENSE) (with patent grant; earlier MIT-licensed releases remain under their original terms).
- Knowledge-base data: entries are attributed individually with `source` / `URL` / `ref` /
  `licence` / `evidence_level`; data is distributed under **CC BY-SA 4.0** (CC BY papers
  under their own licence) — see [NOTICE.md](NOTICE.md).
- Brand mark: the Yu Ma Fen "person and horse" seal, used with permission.
- Noto Sans SC font: SIL Open Font License 1.1; `<model-viewer>`: Apache 2.0.
