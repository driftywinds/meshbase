---
title: "Signing, binary requests and packet tools"
description: "Choose the correct advanced tool for signing bytes or sending a structured payload."
sidebar: { order: 4 }
---

Use these controls when you already have a documented data format for the receiving application. For ordinary messages use Chats. For sensor readings use [Request telemetry](/telemetry/readings/).

**Settings → MeshCore → Diagnostics → Advanced tools** contains **Sign data**, **Self telemetry** and the three raw send actions. Contact requests and channel data open from the intended recipient instead.

:::caution
In a send workflow, **Save** on the final input can transmit immediately. The keyboard's Done action can submit a raw hex field too. Cancel if the format or destination is uncertain. The app checks byte counts and some structural rules. It cannot determine what the receiver will do with your data.
:::

![Advanced tools menu with signing, self telemetry and raw send actions](/screens/advanced.webp)

*Choose Self telemetry to read the connected companion’s sensors without preparing a packet.*

## Prepare hexadecimal input

Each byte needs two digits from `0–9` and `A–F`. In the advanced hex fields, spaces and line breaks are ignored. For example, `41 42` represents two bytes, the ASCII letters AB. Typing `414` leaves one incomplete byte. Omit prefixes like `0x` and separators like commas. Check the byte counter before submitting.

A companion frame can hold 176 bytes including its command byte. Other fields such as a route, priority or destination consume part of that space. A correctly sized frame can still be rejected by firmware or the receiving application.

## Sign data on the companion

1. Check the connected radio's identity. Choose **Sign data**.
2. Supply the exact bytes to sign in hex. The form accepts 1–175 bytes. The radio can report a smaller signing limit.
3. Confirm only if you understand the data. The **Signature** result shows the signature and, when available, the public key.
4. Keep the original bytes with the result if another application will verify it. An extra newline in the original data changes the bytes.

Signing uses the companion's identity. It does not conceal the bytes or send a message to a contact. Never sign an unexplained challenge on someone else's instructions.

## Request a response from a contact

1. Open **Contacts → the intended node**. For a chat node, look under **Node tools**. For a repeater, room server or sensor, [log in](/tools/remote-admin/) and use **Admin**.
2. Choose **Binary request** for a conventional request, or **Anonymous request** only when the receiving protocol calls for that format. The latter uses a distinct radio command. Do not assume it conceals identifying information inside your payload.
3. Enter the request data in hexadecimal. The destination key is supplied from the contact. A binary request has at most 143 user bytes in the companion frame. An anonymous request takes 1–132 bytes.
4. Submit once and wait. Meshbase matches the response tag returned for that request. It waits for the radio's estimated timeout, or five seconds when no positive estimate is available.

**Response** displays printable UTF-8 text where possible, otherwise hexadecimal data or a dash for an empty response. If no reply arrives, check [Radio activity](/tools/nearby/#radio-activity) for a late binary response and confirm the receiver supports that request.

## Send channel data

Open **Settings → MeshCore → Manage → Channels**. Check the name, key identifier and slot, then tap the paper-plane **Send channel data** icon beside the channel. Tapping the channel name opens its editor.

1. Enter **Data type** in hexadecimal from `1` through `FFFF`. The initial value is `1`. Use the value agreed with the receiving application.
2. Enter **Payload** as hex, up to 165 bytes. The type belongs in the previous field.
3. Submit and check the command result with the receiving operator. This action uses a flooded channel send. A successful command does not confirm that anyone received or decoded the payload.

## Raw send actions

Return to **Advanced tools** and choose whichever input format you actually have.

### Send raw data

1. Enter the path bytes in hex, or leave the path empty for zero hops.
2. Set **Path hash size** to 1, 2 or 3 bytes. The path length must divide evenly by this size and fit within 64 bytes and 63 hops.
3. Enter at least four payload bytes. The maximum is 174 minus the number of path bytes. For example, a six-byte path at two bytes per hop describes three hops and leaves 168 bytes for data.

### Send raw packet

Enter a decimal priority from 0 to 255, initially 0. Then supply a complete serialised MESH packet in hex, 2–174 bytes. Priority goes in its own prompt. If all you have is a payload and a path, use **Send raw data**.

### Send control data

Supply 1–175 bytes in hex. The first byte must have its high bit set, so it must fall between `80` and `FF`. If an input fails this check, confirm the packet family with its author before changing any bytes.
