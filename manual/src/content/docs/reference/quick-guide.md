---
title: "Find a control or status"
description: "A quick lookup for common jobs, message states, visibility and limits."
sidebar:
  order: 2
---

## Where do I go?

| I want to… | Open |
| --- | --- |
| Pair a different radio | [Bluetooth connection](/radio/bluetooth/) or [USB and TCP](/radio/manual-links/) |
| Match a local network | [Radio settings](/radio/tuning/) or [Tuning profiles](/radio/profiles/) |
| Change what others see | [Node name and adverts](/radio/identity/) |
| Make one contact easier to find on my phone | [Contact directory](/contacts/directory/) |
| Recover hidden messages | [Message filters](/chats/filters/) |
| Check why a message is waiting | [Outbox](/chats/outbox/) |
| Reach a station that moved | [Path checks](/contacts/paths/) |
| Check whether someone is still nearby | [Recent observations](/contacts/heard/) can show past activity only |
| Log a sensor reading | [Telemetry](/telemetry/readings/) |
| Inspect a repeater | [Remote tools](/tools/remote-admin/) |
| Prepare a trip without data coverage | [Offline checklist](/start/field-checklist/) |
| Read radio counters | [Statistics](/insights/statistics/) |
| Change the font or reveal delivery labels | [Settings → App](/settings/appearance/) |
| Transfer phone history | [Backup and restore](/settings/backups/) |

## What can I infer from a message?

Choose **Settings → App → Chats → Delivery status display → Descriptive** to put words beside the icons. For a numbered draft, inspect each part.

| Symbol on the outgoing bubble | Status | What you can do |
| --- | --- | --- |
| Clock or hourglass | Waiting to send | Check the queue and pause switch. |
| Two circular arrows | Sending | Wait for the current submission. |
| One tick | Sent to radio | The radio accepted it. A channel can end here. |
| Two ticks | Acknowledged | A matching direct ACK arrived. Only a person can confirm they read it. |
| Circled question mark | Unconfirmed | The result is uncertain. Ask before repeating. |
| Circled exclamation mark | No ACK | Check for a late reply and review delivery details. |
| Phone with a cross | Failed locally | Check the draft, connection and destination. |
| Slashed circle | Rejected | Read the reason the radio refused the submission. |
| Circled cross | Cancelled | The queued part was cancelled. Other parts may already have gone out. |
| Crossed-out timer | Expired | The deadline passed. Reassess whether the information is still useful. |

## What leaves the phone?

- **Local actions** include changing the app theme, writing a private note, saving a private waypoint and viewing downloaded content. Other people do not receive your phone’s private labels.
- **Phone-to-companion requests** include refreshing battery and statistics. A radio setting can change future transmissions. Saving a node name during onboarding also sends an advert.
- **Over-the-air traffic** includes messages, reaction changes, adverts, remote requests, route discovery and scans that ask nodes to respond. Read prompts before continuing.
- **Internet requests** include live map tiles and map downloads. Requested map areas can reveal places of interest. An Android document picker may also offer cloud storage.

## What can I test without changing anything on the radio?

Search local history, review previous measurements, read the Outbox, browse a saved region, inspect a backup’s section choices or open the Mesh health summary. To try a message without sending it, write a draft and leave **Send** untouched. Remove sensitive text from the draft afterwards.
