# Contact types and what you can do with them

The companion radio stores every node in one contact table, and
`CMD_SEND_TXT_MSG` accepts any contact's 6-byte prefix. What the other node
does with that text depends on its firmware. These rules are from the firmware
at tag `companion-v1.19.0`, not from the companion protocol document alone.

| Type | Can chat (`TXT_TYPE_PLAIN`) | Management | Source |
| --- | --- | --- | --- |
| **Chat** (1) | Yes; plaintext message with an ACK | Contact editing, telemetry, trace, path discovery, advert path, share/export | `src/helpers/BaseChatMesh.cpp:243-267` |
| **Repeater** (2) | **No.** Text is only handled when `client->isAdmin()`; a plain chat message is dropped | Log in with the repeater password (`CMD_SEND_LOGIN`), then use the CLI transcript (`TXT_TYPE_CLI_COMMAND` = 3; replies as `TXT_TYPE_CLI_DATA` = 1); status/logout | `examples/simple_repeater/MyMesh.cpp:829-886`; `:105-159` (login/password) |
| **Room server** (3) | Only after the client has posting permission (the default guest role is ignored); a plain message becomes a room post and is ACKed | CLI only for admins; replies as `TXT_TYPE_CLI_DATA`; login/status/logout | `examples/simple_room_server/MyMesh.cpp:444-500` |
| **Sensor** (4) | **No.** Text is only handled when `from->isAdmin()` | Log in, then use the CLI transcript; telemetry | `examples/simple_sensor/SensorMesh.cpp:731-786` |
| **None / transient** (0) | Not returned by `GET_CONTACTS` (reserved anonymous-contact slots); never messaged | — | `src/helpers/BaseChatMesh.cpp:987-1003`; catalogue §0/§1 |

Signed text (`TXT_TYPE_SIGNED_PLAIN`, 2) reaches the host with the sender's
4-byte public-key prefix after the timestamp — not a signature — so the app
treats it as a claimed prefix (`src/helpers/BaseChatMesh.cpp:249`, companion
`MyMesh.cpp:537-542`).

The companion radio itself does not refuse `CMD_SEND_TXT_MSG` for a repeater or
sensor: it returns `SENT` and expects an ACK, but the far end ignores the
message. That is why the app must not offer a chat composer for them — silence
on the air would look like a failed radio.

## Contact flags

The contact flags byte is stored with the contact and written back with
`CMD_ADD_UPDATE_CONTACT`. Bits follow `src/helpers/ContactInfo.h:29-33`:

| Bit | Meaning |
| --- | --- |
| 0 | Favourite |
| 1 | Telemetry base allowed |
| 2 | Telemetry location allowed |
| 3 | Telemetry environment allowed |
| 4 | Remote CLI allowed |

The flags are preferences this client and the node use when deciding what to
send. The app shows them read-only in the contact detail and edits them in the
contact form; it never presents a flag as a cryptographic permission.

## Paths

A contact carries an encoded `out_path_len`: the low six bits are the hop
count and the high two bits are the hash size minus one. `0xFF` means unknown,
so sends flood. A known path is direct, with `hop_count` hops; `0` means direct
to the node itself (`src/MeshCore.h:22`, `src/Packet.cpp:13-29`).

Meshbase shows the encoded label (`Path: Direct · 2 hops` or
`Path: Flood (unknown)`), the raw path bytes, and the path hash size. Editing a
contact writes the path back in the full frame; a path-discovery result can be
applied with one tap, because the firmware intercepts the response without
updating the contact.

## Contact QR codes

Meshbase uses the documented MeshCore QR payload
(`meshcore://contact/add?name=<url-encoded>&public_key=<64 hex>&type=<1..4>`,
upstream `docs/qr_codes.md` and `docs/faq.md` 7.5). The QR screen has two tabs:

- **Scan** asks for camera permission, reads QR codes only, and adds a valid
  contact through `CMD_ADD_UPDATE_CONTACT` with flags 0 and an unknown out-path
  (`0xFF`), so chat floods until the radio learns a path. Channel QR codes,
  wrong schemes, missing fields, names over 31 UTF-8 bytes, malformed keys and
  types outside 1–4 are refused with a specific message and nothing is sent.
  The radio must be connected to add; the button stays disabled otherwise.
- **My QR** encodes this node's name, its full 32-byte public key and type 1
  (companion/chat). It works from the stored identity even while the radio is
  away; with no stored identity the screen says so instead of drawing a code.

The camera is used only on the Scan tab and is released when the tab is left.
A newly added contact can be updated by scanning its QR again; the app reports
"Contact added" or "Contact updated" after the radio accepts the frame.

## Sharing a contact in a conversation

`Share my LoRa contact` in a channel overflow posts the same documented contact
link (`meshcore://contact/add?name=…&public_key=…&type=1`) as ordinary channel
text via `CMD_SEND_CHANNEL_TXT_MSG` (3). There is no separate firmware
"contact card" command or payload type; the link is the interoperability
format defined by `docs/qr_codes.md` and `docs/faq.md` 7.5, and other MeshCore
clients parse it from message text. The app does **not** send a self advert,
`CMD_SHARE_CONTACT` (16), `CMD_EXPORT_CONTACT` (17) or a channel datagram for
this action.

The firmware prepends `"<node name>: "` and truncates the body to
`MAX_TEXT_LEN` (160 bytes) in `BaseChatMesh.cpp:530-550`. Before sending, the
app includes that prefix in its byte count and refuses with a specific message
rather than send a link the firmware would cut off.

Received and outgoing messages that are exactly a valid contact link render as
a contact card (node name, type and first four bytes of the public key). Tapping
a received card asks for confirmation before writing it to the radio through
`CMD_ADD_UPDATE_CONTACT` (9), because channel messages are unauthenticated and
the link carries no signature. `Share contact` on a contact's own page is
different: it asks the radio to send that contact's stored advert zero-hop
(`CMD_SHARE_CONTACT`, 16), which needs no channel message.

## In Meshbase

- **Message** appears for Chat contacts, and for a Room server only after a
  LOGIN_SUCCESS on this link. Login state is also restored after an app restart
  or reconnect by asking `CMD_HAS_CONNECTION` for every non-chat contact. The
  composer is replaced by a note otherwise. Repeaters and sensors never show
  it, including in an existing thread from the Chats list.
- **Admin tools** for repeaters, sensors and room servers live in a separate
  Admin section directly after the message/note at the top of the contact page
  and before Node tools. When this link is not logged in to the node, the
  section holds only `Log in`; status, CLI transcript, binary request,
  anonymous request and `Log out` are hidden. After the radio pushes
  `LOGIN_SUCCESS` for the node the section shows those tools with `Log out`
  instead of `Log in`. Non-admin network tools (refresh, telemetry, trace, path
  discovery, advert path, share and export) remain available while logged out
  in Node tools below. `Login` and `Logout` are never shown together.
- **Login** waits for the radio's asynchronous `LOGIN_SUCCESS`/`LOGIN_FAIL`
  push (`MyMesh.cpp:681-708`); the SENT reply only confirms the request went on
  the air. The dialog is a 15-character password field and a `Remember
  password` switch. A password is stored only after a successful login, in
  Android Keystore-backed secure storage keyed by the node's full public key,
  and prefills the next login dialog. Turning the switch off and logging in
  successfully removes the stored password. Login state is restored after a
  reconnect by `CMD_HAS_CONNECTION` (28), which does not return permissions.
- **CLI transcript** opens for repeaters, sensors and room servers from the
  Admin section once logged in. Commands are `TXT_TYPE_CLI_COMMAND`; replies
  (`TXT_TYPE_CLI_DATA`) are stored in the separate `cli:<contact id>` thread,
  not mixed into plain chat. The composer is gated on the link and on this
  session's login; the app-bar login action uses the same password dialog.
- **Contact form** adds a new contact by public key (32 bytes, with the name
  written to the radio) or edits an existing contact's node name, app-local
  name, type, flags, path bytes and hash size. The node name is written back
  to the radio through `CMD_ADD_UPDATE_CONTACT`, just like MeshCore's original
  contact table; a newer advert can replace it. The form preserves the advert
  timestamp, position and lastmod fields; the radio assigns `lastmod` itself
  on update. Contact info also offers a quick pencil for the node name.
- **Local name** is an app-only label stored with the contact. Lists and chat
  titles prefer it for readability; Contact info still shows the radio's node
  name. It is never sent to the radio.
- **Channel sender matching** uses the app-only `advertName` — the name last
  heard in an advert, saved separately from any manual contact-table rename —
  so an edited contact name still shows up in channel bubbles and previews.
  A unique matching contact's display label is the local name when set,
  otherwise the edited contact name. The sender is still marked unverified
  because channel messages carry no identity.
- **Refresh from radio** re-reads one contact by its full key
  (`CMD_GET_CONTACT_BY_KEY`), so an external advert or path change can be pulled
  in without reconnecting.
- **Telemetry** requests the node's CayenneLPP payload and shows decoded
  base/location/environment values; a format error falls back to hex rather than
  inventing fields.
- **Trace path** uses the stored path and the hash size in its flags, generates
  a random tag and auth code, and shows the hop SNRs and final SNR from the
  radio's `TRACE_DATA` push. A contact without a known path cannot be traced;
  the UI says so.
- **Path discovery** sends `CMD_SEND_PATH_DISCOVERY_REQ` and offers `Use this
  path`, which writes the returned out-path back through the contact frame.
- Repeaters, sensors and room servers also expose **status** (raw response,
  shown as text when printable, hex otherwise), **share**, **export**,
  **binary request** and **anonymous request**; the admin-gated ones are listed
  above.
- The companion protocol's push layouts and transaction rules are recorded in
  `docs/protocol.md` and the capability catalogue.

### Contact page layout

The page opens with the avatar, name, type chip, favourite chip (when set),
last-heard age and the contact's route (`ContactView.pathLabel`) beside the
age, wrapping on narrow widths. Below that, in order:

1. `Message` for chat contacts and logged-in room servers, or the existing note
   for the other types; `Delivery insights` follows for a chat contact when the
   store is available.
2. `Admin` directly after the note for repeaters, room servers and sensors
   (when a controller is present).
3. `Node tools`.
4. `Details`, with its rows in this order: Local name, Node name, Type, Last
   heard, Connection, Position (only when advertised), Flags, Path bytes (only
   when the path is known), Last modified (radio clock) and Public key.
5. The danger actions: `Reset path`, then `Remove contact` last.

Each Details row puts its label and value on one line when they fit and wraps
the value below the label when they do not. Edit and copy buttons keep 48 dp
touch targets; the captions on Path bytes, Flags and Position stay. The
favourite chip uses `context.palette.favourite` on `surfaceRaised`. `Trace
path` keeps `Icons.timeline`; `Advert path` uses `Icons.alt_route`, and
`Request status` uses `Icons.monitor_heart_outlined` so it no longer shares
`Icons.login` with `Log in`.

## Contacts list rows and swipe actions

- Each row keeps its avatar, name, type chip, favourite star, location pin and
  three-dot overflow. The type chip, location pin and favourite star (which
  uses `context.palette.favourite`) share the wrapping subtitle line with the
  status fragments: they sit on the same line as the status when they fit and
  move to the next run when they do not. Its status is:
  `Direct`, `Flood` or `Direct · N hops` from the contact's encoded
  `outPathLen` (`0xFF` means flood), then `heard 12m` / `heard 3h` from
  `lastAdvert` when a nonzero advert timestamp exists, then
  `last msg SNR +7.3 dB` only when available. The short heard age drops the
  trailing `ago` (`just now`, `Yesterday` and dates stay unchanged); the SNR
  is shown to one decimal.
- The status fragments are built as separate `Text` children of a `Wrap`
  inside the subtitle `Wrap` that also holds the type chip, pin and star, not
  one `maxLines: 1` ellipsized line. At a 360 dp phone width or a large text
  scale the SNR wraps to the next line (or inside its fragment) together with
  its dB unit, so the full `last msg SNR +X dB` label stays visible; the
  status fragments still carry one semantics label. The SNR is never
  ellipsized and an unavailable SNR is omitted rather than shown as a
  placeholder.
- The SNR comes from the newest **received** message in that contact's direct
  `contact:<id>` thread (`ChatMessageView.snr`, persisted since schema v8).
  Outbound sends are skipped. If the newest received message has no stored SNR
  (legacy row, or no received message at all), the SNR section is hidden
  rather than showing a placeholder or reusing an older value. Channel, CLI
  and radio-wide statistics are never used. The label is dB only — never dBm
  or RSSI — keeps a negative sign, and zero is a real value shown as
  `+0.0 dB`. A null or zero advert timestamp omits only the heard age.
- Swiping never dismisses the row: `Dismissible.confirmDismiss` returns false
  after running the action, so it snaps back into the list. Swiping toward
  the end (right in LTR) is **Message** for Chat contacts; it calls the same
  `_openChat` navigation as the overflow action (mark read, then the direct
  thread). Repeaters, room servers, sensors and unknown contacts have no chat
  action: the drag and snackbar explain `Chat unavailable for this contact
  type`, with no write and no navigation. Swiping toward the start (left in
  LTR) is **Favourite**, which calls the same controller `toggleFavourite`
  radio flag write and shows the same success, error or no-radio snackbar as
  the overflow. A failed or unavailable write leaves the contact, its flags
  and its messages intact.
- The swipe backgrounds carry a visible label, a tooltip and a semantics
  label. The three-dot overflow still offers Contact info, add/remove
  favourite, Message (Chat contacts only) and Reset path, so every action
  remains reachable without a gesture.

## Contacts list sorting and Share me

- The Contacts toolbar sorts by **Last heard** (`ContactView.lastAdvert`,
  sender advert timestamp), **A–Z** (display name, case-insensitive), or
  **Last modified** (`ContactView.lastmod`, the radio's contact-table
  modification clock). Unknown/missing timestamps (null or zero) always sort
  last in both directions; ties fall back to display name then id. Default:
  Last heard, descending. Selecting A–Z starts ascending; the direction button
  toggles ascending/descending. The encoded choice persists in `meta` under
  `contactsSort` (`<field>:asc|desc`); missing/corrupt values fall back to the
  default. `lastmod` is a radio clock and not a truthfully known first-added
  time, so the UI says Last modified and never invents an added timestamp.
- **Share me** opens the existing contact QR page on its **My QR** tab for the
  connected radio's identity; it is disabled when no controller/device is
  available.

## Heard devices

- **Heard** sits beside **Share me** in the Contacts toolbar and opens the
  radio-scoped advert-observation history specified in
  `docs/message-store.md` ("Heard devices"). Its scope banner reads "Shows
  adverts received while the app was connected, plus contacts saved on the
  radio; not a complete history." Rows show the claimed name/type, the
  last-heard age with its clock, the snapshot's contact route and advertised
  position (or "Not recorded"/"Not advertised"). The clock, data source and
  contact membership share one metadata line instead of a separate chip row:
  - `Heard live` — `appObserved`: this app accepted an advert push while
    connected; the age uses the phone observation clock. (This replaces both
    the old `Heard by this app` chip and the duplicate `Observed by this
    phone` source label in the Heard list; the unsaved detail page still
    labels that clock `Observed by this phone`.)
  - `Sender clock` or `Recorded on this phone` — the age for a row not
    observed live; distinct clock provenance, never merged into `Heard live`.
  - `Radio record` — `radioRetained`: the details came from (or were confirmed
    by) the radio's contact table. This is the data source, not contact
    membership, so it is kept separately from `On radio`.
  - `On radio` / `Not on radio` — `saved`: the node is (or is not) in the
    radio's current contact table.
- Radio-retained rows come from radio contacts with a nonzero advert
  timestamp; app-observed rows were accepted advert pushes while this app was
  connected. The radio does not queue advert pushes, so this is not a complete
  reception history. Advert pushes carry no RSSI/SNR and none is shown.
- A saved row opens the normal contact page, with the usual chat, telemetry
  and path tools. An unsaved snapshot (a `NEW_ADVERT`, or a heard row whose
  contact was removed or overwritten) opens a read-only details page with
  **Copy public key** and **Add to contacts** only when the snapshot has a
  name and a known type, the radio is connected, and the radio acknowledges
  the write and reports the contact back on `GET_CONTACTS`. No chat, telemetry
  or path discovery is offered for an unsaved node. `NEW_ADVERT` snapshots are
  no longer written into the contact table; they stay heard rows until the
  user adds them.
- The inbound advert path is not recorded: advert pushes do not carry it. The
  snapshot's out-path is the contact's outbound route, not the heard path.
- **Clear heard devices** deletes heard rows for this radio only; contacts,
  messages and settings stay. Radio-retained rows reappear on the next contact
  sync because the radio still holds those contacts; app-observed rows stay
  gone until another advert is accepted. Switching to a different radio
  archives and clears the heard rows with the rest of the old radio's local
  data, so rows never leak between radios.

While saving a contact, the editor locks its inputs. If the radio update succeeds but the local name fails to save, the editor keeps the draft and explains the partial save. Tapping Save again without changing radio fields retries only the local name.

## Local contact directory

Use the archive icon in Contacts to review slots and keep local snapshots.
Tap a row to add private notes or comma-separated group labels. Search by
name, label or public key. Review lists non-favourites with advert timestamps
older than 90 days, which can reflect inaccurate sender clocks.

Select contacts and confirm to copy them locally before removing them from
the radio. Each change requires a read-back and the batch stops on failure.
The radio list takes precedence over a saved snapshot. Restore from Local
only when a slot is available. Permission flags and routes are reset, and
aliases and history stay on this phone. Forget local copy deletes the saved
snapshot and notes independently of heard history and chat history.
