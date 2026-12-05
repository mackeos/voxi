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
- [ ] M0: Flutter app shell + navigation — not started; **note: no
      Flutter/Dart/Android SDK in the development sandbox**, builds must go
      through GitHub Actions (or the owner installs tooling locally)
- [ ] M0: design tokens + core components — not started
- [ ] M0: channel-tree + spacer rendering engine with JSON fixtures — not
      started
- [ ] M0: Drift schema v1 — not started
- [ ] M0: dependency & license audit — not started (opus_flutter/opus_dart
      recency flagged; pointycastle covers AES-EAX/ECDSA/SHA-1/ECDH, no XTEA)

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
2. Continue M0: Flutter app shell, design tokens, fixture-driven tree/spacer
   engine, Drift schema v1, dependency audit.
3. M1 prep: confirm pentu.eu reachability/type from an unrestricted network;
   obtain a TeaSpeak endpoint.
