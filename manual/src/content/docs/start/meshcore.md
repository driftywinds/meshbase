---
title: "How a MeshCore network works"
description: "Learn what a companion, repeater, sensor and room do, and choose an appropriate way to send."
sidebar:
  order: 4
---

Imagine two people, Oak and Pine, each carrying a phone and a companion radio. Oak types a message in Meshbase. The phone passes the text to its companion over the local connection. That radio transmits over LoRa. Pine’s companion can receive it directly or via other nodes. Pine’s phone retrieves the message and keeps the conversation history.

## Know the equipment

| Role | What to do in Meshbase |
| --- | --- |
| Companion | Connect this radio to the phone. It holds your node identity, tuning and radio contacts. |
| Chat contact | Open a direct conversation with another messaging node. |
| Repeater | Extends coverage by forwarding eligible traffic. Inspect its advert or status. Management requires appropriate access. |
| Room server | Hosts a room on a radio. Open the room’s own controls and follow the operator’s login instructions. |
| Sensor | Reports supported measurements. Inspect available readings and history with permission. |

The node type determines which actions appear. If a repeater opens controls rather than a message composer, you selected a management destination. Choose a chat contact to exchange ordinary messages.

## Choose who should receive the message

- **Direct message** for a particular station. You need its contact details. The return acknowledgement may take a different journey or be missed.
- **Channel** for listeners using the same shared key. There is no roster of who is listening and no per-person confirmation. A displayed sender name is a claim. Verify important requests independently.
- **Room** for participants using a particular room server. Availability depends on reaching that server and having the access it requires. See [remote administration](/tools/remote-admin/).

## Think in hops

A **zero-hop advert** announces the node to nearby receivers without asking repeaters to relay it. A **flood** can spread farther through eligible repeaters and use more shared airtime. A **saved path** is routing information for reaching a particular contact. It can stop being useful after either station moves.

A direct **message** identifies the intended recipient. A direct **path** indicates no intermediate relays. You can send a private conversation’s message through repeaters. A location on a map cannot tell you which route a future packet will take.

## Why shorter messages help

A radio must spend time on the air for each transmission. A long message may need several numbered parts, each of which has its own overhead and delivery outcome. If three people all retry at once, they add more traffic to the same resource. Use a short, specific check-in, wait for the result, and inspect [Outbox](/chats/outbox/) before trying again.

## What survives a disconnect?

The companion can temporarily buffer incoming traffic, but it has limited space. Do not rely on it to replay an entire disconnected period. Meshbase stores history, search results, drafts and notes on the phone. A different phone attached to the same companion does not inherit those records automatically. Plan a [backup](/settings/backups/) before switching phones.
