# Decision record

All decisions below were proposed by the engineering agent and approved by the
owner on **2026-12-05**. To change an approved outcome, append a superseding
entry with date and rationale — never edit an approved row in place.

| ID | Decision | Approved outcome |
|----|----------|------------------|
| D01 | Architecture & milestone plan (M0–M5) | Approved as the working baseline |
| D02 | Project license | **MIT** |
| D03 | Minimum supported Android version | **API 26 (Android 8.0)** |
| D04 | Product name & package id | **voxi** / `com.mackeos.voxi` (renamed from working title TeamGap3 at approval) |
| D05 | Default branch | **master** (kept; owner choice) |
| D06 | Test server provisioning | Owner provided **pentu.eu** — a third-party server the owner uses personally and does not administer. Usage is read-only and rate-conservative; the address is intentionally **not committed** to this public repository (see COMPATIBILITY.md). A TeaSpeak endpoint is still needed. |
| D07 | Legacy handshake support (pre-3.1-era servers, RSA/XTEA) | Skipped for v0.1; modern ECDH / AES-EAX chain only |
| D08 | Legacy codec support (CELT, Speex) | Skipped for v0.1; explicit unsupported-codec messaging |
| D09 | File transfer (avatars, icons) timing | Deferred to post-v0.1.0 |
| D10 | Versioning | `vX.Y.Z+build`; tags annotated, only after owner confirmation |
| D11 | Post-v0.1.0 scope addition | TeaSpeak **video & screen sharing** (receive-first), gated by capability flags |
| D12 | Repository naming | *Superseded by D13* |
| D13 | Repository rename (supersedes D12) | Owner renamed the repository to **`mackeos/voxi`** on 2026-12-05; the old `TeamGap3` URL redirects automatically |
