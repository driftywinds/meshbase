---
title: "React and inspect message details"
description: "Send or withdraw reactions, understand compatibility and read radio measurements."
sidebar: { order: 5 }
---

Hold an incoming plain-text bubble in a direct chat or channel to open its actions. You can react without replacing a draft you're writing.

![Reaction picker with six choices in a single row](/screens/reactions.webp)

*Hold the message you want to react to, then tap a choice in this row.*

## Send a reaction

1. Choose a reaction from the row of six choices.
2. The first time, read the airtime notice and choose **Send reaction** to proceed.
3. Check the badge under the original message. Tap it to see who reacted. If the reaction is waiting or failed, check [Outbox](/chats/outbox/).

Every reaction uses a normal text transmission and can count as an unread message or trigger a notification. Meshbase sends the MeshCore One reaction format and also recognizes MeshCore Open short tokens. Another client may show plain text. Reaction sending is unavailable for room posts, CLI messages and binary data.

## Undo your own reaction

Hold the original message and tap your highlighted choice again, or tap the badge and choose **Remove my reaction**.

- If the reaction is still queued, Meshbase can cancel it locally.
- If it already went out, review the confirmation. **Remove reaction** sends another message over the radio.

:::caution
Removal is a best-effort Meshbase feature. Recipients can miss the second message. Older versions and other clients may keep the reaction and display the removal as text. This doesn't recall either transmission.
:::

## Why does a reaction appear on its own?

Meshbase needs one matching original in the loaded conversation. Try **Load older messages**. Two identical texts in the same second, a retry with a different timestamp or a changed channel name for the sender can make matching uncertain. Channel senders with the same claimed name may also appear as one person.

## Read the radio details

Tap an ordinary bubble to show its time. Hold it for reactions and the message preview first, then the pinned actions and the details: **Time**, message size in bytes, sender context and the status of your own sends. A failed bubble may offer retry on tap, so hold it first if you only want details.

| Detail | How to read it |
| --- | --- |
| **Received on this phone** | Local receipt time, when recorded. Compare it with the sender's time if the conversation looks out of order. |
| **Attempt** | For an outbound direct message, the total number of tries in words, such as **Sent once** or **Sent 3 times**. |
| **Received SNR** | Signal relative to noise at the receiving radio, in decibels, measured by this radio. This describes a received packet, separate from phone Bluetooth strength. Outbound messages don't show this row. |
| **Incoming path metadata** | Direct or flooded route information reported by the radio for a received message. It can't identify every repeater by itself. Outbound messages don't show this row. |
| **ACK trip time** | Milliseconds reported for a matched direct acknowledgement. This measures radio timing, never how quickly someone read a message. |

**Not reported** means that measurement wasn't available on a received message. An acknowledgement matched by the radio is not a read receipt. A channel sender name or a short sender prefix alone cannot verify a person's identity.

In a channel, **More → Signed messages** explains a receiving capability. The companion can pass along a sender prefix with signed direct text. Meshbase has no signed-send switch, and a prefix by itself doesn't prove who wrote the text.
