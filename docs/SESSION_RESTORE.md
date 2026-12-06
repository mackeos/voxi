# Session restore

Purpose: any future session (or a lost sandbox) can resume exactly where the
last one left off. Kept secret-free and committed. Last updated: 2026-12-06.

## Project identity

- Product name: **voxi** (the pre-approval working title is not used anywhere
  in the repository, per decision D14; re-checked on 2026-12-06 with a
  case-insensitive search over the whole tree)
- Android package id: `com.mackeos.voxi`
- Repository: `https://github.com/mackeos/voxi` — public; default branch:
  **master** — append-only pushes, no force-push, no deletions without owner
  approval. Branch protection and the repository description/topics were set
  up by the owner on 2026-12-06.
- Git identity (repo-local config): `Mackeos`
  `<29227187+mackeos@users.noreply.github.com>` — GH007 requires the noreply
  address in author/committer/tagger fields; verify before every commit/tag.
- License: MIT. Owner: Mackeos. Engineering agent works per the owner's master
  brief; the approved plan document is `voxi_Engineering_Plan_Proposal_v0.2`
  (docx/pdf, held outside the repository).

## Approved decisions

See [DECISIONS.md](DECISIONS.md) (D01–D14; D15–D18 record the owner's
direction from 2026-12-06 and the testing method of the protocol core).

## Milestone state

M0 is complete. The Flutter app shell, design tokens, the fixture-driven
channel-tree and spacer engine and Drift schema v1 are unchanged; the owner
reviewed the debug APK on 2026-12-06 and accepted the mock workspace. Open
work is tracked under M1 below.

## M1 state (branch `m1/protocol-core-and-ui`)

- [x] Protocol package `packages/ts3_protocol` — pure Dart, depends only on
  `crypto` and `pointycastle`. Implemented: packet headers, Init1 steps 0–4
  and the RSA puzzle, the `clientinitiv` and `clientek` key-exchange paths,
  AES-EAX session keys, license chains, P-256 and Ed25519 helpers, command
  parsing/building with escaping and row splitting, QuickLZ level-1
  decompression, the packet-id generation window, and a view store that turns
  server commands into a channel and client tree. Its tests are checked
  against values recorded from the implementation it was derived from and
  from independent sources (RFC 4493, RFC 6979, PyCryptodome, the original
  QuickLZ compressor).
- [ ] Connection-level tests against a loopback fake server: both
  handshake paths, the welcome sequence, acknowledgements, resending,
  fragmentation, `command()`, `disconnect()`. Start by reading
  `lib/src/connection.dart`.
- [ ] Read-only live check against a real server (see "Compatibility /
  endpoints").
- [ ] UI/UX: Identities leaves the main navigation and moves to Settings;
  a more modern design; user badges from server groups, channel groups and
  client flags; fixtures with varied channels, spacers and symbols; a
  `ServerTree.fromView(ServerView)` bridge from the live view to the
  existing tree renderer.
- [ ] App integration: connection profiles lead to a live workspace that
  reports its true status; the app depends on the package by path.
- [ ] CI job for `packages/ts3_protocol` (`dart analyze`, `dart test`).

## Compatibility / endpoints

- pentu.eu — a third-party TeamSpeak endpoint named by the owner earlier
  (D06). Read-only, conservative rates, no modifications. The address is
  intentionally NOT committed; it is held in the agent's local working notes
  (`/home/z/my-project/scripts/voxi-local-notes.md` in the workspace — not
  pushed). Not yet contacted.
- tssv.ir — a public TeaSpeak server the owner offered for testing on
  2026-12-06. The owner does not run it. Policy (D16): manual, read-only,
  low-rate checks only; a few attempts, spaced out; no automated CI traffic;
  the address is not committed to the repository. Not yet contacted — no
  live behaviour of this server is known yet.

## Credential policy

No tokens, passwords, keystores or identity exports ever enter the repository,
docs or CI logs. Owner-provided fine-grained PAT used transiently for API/push
access only. CI runs a committed-secret scan as a guardrail.

## Working outside the repository

The development sandbox has its own toolchain, kept outside the repository:
Dart SDK at `scripts/tooling/dart-sdk/dart-sdk`, pub cache at
`scripts/tooling/pub-cache`, and a Flutter SDK under `scripts/tooling/`.
Test vectors are produced by scripts in the agent's workspace
(`scripts/voxi_*.py`, `.mjs`, `.c`), never by anything inside the repository,
and only the resulting JSON under `packages/ts3_protocol/test/vectors/` is
committed. The reference implementations they run are not committed.

## Next actions (in order)

1. Loopback connection tests for `packages/ts3_protocol`.
2. Read-only live check against the TeaSpeak server the owner offered, then
   against a TeamSpeak 3 server; record server versions and any differences.
3. UI/UX pass and the app integration listed under M1 state.

## State of 2026-12-06, M1 app work

- **Branch.** `m1/protocol-core-and-ui`. The protocol core is committed; the app work of this day is committed in the commit that carries this line.
- **What is in the app.** Three areas (Connections, Workspace, Settings). Saved servers, connecting in four steps, a live read-only channel tree with spacers, badges and group names, a filter, detail sheets for a channel and a person, a connection log that is off by default, theme choice, identity section with raising on request.
- **Not done.** The workflow job for `packages/ts3_protocol` was added to `.github/workflows/checks.yml` but has not been seen green. No TeamSpeak 3 server has been tried live. The app was not yet connected to the public TeaSpeak server through its own session flow; the protocol package was.
- **Next actions.** (1) Push and read the result of the checks. (2) One read-only connection through the app to a TeamSpeak 3 server, and one to the public TeaSpeak server, to confirm what the tree shows. (3) Start M2: keeping the identity in the device keystore, switching channels, importing and exporting identities.
- **Servers contacted from this workspace.** The public TeaSpeak server the owner named, with brief read-only connections only. Its address and the address of any other server are not written into the repository.
