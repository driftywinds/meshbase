---
title: "Troubleshoot a missing message"
description: "Follow the message from the phone to the radio and the mesh before resending."
sidebar:
  order: 5
---

Start with **Settings → MeshCore → Diagnostics → Meshbase Insights → Troubleshoot**. The suggestions depend on what the phone has observed. Expanding the panel leaves your radio settings and queue unchanged.

![Expanded Troubleshoot panel with suggested checks and the Open Signal info action](/screens/troubleshoot.webp)

*Choose Open Signal info to check the phone link and the radio’s latest reception separately.*

## The radio does not connect

1. Check power, the companion firmware role and which radio the phone selected. Close another app that is using the same companion. For Bluetooth, bring the two devices close and check nearby-device permission.
2. If the screen says **Connecting**, let the attempt finish. Repeatedly starting another connection makes diagnosis harder.
3. Once connected, open **Signal info**. If there is no reply, check the session log, transport and power before reconnecting. For a cable check USB permission and use a data-capable cable. For TCP check the address, port and network.
4. When Bluetooth is weak, move only the phone closer and refresh. If the link recovers, investigate that link before changing LoRa settings.

## Connected, but nothing arrives

Check **Received on this phone** and **Advert observations**. The first covers chat history and the second covers recent adverts. Both can be empty after time disconnected. Ask one nearby person to send a single agreed test.

- **No traffic at either end.** Compare antenna setup, frequency, bandwidth, spreading factor and coding rate. Look at the noise floor relative to your usual readings. Recheck away from nearby electronics.
- **Direct works, one channel is silent.** Compare the actual channel configuration privately. Check message filters, blocked sender names and archived chats. A matching name does not establish a matching channel key.
- **Messages arrive without alerts.** Check conversation mutes, quiet hours, keywords and Android permissions in [Notification rules](/settings/notifications/).
- **One contact repeatedly fails.** Inspect that contact’s saved path and delivery history. Review a path change with the operator before trying it. Reachability of another node is weak evidence for this particular path.

## A message will not leave Outbox

Open **Review Outbox** if offered or go to **Chats → Outbox**. Read the first waiting item.

| Evidence | Action |
| --- | --- |
| Paused queue | Remove stale unsent work or review expiry before resuming. |
| Waiting for connection | Reconnect to the intended radio. Check if a deadline has passed. |
| Waiting for an ACK slot | Review earlier direct sends. Let the current acknowledgement window complete. |
| One multipart segment is uncertain | Inspect each part. Avoid repeating already accepted content. |
| Unconfirmed | Ask whether it arrived. Retrying can create a duplicate. |

## A resource warning appears

**Low voltage** compares the last positive reading with your configured threshold. Check the power supply and refresh the reading. Choose a threshold appropriate for your radio in Notification rules.

**Contact slots full** means the radio’s contact table is at capacity. Select **Review contact directory**. Check private labels and public keys, then archive only contacts you intend to remove from the radio. Watching a node can be sufficient if you only need advert alerts.

## Still stuck?

Collect the app version under **Settings → App → About**, the radio’s firmware and protocol version, the connection method, and the exact sequence that reproduced the problem. Use **Copy diagnostics** in Insights. Review and redact what you share. Leave out private keys, channel secrets, passwords, personal coordinates and private messages. A factory reset erases radio data and is a poor first diagnostic step.
