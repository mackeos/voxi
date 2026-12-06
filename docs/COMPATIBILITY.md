# Compatibility strategy

Targets: **TeamSpeak 3** (3.13.x-era servers) and **TeaSpeak** (current
release). Support for one is never assumed for the other; behavior is verified
against real servers and differences are recorded here. TeamSpeak 6 is out of
scope unless the owner expands it (decision record D01/D11 context).

## Method

1. **Fixture corpus** — representative server trees captured as JSON (deep
   nesting, custom ordering, spacer styles and positions, password channels,
   permanent/semi-permanent/temporary channels, varied limits and groups).
   These drive the renderer's tests and stay the regression baseline.
2. **Protocol conformance** — headless mock-server harness for CI, live
   servers for truth. Crypto pinned with cross-implementation golden vectors
   generated from the MIT-licensed TypeScript reference.
3. **Interop matrix** — every claim recorded with server implementation,
   version and date. Table below starts empty on purpose.

## Interop results

| Date | Server | Version | Scope tested | Result | Notes |
|------|--------|---------|--------------|--------|-------|
| — | — | — | — | — | no live-server tests run yet |

## Test endpoints policy

- The owner provided one personal-use community server (decision D06). It is
  third-party: the owner does not administer it. Rules: **read-only** usage
  (connect, browse, listen), no channel/spacer creation, conservative
  connection rates, no load, no availability expectations.
- The endpoint address is deliberately **not committed** to this public
  repository — publishing a third-party server's address would invite
  connections its administrators never agreed to. The address is held in the
  engineering agent's local working notes and is used from owner-authorized
  environments.
- The sandbox probe (2026-12-05) was inconclusive: outbound connections to the
  endpoint's service ports are blocked in the development sandbox and the
  domain resolves through a CDN, so server type and ports are **unverified**
  until the first connection from an unrestricted environment.
- A **TeaSpeak endpoint** is still needed (owner-hosted or approved
  self-hosting) before the M4 compatibility pass.

## Known difference areas to verify (M1/M4)

- Protocol chain variants (TeaSpeak config exposes older/newer protocol
  switches; the web-client protocol differs from the native one).
- Command/event and property surface, MOTD/welcome behavior, flood-control
  thresholds and ban behavior under reconnect storms.
- Spacer handling and channel property behavior.
- Permission check visibility (what a client can pre-check locally vs must
  attempt and observe).

## TeaSpeak video & screen sharing (post-v0.1.0, decision D11)

TeaSpeak implements camera and screen transmission over its own RTC
extensions. Planned sequence: receive-first (decode + render in the TeaSpeak
dialect), then sending (camera, then screen). Gated by capability flags — on a
TeamSpeak 3 server these features do not appear in the UI. Same honest-status
reporting as every other feature.

## Interop notes added on 2026-12-06

| Server | Version | Platform | Date | What worked | What did not work |
| --- | --- | --- | --- | --- | --- |
| TeaSpeak | 1.5.6 [Build: 1622017409] | Linux | 2026-12-06 | Joining with an identity of security level 9; the channel tree (117 channels); the list of everyone online; badges of clients that carry one | Identity of level 0 refused (`error id=519`); `channelclientlist` refused (`error id=256 command not found`) |
| TeamSpeak 3 | not tested live | none | none | nothing recorded yet | The protocol core is written against the published TeamSpeak 3 command set and is covered by tests with recorded answers, but no live TeamSpeak 3 server has been tried. |
