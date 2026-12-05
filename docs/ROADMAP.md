# Roadmap

Approved 2026-12-05 (decision record D01, D10, D11). No calendar dates —
iteration sizes are set with the owner as real velocity becomes known.

## M0 progress

- [x] Repository bootstrap (license, docs set, templates, CI)
- [x] Flutter app shell and navigation (four approved areas, dark-first)
- [x] Design tokens and first core components (honesty status labels)
- [x] Channel-tree + spacer rendering engine driven by JSON fixtures
- [x] Drift schema v1 (profiles, bookmarks, display prefs, identity metadata)
- [ ] Dependency & license audit
- [ ] Installable APK review + design review with owner

## Milestones

| Milestone | Scope | Deliverable & validation |
|-----------|-------|--------------------------|
| **M0** — Foundations & product skeleton | Repository bootstrap (this commit); Flutter app shell and navigation; design tokens and core components; channel-tree + spacer rendering engine driven by JSON fixtures; Drift schema v1; dependency & license audit | Installable APK with clearly labeled mock workspace; widget tests over fixture trees; CI green; design review with owner |
| **M1** — Protocol core | Pure-Dart transport, reliability, crypto chain, command codec, event parsing; minimal identity generation; read-only live sync against a real TeamSpeak 3 server; handshake spike incl. TeaSpeak variants | Alpha APK that browses a real server (labeled: no voice, no channel switching); conformance fixtures; server versions recorded |
| **M2** — Interactive client | Channel join/switch; local mute/deafen/volume; channel & private messages; permission-aware actions; bookmark editing; identity import/export (Keystore) | Alpha APK for text-level operation on TeamSpeak 3; identity round-trip tests; permission behavior documented |
| **M3** — Voice engine | Native audio (Oboe + libopus): capture, playback, jitter buffer, mixing; PTT & voice activation; microphone-type foreground service; audio focus; Bluetooth/wired routing; per-user volume | Voice verified on real TeamSpeak 3 servers with multiple participants; device-matrix report; background-session validation |
| **M4** — Compatibility & resilience | TeaSpeak pass + difference register; reconnection & flood handling; Android lifecycle matrix; notifications; settings completion | Interop matrix TS3 vs TeaSpeak with versions; resilience report; differences handled via capability flags |
| **M5** — Release engineering | Signed release pipeline with SHA-256 checksums; honest release notes; documentation set (contribution guide, security policy) | v0.1.0+1 tag and GitHub release (scope/version pre-approved, D10) |

## Post-v0.1.0 backlog (priority order)

1. **TeaSpeak video & screen sharing** (D11) — receive-first, then sending
   (camera → screen). TeaSpeak-specific; capability-flagged.
2. **File transfer** for avatars and icons (D09).
3. Revisit **legacy codec decoding** (D08) and the **legacy handshake** (D07)
   if real-server data justifies them.
4. TeamSpeak 6 — out of scope unless the owner explicitly expands it.
