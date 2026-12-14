# CLAUDE.md

## What it is
Sokode: Sokoban + code. A deterministic grid-puzzle maker and player (Flutter). Levels are shared as self-verifying codes that embed the author's solution replay; no server, no accounts, no feed. Domains sokode.com / sokode.app are not registered yet (README); no live URL.

## Layout
- `packages/sokode_core/` - pure Dart engine (grid, Sokoban+ rules, simulation, share-code codec). Zero Flutter imports, CI-enforced. `tool/` holds the offline content generators.
- `app/` - Flutter shell: player, maker, level store, samples.
- `e2e/` - Node + Playwright share-link browser check against `app/build/web`.
- `docs/superpowers/` - design spec and implementation plans.
- Root docs: `ENCODING.md` (share-code format v1, normative), `ARCHITECTURE.md`, `SECURITY.md` (threat model).

## Commands (as CI runs them, `.github/workflows/ci.yml`)
- Core, in `packages/sokode_core`: `dart pub get`, `dart format --output=none --set-exit-if-changed .`, `dart analyze --fatal-infos`, `dart test`
- App, in `app`: `flutter pub get`, `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`, `flutter test`, `flutter build web --release`
- Share-link check, in `e2e`: `npm ci`, `npx playwright install --only-shell chromium`, `node share_link_check.mjs`
- Flutter is pinned to 3.44.8 (stable) in `ci.yml` and `deploy-web.yml`. Do not float it: 3.50+ deprecates `package:flutter/material.dart` and breaks `flutter analyze`. Bump the pin in both workflows and the README together, as a deliberate migration.

## Rules
- Share codes are untrusted input. The decoder must never throw (typed `DecodeError`) and never allocate from unvalidated sizes. Follow `ENCODING.md`, including its decode check order.
- Imported levels pass the proof gate: the embedded solution is replayed through the same simulation used for play.
- No secrets in the client, ever (`SECURITY.md`). No server, accounts or network features in v1.
- `sokode_core` must not import Flutter.
- Seed levels (`app/lib/content/seed_levels.dart`) are generated, never hand-edited. Author ASCII maps in `packages/sokode_core/tool/seed_catalog.dart`, then in `packages/sokode_core`: `dart run tool/generate_seed_levels.dart` and `dart format ../../app/lib/content/seed_levels.dart`.
- Web favicon and PWA icons are generated: `dart run tool/generate_web_icons.dart` from `app/`.
- Codec golden-vector tests (`packages/sokode_core/test/codec_*_test.dart`) cover codes already in the wild; they are listed in `.claude/protected-paths`.

## Deploy
`deploy-web.yml` (push to main, or manual): `flutter test`, `flutter build web --release --base-href /`, deploy to Cloudflare Pages with wrangler. The deploy job runs only when the repo variable `CLOUDFLARE_PAGES_PROJECT` is set; Dependabot pushes are skipped.
