# Meshbase

Meshbase is a client for **MeshCore**, a long-range mesh radio network for
off-grid messaging. This context is the phone-side client: it drives one
**companion radio** over Bluetooth and presents the network as chats, contacts,
a map and device settings.

## Language

**MeshCore**:
A mesh radio network of low-power nodes that relay each other's packets, plus
the firmware and companion protocol that implement it.
_Avoid_: mesh network, radio app, the mesh

**Node**:
One radio on the mesh, identified by a one-byte ID derived from its public key.
_Avoid_: device, peer, unit

**Companion radio**:
A **node** running companion firmware, which exposes the host protocol over
Bluetooth, USB or TCP so a phone app can drive it.
_Avoid_: the radio, the dongle, hardware

**Advert**:
A signed announcement a **node** broadcasts periodically, carrying its public
key, name, node type and optional position.
_Avoid_: beacon, broadcast, discovery packet

**Contact**:
A **node** the user has added, with its public key, name, type, route and last
**advert**.
_Avoid_: peer, friend, entry

**Contact type**:
What a **node** does on the mesh: chat client, **repeater**, **room server** or
**sensor**.

**Repeater**:
A **node** whose job is forwarding other nodes' traffic rather than
conversing.
_Avoid_: relay, bridge, router

**Room server**:
A **node** that stores and serves messages for a group of clients connecting to
it.

**Sensor**:
A **node** that reports telemetry rather than carrying conversations.

**Channel**:
A group conversation identified by a shared 16-byte pre-shared key, where the
key's hash addresses the messages.
_Avoid_: group, room, hashtag channel

**Pre-shared key (PSK)**:
The 16-byte secret that defines a **channel**; anyone holding it can write to
the channel.

**Group message**:
A message sent to a **channel**. It is unauthenticated: the sender's name is
claimed, not proven.
_Avoid_: channel message, public message

**Direct message**:
A message addressed to one **contact**'s public key, acknowledged and routed
hop by hop.
_Avoid_: DM, private message, whisper

**Path**:
The ordered list of node hashes a **direct message** travels through to reach a
**contact**. An unknown or empty **path** means the message is **flooded**.
_Avoid_: route, chain, hops list

**Hop**:
One **node** a message passes through on its way, bounded by the network's hop
limit.

**Flood**:
Broadcasting a message through the whole mesh because its **path** is unknown
or it is a **group message**.
_Avoid_: broadcast, blast, spray

**Pending message**:
An inbound or outbound message the app has queued for the **companion radio**,
since the radio itself keeps almost nothing.

**Contact QR**:
The documented `meshcore://contact/add?name=…&public_key=…&type=…` link shown
as a QR code for sharing one **contact**, or scanned to add one. Channel QR
codes use a different path and are not accepted by the contact scanner.
_Avoid_: invite code, friend code

**Contact card**:
A **contact QR** link sent as a plain channel message and rendered as a card
in the thread. Other MeshCore clients can read the same link from the text.
Tapping a received card asks for confirmation before adding it, because
channel messages are unsigned.
_Avoid_: contact packet, vCard

**Telemetry**:
Measurements a **sensor** node reports, such as battery, voltage or
temperature.
_Avoid_: metrics, stats

**LoRa nearby scan**:
An on-demand, zero-hop control-data discovery request that listens for 12
seconds. Its reply reports the responder's node type and remote SNR; the
companion radio's push adds local SNR/RSSI. It is not Bluetooth scanning and
needs no location permission.
_Avoid_: BLE scan, device discovery, location scan

**Answered scan**:
The nodes that sent a `DISCOVER_RESP` matching this scan session's random tag.
At the pinned firmware only **repeater** and **sensor** nodes implement the
responder; a reply proves only that the node answered this request.
_Avoid_: found nodes, nearby devices

**Recently heard**:
Saved **contacts** with a last **advert** timestamp, newest first, excluding
nodes that answered the current scan. These nodes were heard through adverts
and did not necessarily answer the live request.
_Avoid_: recent scan results, live answers

**Attempt**:
The retry counter carried in a **direct message**'s attempt byte. Attempts
above 3 append an extra byte to the plaintext and reduce the text limit to 158
bytes.
_Avoid_: retry count, sequence number

**Thread key**:
The app-side identity of one conversation: `channel:<slot>`, `contact:<contact
id>` or `cli:<contact id>`.
_Avoid_: room id, conversation id

**CLI transcript**:
The per-node conversation for **repeaters**, **sensors** and **room servers**:
commands sent as `TXT_TYPE_CLI_COMMAND` and replies received as
`TXT_TYPE_CLI_DATA`, kept apart from plain chat.
_Avoid_: terminal log, shell

**Path hash mode**:
The global size of a **hop** hash in a **path** (1, 2 or 3 bytes), stored on the
companion radio and surfaced in `DEVICE_INFO`.
_Avoid_: route format

**Flood scope**:
The region name/key that limits a **flood** send. The **companion radio** keeps
a persisted default; a session-only override can use its own 16-byte key or
send unscoped.
_Avoid_: region, area

**Claimed name**:
The sender name inside a **group message**. It is supplied by the sender and
not authenticated, so the app labels it as claimed.
_Avoid_: verified sender, identity

**Mention**:
MeshCore Open's client-only text convention for addressing someone in a
**group message**: `@[Name]` anywhere, or plain `@Name` at a word boundary.
MeshCore firmware has no mention field, and the claimed sender and body are
not authenticated, so a mention is an approximate local text match, not
identity proof.
_Avoid_: tagged user, verified mention

**Mentions only**:
A local per-**channel** notification mode that shows a notification only when
the untrusted message body contains `@[local node name]` or a boundary-limited
plain `@local node name`, case-insensitively. It is an approximate text match
and spoofable, not proof of address or identity; it does not change unread
counts or the stored message.
_Avoid_: mention alert, verified mention

**Radio activity**:
The app's capped, in-memory log of asynchronous pushes from the radio:
telemetry, trace, status, binary, path discovery, raw/control/log-RX frames,
adverts and contact changes.
_Avoid_: system log, debug log

**Signal Info**:
The reusable diagnostic sheet that keeps three readings apart: phone↔radio
BLE link RSSI, the companion radio's latest radio-wide LoRa RF stats and its
battery voltage. It is not one combined signal score.
_Avoid_: signal meter, link quality score, contact signal

**Main-tab toolbar**:
The shared top-right actions on Chats, Contacts, Map and Settings only: an
always-present advert three-dot menu plus an optional, ordered subset of
Bluetooth, Signal Info and LoRa scan icons configured in Settings → App.
_Avoid_: app-wide toolbar, tab menu, overflow menu

**BLE link RSSI**:
The received signal strength of the Bluetooth connection between the phone and
the companion radio, read from the connected peripheral. It is not a LoRa RF
measurement, not per contact and not a hop SNR.
_Avoid_: LoRa RSSI, per-contact signal

**Reconnect**:
Automatic recovery of a dropped **companion radio** link with exponential
backoff. An explicit disconnect stops it.
_Avoid_: retry loop, auto-pair

**Local notification**:
A per-conversation Android notification shown when an inbound message arrives
while its thread is not on screen. It proves only that a frame reached the app,
not delivery or read state.
_Avoid_: push notification, alert
