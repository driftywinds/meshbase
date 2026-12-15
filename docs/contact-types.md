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

## In Meshbase

- **Message** appears for Chat contacts, and for a Room server only after a
  LOGIN_SUCCESS on this link. Login state is also restored after an app restart
  or reconnect by asking `CMD_HAS_CONNECTION` for every non-chat contact. The
  composer is replaced by a note otherwise. Repeaters and sensors never show
  it, including in an existing thread from the Chats list.
- **CLI transcript** opens for repeaters, sensors and room servers. Commands are
  `TXT_TYPE_CLI_COMMAND`; replies (`TXT_TYPE_CLI_DATA`) are stored in the
  separate `cli:<contact id>` thread, not mixed into plain chat. The composer is
  gated on the link and on this session's login.
- **Contact form** adds by public key (32 bytes) or edits an existing contact:
  name, type, flags, path bytes and hash size. It preserves the advert
  timestamp, position and lastmod fields; the radio assigns `lastmod` itself on
  update.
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
  shown as text when printable, hex otherwise), **login/logout**, **share**,
  **export**, **binary request** and **anonymous request**.
- The companion protocol's push layouts and transaction rules are recorded in
  `docs/protocol.md` and the capability catalogue.
