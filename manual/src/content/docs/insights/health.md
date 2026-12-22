---
title: "Read Mesh health"
description: "Separate the phone link, radio responses, incoming traffic and delivery results without transmitting a test packet."
sidebar:
  order: 1
---

Go to **Settings → MeshCore → Diagnostics → Meshbase Insights**. The first card is **Mesh health**. Use it when you need to answer “Did the link fail, or has nobody transmitted?” Reading the summary uses information the phone already has.

![Mesh health showing 29 of 29 direct-message parts acknowledged](/screens/health.webp)

*All 29 parts in this example received acknowledgements. A long message can contribute several parts.*

## Read the card from top to bottom

1. **Phone connection.** Disconnected means this phone has no active link to the companion. Connecting means the link is still being established. Connected is the starting point for checking the mesh.
2. **Last radio reply.** This is a response to a request in the current session. Time can pass between requests even on a working link. If you see a clock warning, check the phone’s time before comparing timestamps.
3. **Incoming activity.** The 24-hour summary includes received chat traffic or adverts the app observed. Your own outgoing messages do not demonstrate that someone nearby is transmitting.
4. **Unconfirmed parts.** The summary counts unconfirmed direct-message parts over seven days. A three-part draft can contribute more than once. The recipient may still have received those parts.
5. Expand **Troubleshoot** to see checks relevant to the current state. Use the refresh arrow after a new reply, a late acknowledgement or a change in history.

## Compare observation windows

| Section | Window | What to use it for |
| --- | --- | --- |
| Direct messages | Last 7 days | Compare acknowledged parts with submitted parts. Inspect retries and measured round trips. |
| Received on this phone | Last 7 days and previous 7 days | Check whether incoming activity differs from the previous week. |
| Advert observations | Last 24 hours | See distinct observed nodes and the subset identified as repeaters. Repeated adverts from one node do not represent new devices. |
| Phone and radio | Current link and latest available device information | Check transport, battery, contact slots and protocol version. |
| Connection log | This app session | Look for losses, reconnect attempts and errors close to the time of a problem. |

Incoming activity uses the phone’s receipt time and excludes CLI traffic. **Busiest local hour** needs a unique peak with at least three observations. A missing row may mean a tie or sparse evidence. Deleting stored history changes the next snapshot.

## Investigate a gap

Suppose you received 35 messages last week and two this week. Check whether the phone spent most of the week disconnected. Expand **Recent events** if present and look for link losses. Compare the 24-hour advert count with the incoming message count. Recent adverts and few messages can simply mean people are listening quietly.

Tap **Link** for [Signal info](/insights/signal/) or use **Uptime and radio statistics** when available. These request information from the companion. If you need help, use **Copy diagnostics**. The report contains protocol information, event labels and counters. Read what you paste before posting it. A screenshot of the rest of the screen can reveal more than the copied report.

:::tip[For one person]
Open the contact’s **Delivery insights** to narrow the evidence to that direct conversation. The overall Mesh health card appears on the main Insights page.
:::
