# voxi

**voxi** is an independent, open-source Android voice client for existing
TeamSpeak 3 and TeaSpeak servers. It is unofficial and unaffiliated: no
TeamSpeak Systems code, branding or SDK, no mandatory backend, no telemetry.
The product was previously developed under the working title `TeamGap3`; the
owner renamed the repository to `mackeos/voxi` on 2026-12-05. Product name:
**voxi** (Android package id `com.mackeos.voxi`).

The central product principle: **reinvent the client experience, not the
server model.** The server's channel tree — hierarchy, ordering, spacers,
users, groups and permissions — is authoritative and rendered faithfully.

## Status

Pre-alpha — milestone **M0 (foundations)** in progress. There is no
application code in the repository yet; the engineering plan and the approved
decision baseline live in [`docs/`](docs/). Every feature will be reported
with an explicit status — *implemented and tested*, *partially implemented*,
*mocked* — nothing in between.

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
