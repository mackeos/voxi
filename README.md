# voxi

**voxi** is an independent, open-source Android voice client for existing
TeamSpeak 3 and TeaSpeak servers. It is unofficial and unaffiliated: no
TeamSpeak Systems code, branding or SDK, no mandatory backend, no telemetry.
Product name: **voxi** (Android package id `com.mackeos.voxi`).

The central product principle: **reinvent the client experience, not the
server model.** The server's channel tree — hierarchy, ordering, spacers,
users, groups and permissions — is authoritative and rendered faithfully.

## Status

Pre-alpha — milestone **M0 (foundations)** complete and reviewed by the
owner on 2026-12-06; milestone **M1 (protocol core)** is in progress. The
pure-Dart protocol package (`packages/ts3_protocol`) is in the repository and
its unit tests check it against recorded reference values, but it is not yet
connected to the app. The app skeleton is in
the repository: Flutter app shell with the four approved areas, the dark-first
design token system, the fixture-driven channel-tree and spacer rendering
engine, and persistence schema v1 (Drift). Tests cover the spacer rules, the
tree parser, the tree renderer and the schema; CI runs `flutter analyze` +
`flutter test` and builds a debug APK artifact (`voxi-debug-apk`). There is
**no server connection yet** — the protocol core lands in M1 and voice in M3.
Every feature is reported with an explicit status — *implemented and tested*,
*partially implemented*, *mocked*, *placeholder* — nothing in between. The
workspace screen you will see is clearly labeled **mocked**; the other three
areas are labeled **placeholder**.

## Documents

- [Roadmap (M0–M5 + post-v0.1.0)](docs/ROADMAP.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Compatibility strategy (TeamSpeak 3 / TeaSpeak)](docs/COMPATIBILITY.md)
- [Decision record](docs/DECISIONS.md)
- [Provenance & sources](docs/PROVENANCE.md)
- [Session restore notes](docs/SESSION_RESTORE.md)

## Approved baseline (summary)

- Android-first: Flutter UI, pure-Dart protocol stack, native Kotlin/Oboe +
  libopus audio engine, microphone-type foreground service owning the voice
  session.
- Compatibility targets: TeamSpeak 3 (3.13.x-era) and TeaSpeak; TeamSpeak 6 is
  out of scope unless the owner expands it.
- Post-v0.1.0 roadmap: TeaSpeak video and screen sharing (receive-first),
  file transfer for avatars/icons.
- Minimum Android: API 26 (Android 8.0). Versioning: `vX.Y.Z+build`.
- License: MIT — see [LICENSE](LICENSE).

## Contributing & security

Issue and pull-request templates are in place; the full contribution guide and
security policy arrive with the M5 documentation set. Never commit secrets,
tokens, keystores, signing files or identity exports — pull requests must pass
the status-honesty checklist in the PR template.

## License

MIT — see [LICENSE](LICENSE).

## Milestone M1, progress of 2026-12-06

- The app has three areas: **Connections**, **Workspace** and **Settings**. The identity is a section of Settings.
- Not connected, the Workspace shows sample trees in the shape of real servers, each marked as mocked.
- Connected, the Workspace shows the channel tree of the server as it is now: spacers in every style the server uses, symbols in names, who is where, badges and group names. This is read-only: there is no voice and no channel switching in this milestone.
- A server that refuses the identity of this client is answered with a stronger identity, automatically.
- Checked live against a public TeaSpeak server (TeaSpeak 1.5.6). A TeamSpeak 3 server has not been tried live yet.
