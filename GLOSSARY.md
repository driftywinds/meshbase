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

**Telemetry**:
Measurements a **sensor** node reports, such as battery, voltage or
temperature.
_Avoid_: metrics, stats
