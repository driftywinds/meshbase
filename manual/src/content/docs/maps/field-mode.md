---
title: "Use Field mode outdoors"
description: "Check the radio, take a phone location fix, save a private waypoint or prepare a coordinate message using large controls."
sidebar: { order: 8 }
---

Open **Settings → MeshCore → Manage → Field mode**. The dashboard groups large, high-contrast controls for outdoor use. Opening it does not request a location, poll the radio or send a message. Tap **×** or use Android Back to leave.

The cards run in field order: **Connection**, **Mesh activity**, **Phone location**, **Map tools**, **Favourites**, then **Keep screen awake**. Every action has a large tap target. **Get location** is the only filled button. Opening Field mode alone leaves your position private.

## Check the radio and mesh

- The **Connection** card shows the phone’s link to the companion. A connected phone can still be out of range of other nodes.
- The battery line shows the voltage with its reading time, or last device info for the initial reading. Tap **Refresh voltage** while connected to request a new reading. Voltage alone cannot tell you how many hours of battery life remain.
- **Mesh activity** shows the latest advert observed by this phone for the current radio. Tap **Heard devices** to inspect the history. A stored advert does not establish that a node is still online.
- **Favourites** opens starred contacts. A chat contact opens a conversation. Other types open their contact details.

**Keep screen awake** starts off. Turn it on for a hands-free check. It applies while the dashboard is visible and the app is active. Covering the dashboard with another screen releases the setting. Leaving the dashboard ends the session. Keeping the display on uses more battery.

## Mark your position privately

1. Under **Phone location**, tap **Get location**. Allow foreground location access when Android asks.
2. Check the latitude, longitude, fix time and reported horizontal accuracy. Missing accuracy is shown as unavailable. Tap **Update location** after moving or if the fix is poor.
3. Tap **Save private waypoint** once. Look for **Saved on this phone** and the timestamped label. This stores the displayed point in the phone’s local waypoint library.
4. Tap **Private waypoints** under **Map tools** to open the list on the map. Use [Browse private waypoints](/maps/layers-and-paths/) to focus or remove the pin.

For example, save your starting point before leaving a vehicle. Later, open the saved waypoint and compare it with **Go to phone location** on the map. The two points can help you orient yourself. Meshbase does not calculate a return route.

:::tip
**Clear location** removes the displayed fix. Backgrounding the app or closing the dashboard also clears it. A waypoint you explicitly saved remains on this phone across radio changes until you delete it. Positions outside the supported map area cannot become waypoints.
:::

## Share coordinates deliberately

1. Check or update the displayed fix.
2. Tap **Share coordinates**. Review the pair in the confirmation. **Cancel** returns to the dashboard.
3. Tap **Choose chat**. Select a person or channel. Meshbase opens the normal composer with the coordinate pair, appending it if the chat already has a draft.
4. Review the full draft and recipient. Only tap **Send** if you want to transmit it.

:::caution
A channel can expose a position to multiple people. An unsent draft can remain on the phone. Remove the coordinates from the composer if you change your mind. Clearing the dashboard location does not erase a draft or recall a sent message.
:::

## Continue on the map

The **Map tools** buttons form a 2x2 grid at normal text sizes and one column at large text sizes. They leave Field mode and open the selected tool on the Map tab. Choose [Offline maps](/maps/offline-maps/), [Private waypoints](/maps/layers-and-paths/), [Trails](/maps/trails-and-drawings/) or [Coverage](/maps/coverage/). Trails and coverage require a separate recording action. Select a downloaded background in advance if you want to avoid live map requests.

If **Get location** fails, check Android’s location switch and Meshbase’s foreground location permission. A disconnected radio does not prevent a phone fix or local waypoint save.
