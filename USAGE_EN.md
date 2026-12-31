# Yushi (喻式法) · Usage Guide

> Version 1.0.1 · Public pet-care reference for dogs and cats · No account, no upload, works offline
> 中文版：[USAGE.md](USAGE.md) · Project README: [README_EN.md](README_EN.md)

## 1. What this is

**Yushi (喻式法)** is a public-facing pet-care reference app built around three questions, each producing a conclusion card: **Feeding (DT)** — "what to feed today", **Medication safety (PT)** — "is this safe to give", and **Training/behaviour (XM)** — "how to handle a behaviour problem". It also includes a curated knowledge base, a visual explainer, learn-by-playing games and a veterinary exam preview.

The theoretical basis is the three species-general sheets of **Yu Ma Fen (喻马分, YMF)**: U-DTC (diet therapy), UPS (medication therapy) and UXMC ("xiang-mu" behaviour). Yushi is the public-facing implementation of that theory; the "person and horse" ink-seal icon is used with permission from the Yu Ma Fen project. See the "Relationship with Yu Ma Fen" section in [README_EN.md](README_EN.md) and attribution details in [NOTICE.md](NOTICE.md).

**Important boundary**: this app is an educational reference, **not** a veterinary prescription or diagnosis. All medication and treatment decisions belong to a licenced veterinarian. The public app **never** shows specific drug dosages.

## 2. Installation

### Android

1. Download `yushi-1.0.1-release.apk` from the [v1.0.1 Release](https://github.com/ymf-vet/DT-PT-XM/releases/tag/v1.0.1) page.
2. Open the APK on your phone; when prompted, allow "install unknown apps".
3. Follow the on-screen steps to install, then open "喻式法" (Yushi) from the launcher.

The APK bundles the three parameter books (DT / PT / XM) and the knowledge base, so it **works offline right after install**. All data stays on your device by default.

> **Upgrading from v1.0.0:** since v1.0.1 the APK uses a dedicated Android release certificate, so it cannot overwrite the v1.0.0 debug-signed build — uninstall the old version first. Uninstalling clears the local SQLite ledger (pet profiles, saved cards, feedback): in v1.0.0 go to "History" → "Export JSON to clipboard" and save the backup first (not needed if you enabled remote storage). After installing v1.0.1, use "History" → "Import JSON from clipboard". Imports are append-only, so import into a fresh, empty ledger.

### Web

Open the deployed Web page in a browser — nothing to install. Refreshing the page loads the latest app build; hot-updated parameter packs are stored in the browser's local storage.

## 3. Getting started in three steps

1. **Create a pet profile first** (Home → "Pet profiles"): enter species (cat / dog), weight, age, etc. These are auto-filled into forms later, so you don't retype them.
2. **Pick one thing**: Feeding / Medication / Training, then answer 3–5 short questions.
3. **Read the conclusion card**:
   - 🟢 Green: fine; 🟡 Yellow: caution; 🔴 Red: don't do it; ⚪ Grey: insufficient info / not applicable.
   - At the bottom of the card, "Related knowledge" links jump straight to matching knowledge-base entries; some cards also have an "Explain" button showing the derivation as a diagram.

## 4. One-tap actions

| Action | Where | What it does |
|---|---|---|
| **One-tap update** | Home → top-right "Check parameter-pack updates", or the same button at the bottom of this guide | Fetches a signed parameter pack → verifies sha256 and digital signature → switches atomically; on failure the previous pack is kept, and you can "roll back to previous version" after an update |
| **One-tap uninstall** | This guide's page in the app → "One-tap uninstall" | On Android, opens the system uninstall confirmation screen; on other platforms, copies the package name `com.yushi.yushi` and shows step-by-step instructions |

> **App updates** and **parameter-pack updates** are separate: when a new app version exists, a "new version available" banner appears on the home page — tap "View" to download and install the new APK over the old one (data is preserved). Parameter packs (three books + knowledge base) are hot-updated via "One-tap update" above, without reinstalling the app.

## 5. Install / update / uninstall and your data

- **Installing over an existing version keeps your data**: the SQLite ledger lives in the app's data directory and is untouched by an overlay install; upgrades only add tables, never delete old data. Pet profiles, history cards and hot-updated parameter packs are all preserved.
- **Uninstalling clears local app data**: pet profiles, history cards and the hot-update cache are removed. Bundled knowledge base and parameter books are restored with the APK. To keep data long-term or move devices, use "Export / Import JSON" or "Data on server" below.
- **Data on server (optional, survives uninstall/reinstall)**: History page → top-right cloud icon → enter your server's REST base URL (works with MariaDB / PostgreSQL backends) and an optional token → save. The app probes the server first and keeps local storage if it is unreachable; leave the address empty and save to switch back to local storage. See `tools/ref_backend/server.py` and `docs/03_远端存储接口.md` for a reference backend.

## 6. Feature overview

- **Pet profiles**: save multiple revisions per pet (history kept); the current pet is auto-filled into feeding / medication / training forms.
- **History ledger**: generated cards are stored automatically; filter by pet, view card faces, record feedback, export / import JSON.
- **Recheck reminders / "same drug last time"**: derives recheck dates from the source sheets; the medication form shows the previous conclusion for the same pet + drug.
- **Knowledge base**: 583 entries in 12 categories (dog/cat breeds, life stages, toxins, diseases, nutrition, care, behaviour, etc.), focused on dogs and cats, with search, category filters, sources and licences. No dosages; no substitute for veterinary guidance.
- **Visual explainer**: 114 point / line / area / curve / arrow scenes explaining *why* and *how* a rule applies.
- **Learn-by-playing**: quizzes / threshold / slider / ordering games with explanations and source references.
- **Veterinary exam preview**: browse past exam questions (public recollected versions — not official releases) and the official syllabus by subject, with link-matching, match-3, Taiji Bagua and quiz-snake modes.

## 7. FAQ

- **Does it work offline?** Yes. The app, parameter books and knowledge base are all bundled; only features like "check for updates" need a network.
- **Is my data uploaded?** Not by default. No account, no analytics — data stays on your device. Data is sent to a server only if you explicitly configure "Data on server".
- **Why are there no dosages on the cards?** The dosage red line: public cards give contraindications and direction only, never specific mg/kg. Dosages must be determined by a veterinarian for the individual animal.
- **If the knowledge base and a card disagree, which wins?** The three-book engine's conclusion card wins; the knowledge base is background reference.
- **What if "One-tap update" fails?** Usually the update host is unreachable from your network (e.g. GitHub raw is blocked on some networks). The app shows a clear message and keeps using the previous parameter pack, so offline use is unaffected. Try again later, or host the update files somewhere reachable as described in [README_EN.md](README_EN.md).

## 8. Disclaimer

This app provides educational reference on dog/cat care, medication contraindications and behaviour training; it is **not** a veterinary prescription or diagnosis. All medication and treatment decisions belong to a licenced veterinarian. Past exam questions in the exam preview are public recollected versions — not official releases; the official syllabus is that of the Chinese Veterinary Medical Association. The knowledge base covers dogs and cats only, gives no dosages, and is not a substitute for veterinary guidance.
