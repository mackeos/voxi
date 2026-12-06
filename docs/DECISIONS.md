# Decision record

All decisions below were proposed by the engineering agent and approved by the
owner on **2026-12-05**. To change an approved outcome, append a superseding
entry with date and rationale — never edit an approved row in place.

| ID | Decision | Approved outcome |
|----|----------|------------------|
| D01 | Architecture & milestone plan (M0–M5) | Approved as the working baseline |
| D02 | Project license | **MIT** |
| D03 | Minimum supported Android version | **API 26 (Android 8.0)** |
| D04 | Product name & package id | **voxi** / `com.mackeos.voxi` (renamed from the pre-approval working title; see D14) |
| D05 | Default branch | **master** (kept; owner choice) |
| D06 | Test server provisioning | Owner provided **pentu.eu** — a third-party server the owner uses personally and does not administer. Usage is read-only and rate-conservative; the address is intentionally **not committed** to this public repository (see COMPATIBILITY.md). A TeaSpeak endpoint is still needed. |
| D07 | Legacy handshake support (pre-3.1-era servers, RSA/XTEA) | Skipped for v0.1; modern ECDH / AES-EAX chain only |
| D08 | Legacy codec support (CELT, Speex) | Skipped for v0.1; explicit unsupported-codec messaging |
| D09 | File transfer (avatars, icons) timing | Deferred to post-v0.1.0 |
| D10 | Versioning | `vX.Y.Z+build`; tags annotated, only after owner confirmation |
| D11 | Post-v0.1.0 scope addition | TeaSpeak **video & screen sharing** (receive-first), gated by capability flags |
| D12 | Repository naming | *Superseded by D13* |
| D13 | Repository rename (supersedes D12) | Owner renamed the repository to **`mackeos/voxi`** on 2026-12-05; the previous URL redirects automatically |
| D14 | Removal of the pre-approval working title (2026-12-06, owner instruction) | The owner asked that every mention of the former working title be removed from the repository. The name was removed from all tracked files on 2026-12-06 (D04 and D13 above were redacted to "the former working title" for this reason only; their outcomes are unchanged). Git history was **not** rewritten: that needs a force-push, which branch protection forbids and which would break existing clones; the owner can request a history rewrite separately. |
| D15 | Protocol core tested against recorded reference values (2026-12-06) | Every unit of `packages/ts3_protocol` is tested against values recorded from the implementation it was derived from, and against independent sources (RFC 4493, RFC 6979, PyCryptodome, the original QuickLZ 1.5.0 compressor). The recorded values live in the repository; the scripts and reference implementations that produce them stay outside it. Four defects were found this way before any live contact: an Init1 step length, ephemeral license blocks read as zero-length, the expanded key exchange hashing the shared secret twice, and an end-of-block error in the QuickLZ port. |
| D16 | Servers the owner does not run (2026-12-06) | A public server the owner offered for testing (a TeaSpeak server) may be used for manual, read-only, low-rate checks of the client: a few attempts, spaced out. Never for automated CI traffic; its address is not committed; nothing is assumed about its availability. Status: not contacted yet. |
| D17 | Navigation: Identities leaves the main navigation (2026-12-06, owner instruction) | Identities is a settings concern, not a main destination. The main navigation will have three destinations and Settings will host identities. Status: decided, not implemented — the app currently still shows four destinations. |
| D18 | Real servers look different from the fixtures (2026-12-06, owner review) | Channel and spacer names are rendered verbatim, including symbols and emoji; servers without spacers are normal; users carry badges that come from server groups, channel groups and client flags. The tree model and the fixtures will cover these cases. Status: not implemented. |
