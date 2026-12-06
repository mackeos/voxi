# Roadmap

Approved 2026-12-05 (decision record D01, D10, D11). No calendar dates —
iteration sizes are set with the owner as real velocity becomes known.

## M0 progress

- [x] Repository bootstrap (license, docs set, templates, CI)
- [x] Flutter app shell and navigation (four approved areas, dark-first)
- [x] Design tokens and first core components (honesty status labels)
- [x] Channel-tree + spacer rendering engine driven by JSON fixtures
- [x] Drift schema v1 (profiles, bookmarks, display prefs, identity metadata)
- [x] Dependency & license audit (2026-12-06: pointycastle 4.0.0, crypto 3.0.8,
  drift 2.35.4, sqlite3_flutter_libs `<0.6.0`, flutter_lints 6.0.0, lints 6.1.0,
  test 1.33.0)
- [x] Installable APK review + design review with owner (2026-12-06: the mock
  workspace was accepted; findings for M1 are that real servers differ in
  channels, spacers, symbols and user badges, that the design should become
  more modern, and that Identities does not belong in the main navigation)

## M1 progress

- [x] Pure-Dart protocol package (`packages/ts3_protocol`): packet format,
  Init1 handshake and puzzle, both key-exchange paths, AES-EAX session
  encryption, license chain, command codec with escaping and row splitting,
  QuickLZ level-1 decompression, packet-id generation window, and a view
  store that turns server commands into a channel and client tree — covered
  by unit tests checked against recorded reference values
- [x] Minimal identity generation (P-256 key, unique id, security level,
  improving a key to a required level)
- [ ] Connection-level tests against a loopback fake server (handshake paths,
  welcome sequence, acknowledgements, resending, fragmentation)
- [ ] Read-only live sync against a real server, including a TeaSpeak
  handshake spike
- [ ] UI/UX: three destinations in the main navigation (Identities moves to
  Settings), a more modern design, user badges, fixtures that show servers
  with different channels, spacers and symbols
- [ ] App integration: connection profiles lead to a live workspace that
  reports its true status
- [ ] Alpha APK that browses a real server (labeled: no voice, no channel
  switching)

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

## Progress of M1 recorded on 2026-12-06

- Done: the protocol core as a separate Dart package with tests checked against reference answers; a live read-only sync; the Flutter app with three areas, saved servers, connecting in steps, a live channel tree in the server's own shape, and honest status labels throughout.
- Still open in M1: the checks of the repository running green with the new job for the protocol package; a live check against a TeamSpeak 3 server; the alpha build for this milestone.
