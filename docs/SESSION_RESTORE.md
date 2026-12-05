# Session restore

Purpose: any future session (or a lost sandbox) can resume exactly where the
last one left off. Kept secret-free and committed. Last updated: 2026-12-05.

## Project identity

- Product name: **voxi** (renamed from working title `TeamGap3` on 2026-12-05)
- Android package id: `com.mackeos.voxi`
- Repository: `https://github.com/mackeos/voxi` — the owner renamed it from
  `mackeos/TeamGap3` on 2026-12-05 during approval; the old URL redirects;
  public; default branch: **master** — append-only pushes, no force-push, no
  deletions without owner approval
- Git identity (repo-local config): `Mackeos`
  `<29227187+mackeos@users.noreply.github.com>` — GH007 requires the noreply
  address in author/committer/tagger fields; verify before every commit/tag.
- License: MIT. Owner: Mackeos. Engineering agent works per the owner's master
  brief; the approved plan document is `voxi_Engineering_Plan_Proposal_v0.2`
  (docx/pdf, held outside the repository).

## Approved decisions

See [DECISIONS.md](DECISIONS.md) (D01–D12, approved 2026-12-05). Highlights:
API 26 minimum; MIT; master kept; legacy handshake/codecs skipped for v0.1;
file transfer post-v0.1.0; TeaSpeak video & screen sharing added post-v0.1.0
(receive-first); versioning `vX.Y.Z+build`.

## Milestone state

- [x] M0: repository bootstrap — LICENSE, README, docs set, issue/PR
      templates, CI check workflow — **pushed to master on 2026-12-05**
      (commit ac7a26c, followed by the D13 rename-docs commit)
- [ ] M0: repository description/topics — pending admin-scope access
- [ ] M0: branch protection on master — pending admin-scope access
- [x] M0: Flutter app shell + navigation — DONE: `lib/app/voxi_app.dart`
      (IndexedStack shell, 4 areas per approved IA, dark-first via ThemeMode).
      **Note: no Flutter/Dart/Android SDK in the development sandbox** —
      builds and tests run in GitHub Actions; Android scaffolding is
      generated in CI via `flutter create --platforms android --org
      com.mackeos --project-name voxi .` (applicationId com.mackeos.voxi),
      not committed.
- [x] M0: design tokens + core components — DONE: `lib/design/tokens.dart`
      (color seed, spacing/radii/type/tree scales, dark+light themes),
      `lib/design/status.dart` (HonestStatus enum + StatusChip encoding the
      brief's honesty taxonomy).
- [x] M0: channel-tree + spacer rendering engine with JSON fixtures — DONE:
      `lib/domain/spacers.dart` (conservative recognition, conventions
      verified from TserverHQ source, incl. the 5 filler tokens and the
      `.` blank trick), `lib/domain/server_tree.dart` (model + fixture
      parser), `lib/presentation/workspace/channel_tree_view.dart`
      (verbatim rendering: no re-sort/re-label, client-side collapse,
      password lock, counts vs limits, user states, non-interactive
      spacers), fixtures in `assets/fixtures/` (deep tree + spacer styles
      incl. unknown-tag verbatim cases).
- [x] M0: Drift schema v1 — DONE: `lib/persistence/schema.dart` (ServerProfiles,
      Bookmarks, DisplayPreferences, IdentityMetadata; keys stay out of SQL).
      Codegen (`build_runner`) runs in CI before analyze/test.
- [ ] M0: dependency & license audit — not started (opus_flutter/opus_dart
      recency flagged; pointycastle covers AES-EAX/ECDSA/SHA-1/ECDH, no XTEA)
- [ ] M0: installable APK review + design review with owner — debug APK is
      built as CI artifact `voxi-debug-apk` on every push

## Compatibility / endpoints

- pentu.eu — owner's personal-use third-party TeamSpeak endpoint (D06).
  Read-only, conservative rates, no modifications. Address intentionally NOT
  committed; it is held in the agent's local working notes
  (`/home/z/my-project/scripts/voxi-local-notes.md` in the workspace — durable
  across sandbox recycles, not pushed). 2026-12-05 probe inconclusive (sandbox
  blocks outbound; domain sits behind a CDN) — confirm server type/ports on
  first live contact.
- TeaSpeak endpoint: still needed before M4 (owner-hosted or approved
  self-hosting).

## Credential policy

No tokens, passwords, keystores or identity exports ever enter the repository,
docs or CI logs. Owner-provided fine-grained PAT used transiently for API/push
access only. CI runs a committed-secret scan as a guardrail.

## Next actions (in order)

1. Set repo description/topics + branch protection once admin access exists.
2. **Material migration**: Flutter stable 3.50.x deprecated
   `package:flutter/material.dart` in favor of
   `package:material_ui/material_ui.dart` (deprecated after v3.47). Suppressed
   via `deprecated_member_use: ignore` in `analysis_options.yaml` for M0;
   evaluate the real migration with the package's docs in M0 finish / early
   M1 (one mechanical import swap across lib/ + test/ if the API is a
   re-export).
3. M0 finish: dependency & license audit; owner design review of the mock
   workspace (APK artifact `voxi-debug-apk` from CI, or `flutter build apk`).
4. M1 prep: confirm pentu.eu reachability/type from an unrestricted network;
   obtain a TeaSpeak endpoint; full review of the community protocol paper
   (ReSpeak/tsdeclarations), then start the pure-Dart transport.
