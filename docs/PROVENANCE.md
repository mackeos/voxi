# Provenance & sources

All sources below were opened on 2026-12-05 during the investigation that
produced the approved engineering baseline. Anything consulted later gets
appended here with the date and what was taken from it.

## Rules

- Protocol implementation is clean-room Dart, guided by the community protocol
  paper and permissively licensed implementations (MIT / Apache-2.0).
- Code under **OSL-3.0** (TSLib) or **GPL-family** licenses is read-only
  reference — never copied (decision D02 context).
- The proprietary official TeamSpeak SDK and any proprietary client code are
  excluded.
- Every borrowed idea gets a provenance note here or beside the code that uses
  it.

## Sources

- TeamSpeak Community forum, "How secure is encrypted voice chat?" —
  TeamSpeak developer statement: AES-256-EAX voice encryption, ECDH over
  ed25519 with fresh per-connection keypairs, identities via ECDSA on
  prime256v1. https://community.teamspeak.com/t/how-secure-is-encrypted-voice-chat/1166
- modzero, "Please Do Not Hack Me" (2026) — TS3 transport/packet types, Init1
  handshake, RSA proof-of-work puzzle + ECDH establishing AES-EAX, custom
  reliability layer; CVE-2026-4390 in TeamSpeak 3 server 3.13.7.
  https://modzero.com/en/blog/please-do-not-hack-me
- HoneyBBQ/teamspeak-js (GitHub + npm) — MIT client-side protocol
  implementation; ECDH, RSA puzzle, EAX, Opus codec identifiers, whisper, file
  transfer. https://github.com/HoneyBBQ/teamspeak-js
- Manevolent/ts3j — Apache-2.0 Java client library adapted from the C#
  TS3Client. https://github.com/Manevolent/ts3j
- Splamy/TS3AudioBot — OSL-3.0 headless TS3 client + TSLib (read-only
  reference). https://github.com/Splamy/TS3AudioBot
- ReSpeak/tsclientlib — Apache-2.0/MIT Rust implementation (work in
  progress); the same org publishes the community TS3 protocol paper
  (ReSpeak/tsdeclarations, `ts3protocol.md`) — identified, full review
  scheduled for M1. https://github.com/ReSpeak/tsclientlib
- TeaSpeak/TeaSpeak + TeaSpeak/TeaWeb — issue trackers/docs; protocol-chain
  configuration switch; web-client protocol differences.
  https://github.com/TeaSpeak/TeaSpeak
- TserverHQ KB, "How to create spacer channels in TeamSpeak 3" — spacer naming
  format, alignment letters, repeat-fill variant, filler styles.
  https://tserverhq.com/clients/knowledgebase/90/How-to-create-spacer-channels-in-TeamSpeak-3.html
- pub.dev — pointycastle (AES-EAX, ECDSA/prime256v1, SHA-1, ECDH; no XTEA);
  opus_flutter/opus_dart (libopus 1.3.1 loader, BSD-2-Clause, last published
  ~2 years ago — audit before adoption).
  https://pub.dev/documentation/pointycastle/latest/ , https://pub.dev/packages/opus_flutter
- Android platform documentation — foreground-service microphone type, audio
  focus. https://developer.android.com
- TypeScript reference client `@honeybbq/teamspeak` (MIT, Copyright 2026
  BBQ) — consulted 2026-12-06 for the structure of the Init1 handshake, the
  key exchange, the license chain, the command codec and the QuickLZ block
  layout. voxi's Dart code is an independent implementation; its tests compare
  against values recorded from this client. No source of it is in the
  repository.
- `@noble/curves` 2.4.0 (MIT) — consulted 2026-12-06 only to run the
  reference client in a scratch project. Not a dependency of voxi.
- QuickLZ 1.5.0, the original C compressor (GPL) — consulted 2026-12-06 only
  to compress test blocks. No QuickLZ code is in the repository; the Dart
  decoder follows the published block layout.
- PyCryptodome 3.23.0 — consulted 2026-12-06 as an independent AES-EAX
  implementation to cross-check the session encryption.
- RFC 4493, The AES-CMAC Algorithm — test vectors, 2026-12-06.
  https://www.rfc-editor.org/rfc/rfc4493
- RFC 6979, Deterministic Usage of the Digital Signature Algorithm (DSA) and
  Elliptic Curve Digital Signature Algorithm (ECDSA) — test vectors,
  2026-12-06. https://www.rfc-editor.org/rfc/rfc6979

## Notes added on 2026-12-06

- **Live server (public TeaSpeak server; its address is left out on purpose, see D16).** Observed directly on 2026-12-06 with brief, read-only connections: TeaSpeak 1.5.6 [Build: 1622017409] on Linux; 117 channels, 107 of them top-level; an identity of security level 0 was refused with `error id=519 could not validate client identity`, one of level 9 was accepted; `clientlist` with additions was answered; `channelclientlist` was refused with `error id=256 command not found`; the badge `Overwolf` was sent as `0` for ten clients and as `1` for two; two listed rows were server query clients. Spacer names seen: `[cspacer]`, `[spacer0]`, `[*spacer]`, `[rspacer]`.
- **Sample trees.** `assets/fixtures/tree_variety.json`, `tree_plain.json`, `tree_spacers.json` and `tree_deep.json` are written for this project. Every name in them is fictional; the shapes follow what the live server showed.
- **Spacer rules.** The spacer page of the TserverHQ wiki that is cited earlier in this file could not be opened again on 2026-12-06. The rules the app follows were therefore checked against the names seen live and against the examples in the fixture `tree_spacers.json`.
