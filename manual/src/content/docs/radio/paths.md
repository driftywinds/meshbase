---
title: "Discover, trace and reset a route"
description: "Learn or edit a route to a saved contact and diagnose failures without changing the whole network."
sidebar: { order: 7 }
---

Open **Contacts**, tap a saved contact and look at **Path bytes**. The companion stores an outgoing route for each contact. An advert you received may have reached you by a different route.

| Route | What sending uses |
| --- | --- |
| Unknown or flood | The radio has no fixed route and can flood the send. |
| Direct, zero hops | A known path with no intervening repeater. |
| One or more hops | An ordered set of repeater identifiers. |

## Find a route

1. Keep the companion connected. In the contact details, open **Node tools → Discover path**.
2. Wait for the reply. Review **Out path** toward the contact and **In path** for the return trip. These are hexadecimal values and can differ.
3. Tap **Use this path** to save the outgoing path on the companion. Wait for **Path saved on the radio**. Cancel to leave the route alone.
4. Reopen the contact and check **Path bytes**. Test the route with a normal exchange or a trace.

**Advert path** asks the companion for its recorded advert route and **Received** time. This can help explain how a contact was heard earlier. It does not check current reachability or overwrite your outgoing path.

## Trace an existing route

Open **Node tools → Trace path** on a contact with a known route through at least one repeater. If the route is unknown, discover it first. A direct route has no intermediate hops to trace.

Review **Hops**, each returned hop identifier and signal-to-noise ratio, then **SNR to node** in dB. A hop identifier is a shortened hash and may match more than one node. Compare repeat traces under similar conditions before blaming one hop. The result can still appear even if Meshbase could not save a local trace record.

## Enter a known route by hand

Use this when an operator has given you a route and its hash size.

1. Open **Edit contact → Path** and turn off **Path unknown (flood sends)**.
2. Select **Path hash size** and enter **Path bytes (hex)** in route order. Leave the bytes empty only if you want a direct zero-hop route.
3. Check the grouping and save. The route must fit in 64 bytes and 63 hops. Each hop needs exactly one, two or three bytes depending on the selected width.

For example, `A1 B2 C3 D4` represents two hops with a two-byte hash, or four hops with a one-byte hash. This is a formatting example only. Ask for the correct width before using a supplied route.

:::tip
If a previously working contact stops replying after a move, use **Reset path** on its details page to allow flooding again. Retry discovery once the link is stable. Avoid changing the whole radio's [path hash mode](/radio/network/#path-hash-mode) to fix a single stale route.
:::
