---
title: "Troubleshoot a contact that stopped replying"
description: "Check the phone link, delivery history and saved contact route before retrying a direct message."
sidebar: { order: 4 }
---

Suppose you move to a new campsite. Other people's messages still arrive, but your last two messages to Alex remain **Unconfirmed**. Before changing the route, check which part of the journey might have failed.

## Rule out a queue or phone problem

1. Open **Chats → Outbox**. If the message is **Waiting to send**, check for a paused queue, a disconnected radio or a wait for an acknowledgement slot. Your message may still be on your phone. [Manage the queue](/chats/outbox/) before testing routes.
2. Open [Meshbase Insights](/insights/health/). Check the phone connection and last radio reply. Use **Troubleshoot** for guidance. A weak Bluetooth link concerns the short distance between your phone and radio.
3. Open **Contacts → Alex → Delivery insights**. Compare recent acknowledgements with your other contacts' results. A single missed acknowledgement doesn't establish that the outbound route failed. A reply could have been lost on its way back.

## Check the route saved for Alex

Tap the title in Alex's direct chat, or open the contact in **Contacts**. Under **Details**, look at **Connection** and **Path bytes**.

| Route | What the radio will try |
| --- | --- |
| **Flood (unknown)** | The radio has no saved outbound route. Repeaters can forward a flood. |
| **Direct** with zero hops | The radio tries to reach the destination without a repeater. |
| **Direct** with a hop count | The radio follows a specific sequence of repeaters. The count tells you how many. |

## Decide whether to change the route

1. Connect your radio and open the contact's **Node tools → Discover path**. This sends a radio request.
2. Wait for a reply. Compare **Out path** with **In path**. The return journey can differ from the outward journey.
3. Choose **Use this path** to write a non-empty outbound route to the radio. Choose **Cancel** to keep the existing route. A result without an outbound path has no apply action.
4. Check the contact again. If you need to resend a message, review its [Outbox status](/chats/outbox/) first.

For example, the saved path through two repeaters near home might no longer work from camp. If discovery fails and you want to stop using the old route, choose **Reset path** on Alex's contact page, or **More → Reset outgoing path** in the chat. The next send can flood again. This leaves the conversation intact.

**Trace path** can help inspect a known route through one or more repeaters. **Advert path** looks up a previous reception, which can differ from the outgoing route. See [Discover, trace and reset a route](/radio/paths/) for interpreting measurements or entering a known path manually with **More → Set path**.

:::caution
Changing a route won't recall a previous message. Alex might already have both copies. Check for a late acknowledgement before resending. Avoid changing the radio-wide **Path hash size** or **Flood scope** to fix just one contact.
:::
