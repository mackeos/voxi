# Architecture

Status: approved baseline (2026-12-05). This document condenses the approved
engineering plan; the full proposal lives with the owner as
`voxi_Engineering_Plan_Proposal_v0.2`.

## Governing principle

**Reinvent the client experience, not the server model.** The server's channel
tree is authoritative: hierarchy, server-defined ordering, channel properties
(passwords, limits, type, flags), spacers, users and states, server/channel
groups and permission-dependent actions are server facts. The UI may restyle
them but may not reorder, flatten, rename, invent or drop them. Collapse state
and any other purely visual transforms are client-side only.

## Layers

| Layer | Responsibility | Technology |
|-------|----------------|------------|
| Presentation | Screens, design system, channel-tree rendering, conversations | Flutter (Dart), Material 3 baseline + custom dark-first tokens |
| Application state | Session orchestration, connection lifecycle, UI-facing state | Dart state containers (Riverpod-style) |
| Domain model | Server tree, channels, spacers, users, groups, permissions + invariants | Pure Dart, JSON-serializable for fixtures |
| Protocol stack | UDP transport + reliability, crypto chain, command codec, event parsing, identity PoW | Pure Dart on audited primitives (pointycastle); headless-testable; no Flutter imports |
| Compatibility | Per-server dialects and capability flags (TeamSpeak 3 vs TeaSpeak) | Pure Dart; explicit flags, no lowest-common-denominator hiding |
| Audio engine | Capture, playback, mixing, jitter buffer, PTT/VA, routing | Kotlin + Oboe/AAudio + libopus (JNI), Pigeon-typed bridge |
| Persistence | Profiles, bookmarks, settings, identity metadata | SQLite via Drift, typed migrations |
| Secrets | Identity private keys, server passwords | Android Keystore; no plaintext secrets in SQLite |
| Platform/lifecycle | Foreground service (microphone type), audio focus, connectivity, notifications | Kotlin; owns the native session |

## Session ownership

A foreground service (declared with the `microphone` service type) holds the
connection and audio state. Flutter can be destroyed and recreated around it;
the application-layer session controller re-attaches on every UI start. The UI
observes the session and only requests state changes — it never owns or kills
the voice session.

## Crypto facts the protocol stack relies on

- Modern handshake: RSA-based identity proof-of-work puzzle, then ECDH over
  ed25519 establishing AES-256-EAX for all subsequent traffic (voice and
  commands). Fresh ephemeral keypairs per connection.
- Identities: ECDSA keypairs on prime256v1; uid derived from the public key;
  security level is a proof-of-work measure.
- Legacy RSA/XTEA handshake: out of scope for v0.1 (decision D07). XTEA is not
  in pointycastle; if the legacy path is ever approved, it is implemented and
  validated against cross-implementation vectors.

## Spacers

Recognized by documented TeamSpeak 3 naming conventions (alignment prefixes
`l`/`c`/`r` with a unique suffix, the repeat-fill variant, and decorative
filler styles). Rendered as non-interactive separators/headings in exact server
position; raw channel data always preserved; no join affordance, no counts.
No pattern match → ordinary channel, name shown verbatim. All rules live in one
documented, fixture-tested module.

## UI conventions

Persistent voice-session bar on every screen while connected (channel, mic
state, mute/deafen, expandable panel with per-user volume, PTT/VA mode,
connection quality). Server-reported states are always distinguished from
local controls. Actions unavailable due to permissions are disabled with an
explanation where the client can know; otherwise the server's refusal is
reported clearly.

## Files added by the M1 app work on 2026-12-06

- `lib/app/services.dart`: opens the database and the preferences, owns the session controller, and remembers the theme and the default nickname.
- `lib/session/identity_store.dart`: the identity of this launch and the raising of its security level.
- `lib/session/session_controller.dart`: one connection at a time, its steps, the raising of the identity when the server asks for it, the request for everyone online, and the connection log. Tests hand it another way of opening a connection, so no network is needed.
- `lib/domain/badges.dart`, `lib/domain/spacers.dart`, `lib/domain/server_tree.dart`: what the server sent, turned into what the tree shows. A spacer is still a channel; its tag is only interpreted for drawing.
- `lib/presentation/connections/`, `lib/presentation/workspace/`, `lib/presentation/settings/`: the three areas of the app.
- `lib/persistence/stores.dart`: saved servers, bookmarks, display preferences.
