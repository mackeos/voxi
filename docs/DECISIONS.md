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

## Decisions of the M1 app work, 2026-12-06

These rows add to the decisions above. None of them changes an earlier row.

| # | Decision | Why | Status |
| --- | --- | --- | --- |
| D19 | The app has three areas: Connections, Workspace and Settings. It starts on the Workspace. The identity is a section of Settings. | The owner asked for identities to leave the main navigation. The channel tree is what the app is for; an identity is looked at rarely. | implemented and tested |
| D20 | Not connected, the Workspace shows sample trees in the shape of real servers, each marked with the status "mocked". | A new user sees at once what the app shows, and nothing pretends to be live. | implemented and tested |
| D21 | Connecting is shown as four steps (contacting the server, securing the connection, joining, loading the channel list). A failure is given as one sentence, with a button to try again. | A handshake takes seconds and fails in several ways. A blank or turning screen gives the user nothing to act on. | implemented and tested |
| D22 | When the server refuses the identity (error 519), the app raises the identity's security level to 8, then 16, then 24, and connects again. Settings offers raising it by hand to 8, then 16. | The public TeaSpeak server refused an identity of level 0 and accepted one of level 9. | implemented and tested against a stand-in |
| D23 | When the live tree appears, the channel the app's own client is in is highlighted and scrolled into view. The list builds only the rows on screen, so the row is first reached by an estimate of its position (44 pixels a row) and then placed exactly. | A public server was seen with 117 channels. The user should see their own place at once. | implemented and tested |
| D24 | A connection the server ends after it was up is shown as a failure: "The server closed the connection." | A tree that has stopped updating would be wrong without saying so. | implemented and tested |
| D25 | The connection log is off by default. It names each row the server sends by its name and its field names, never by the values. | The rows carry other people's names, countries and groups. | implemented and tested |
| D26 | The theme (system, dark, light) and the default nickname for new servers are kept on the device. | Two settings a user expects to be kept. | implemented and tested |
| D27 | Group icons are not shown. Group names are shown as tags, at most three of them, then "+N". | Icons arrive over the file transfer, which is deferred to a later milestone. | partially implemented |
| D28 | A badge is shown only when its value is not `0`; its name is shown as the server spells it. | The server sent `Overwolf=0` for clients that do not carry the badge. How several badges are separated inside one string was not seen on that server and is assumed to be a comma. | implemented; one badge seen live |
| D29 | A channel is a spacer when its name starts with a tag of the form `[...spacer...]`, with or without an alignment letter and with or without a number. Every other name stays a channel, shown verbatim. | Names seen live: `[cspacer]`, `[spacer0]`, `[*spacer]`, `[rspacer]`. An unknown tag must not be hidden. | implemented and tested |
| D30 | People in a channel are listed in the order of their client id. Server query clients are not shown and are not counted. | The server gives no order for them, so the app does not invent one beyond the id. Two rows on the public server were query clients. | implemented and tested |
| D31 | The app asks once for everyone online (`clientlist` with additions). If the server answers with an error, the Workspace says that only the people of the joined channel, and everyone who moves, are shown. | `channelclientlist` was refused on the public server ("command not found"), so asking channel by channel is not a working way around it. | implemented and tested |
| D32 | The identity lives in memory for one launch; a new one is made at every launch. | Keeping it on the device, and importing and exporting, need the device keystore work of M2. | partially implemented |
| D33 | The sample trees are read through one replaceable function, so that widget tests read them from disk. | The asset bundle does not answer under the fake time of a widget test. | implemented |
