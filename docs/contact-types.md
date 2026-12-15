# Contact types and what you can do with them

The companion radio stores every node in one contact table, and
`CMD_SEND_TXT_MSG` accepts any contact's 6-byte prefix. What the other node
does with that text depends on its firmware. These rules are from the firmware
at tag `companion-v1.19.0`, not from the companion protocol document alone.

| Type | Can chat (`TXT_TYPE_PLAIN`) | Management | Source |
| --- | --- | --- | --- |
| **Chat** (1) | Yes; plaintext message with an ACK | — | `src/helpers/BaseChatMesh.cpp:243-267` |
| **Repeater** (2) | **No.** Text is only handled when `client->isAdmin()`; a plain chat message is dropped | Log in with the repeater password (`CMD_SEND_LOGIN`), then send CLI commands (`TXT_TYPE_CLI_COMMAND` = 3 or `TXT_TYPE_CLI_DATA` = 1); replies return as `TXT_TYPE_CLI_DATA` | `examples/simple_repeater/MyMesh.cpp:829-886`; `examples/simple_repeater/MyMesh.cpp:105-159` (login/password) |
| **Room server** (3) | Only after the client has posting permission (the default guest role is ignored); a plain message becomes a room post and is ACKed | CLI only for admins; replies as `TXT_TYPE_CLI_DATA` | `examples/simple_room_server/MyMesh.cpp:444-500` |
| **Sensor** (4) | **No.** Text is only handled when `from->isAdmin()` | Log in, then send CLI commands; replies as `TXT_TYPE_CLI_DATA` | `examples/simple_sensor/SensorMesh.cpp:731-786` |
| **None / transient** (0) | Not returned by `GET_CONTACTS` (reserved anonymous-contact slots); never messaged | — | `src/helpers/BaseChatMesh.cpp:987-1003`; catalogue §0/§1 |

Signed text (`TXT_TYPE_SIGNED_PLAIN`, 2) reaches the host with the sender's
4-byte public-key prefix after the timestamp — not a signature — so the app
treats it as a claimed prefix (`src/helpers/BaseChatMesh.cpp:249`, companion
`MyMesh.cpp:537-542`).

The companion radio itself does not refuse `CMD_SEND_TXT_MSG` for a repeater or
sensor: it returns `SENT` and expects an ACK, but the far end ignores the
message. That is why the app must not offer a chat composer for them — silence
on the air would look like a failed radio.

## In Meshbase

- **Message** appears for Chat contacts, and for a Room server only after a LOGIN_SUCCESS on this link (login state is kept per session; clear on disconnect/logout). The composer is replaced by a note otherwise. Repeaters and sensors never show it, including in an existing thread from the Chats list.
- Repeaters and sensors show a note instead, plus the node tools:
  **Log in**, **Log out**, **Request status**, and **Send CLI command**
  (`TXT_TYPE_CLI_COMMAND`).
- Replies from the remote CLI arrive as contact messages with
  `TXT_TYPE_CLI_DATA`; they are stored in that contact's thread like any other
  message, so the conversation row appears once a reply exists.
- The companion protocol's push layouts and transaction rules are recorded in
  `docs/protocol.md` and the capability catalogue.
