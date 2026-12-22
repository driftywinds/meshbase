---
title: "Find nodes on the map"
description: "Read location markers, find a contact, filter the map and distinguish your phone’s position from the radio’s advertised location."
sidebar: { order: 1 }
---

Open **Map** in the main navigation. Meshbase draws your radio and saved contacts that have reported plausible coordinates. It updates markers as contact data changes. A plotted point tells you where a node reported being, which could be hours or days ago.

## Find a contact

1. Tap **Search nodes** (the magnifying glass). Enter part of a display name, radio name or advertised name, or the first characters of a public key.
2. Select a result to center the map and open its card. If the result says **Hidden by filters**, clear the filters. **No reported position** means the contact exists but Meshbase has no usable point to show.
3. Check the type, position, age and path information on the card. Tap **Center** to zoom to the point or **Copy** to copy the displayed latitude and longitude.
4. Use **Details** to inspect the contact. **Open chat** opens the conversation or command transcript for the node type. Close the card to bring back the map controls.

![Selected chat marker card with Open chat, Details, Center and Copy. Name and position hidden](/screens/node-card.webp)

The search looks through your contacts. To choose an area by coordinates for a download, use the [offline map picker](/maps/offline-maps/).

## Understand the markers

| Map element | What to do |
| --- | --- |
| **You** | This is the radio’s reported location. **Center on radio location** appears when the radio has a usable point and uses a radio antenna icon. |
| **Phone dot** | This appears after **Go to phone location**. It uses the location-target icon and is separate from the radio and excluded from node counts. |
| Numbered cluster | Tap to zoom to the group. The number counts nodes, even when you see only one symbol. |
| Overlapping stack | Tap to choose one of the nodes at that spot. Zooming farther cannot separate identical coordinates. |
| Warning border or badge | Visible repeaters or room servers share a routing key prefix. Compare their full public keys in contact details before deciding which node a short hop identifier represents. |

The legend counts visible nodes by type. Zoom in to see individual names. Use **Fit plotted nodes** to bring the visible nodes back into view after panning. You can pinch to zoom or use **Zoom in** and **Zoom out**.

## Filter to recent repeaters

Suppose you want to inspect repeaters that advertised within the past day.

1. Open **Filter nodes** and leave **Repeater** enabled. Turn off the other listed types.
2. Under **Last seen**, choose **24 hours**. Contacts with no advert time drop out while a time limit is active. Your radio stays visible if it has a position.
3. If you know part of the key, turn on **Public-key prefix** and enter 2–64 hexadecimal characters. A valid prefix narrows the results alongside the other filters. An invalid prefix shows an error.
4. Close the sheet and use **Fit plotted nodes**. Tap an applied filter to remove it, or use **Clear filters** to reset the view.

The time choices also include **1 hour**, **7 days**, **30 days**, **6 months** and **All time**. These filters work from advert times, so a recent result does not prove a usable link. Unknown node types have no type switch. [Field layers](/maps/layers-and-paths/) are controlled separately.

:::tip
Meshbase remembers the map view and filters between launches. If a familiar node disappears, try **Clear filters** and **Fit plotted nodes** before changing contact settings.
:::

## Locate the phone without changing the radio

Tap **Go to phone location** near the lower right. Android may ask for permission. The map centers on a single phone fix. Request another fix after you move. If location services are off or permission was permanently denied, use **Settings** in the message to open the appropriate Android screen.

:::caution
Centering on the phone does not change the position your radio advertises. **Settings → MeshCore → Radio settings → Location** is a separate operation. Confirming **Set location** there writes the chosen position to the radio. Check what you intend to share before doing that.
:::

## If the background or nodes are missing

- **No node locations yet** means there are no usable reported positions. A phone fix will show the separate dot, but it cannot supply missing contact positions.
- **No nodes match these filters** means a filter is hiding contacts. Clear the filters.
- If the background fails to load, check your Internet connection and tap **Retry**. Live tiles come from OpenStreetMap. For a saved map, zoom to the covered area or [switch map sources](/maps/offline-maps/).
