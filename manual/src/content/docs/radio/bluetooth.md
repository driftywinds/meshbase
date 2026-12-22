---
title: "Connect a Bluetooth radio"
description: "Pair a MeshCore companion, recognise a working link and recover from a dropped connection on Android."
sidebar: { order: 1 }
---

Use a radio running **MeshCore companion firmware with Bluetooth enabled**. A standalone repeater, sensor or room server is a remote node. To manage one, first connect your phone to a companion and then [open the remote contact](/tools/remote-admin/).

## Pair and check the radio

1. Turn on Bluetooth and put the radio close to the phone. In Meshbase, open **Settings → MeshCore → Connect radio**. If the toolbar shows **Radio connection**, tapping its disconnected icon opens the same screen.
2. Tap **Scan for radios**. On Android 12 or newer, allow Nearby devices access. On Android 11 or older, scanning requires location permission. If Android asks to show notifications, allowing them lets you see the ongoing connection notification. Denying notifications alone does not prevent a scan.
3. Under **Radios nearby**, check both the name and the identifier below it. Tap the radio. A scan lasts about ten seconds. **Cancel** stops a scan or a connection attempt.
4. If Android requests pairing, enter the PIN shown by your radio. Meshbase lists `123456` as the default. A displayed or previously configured PIN takes precedence.
5. Wait for the connection to finish. Under **Settings → MeshCore → Device**, check **Connection**, **Node name** and the public key prefix. The settings page can show stored details even when disconnected. Look for **Connected** before making changes.

![Connect radio scanning for nearby companions, with Bluetooth names and addresses hidden](/screens/bluetooth-scan.webp)

:::tip
The phone link and the over-the-air mesh are separate. A connected phone can configure the radio even if no other nodes are within range. If a friend cannot hear you, compare [radio settings](/radio/tuning/) before repeating the Bluetooth setup.
:::

## What happens after a drop

Meshbase remembers a Bluetooth radio for later launches. When the link drops unexpectedly it tries again with increasing delays. During the countdown tap **Connect now** on the MeshCore settings banner to try sooner. If you see **Connecting**, let that attempt finish.

A reconnect refreshes the radio session. Pending messages can leave the queue when the connection returns. Check **Chats → Outbox** before reconnecting if an old message has become time-sensitive. A message already submitted could have arrived even if the acknowledgement was lost. Check the result before retrying.

To disconnect intentionally, tap **Disconnect** on the connected card or tap the connected toolbar icon and confirm. This stops the current reconnect loop. You can still read local history. To leave the app running in the background, use Android Home. At the final Back gesture or button press while connected, **Exit Meshbase? → OK** stops the connection service and disconnects the radio. **Cancel** keeps the session open.

:::caution
Meshbase uses one active radio. Connecting a different radio identity archives the previous radio's history and starts a separate active history. Switching the transport alone does not change the radio’s public key. Check the identity before sending queued traffic.
:::

## If pairing fails

| Symptom | What to try |
| --- | --- |
| Bluetooth permission denied | Tap **Open settings** on the scan error, allow the requested permission and scan again. |
| No radios appear | Check power, distance and companion firmware. The scanner looks for the MeshCore Bluetooth service. A device listed in Android settings may not offer that service. |
| The radio appears but cannot connect | Check the pairing prompt, close another client using the radio and retry nearby. If you changed the PIN, confirm the radio has restarted and use its new PIN. |
| You need a different connection | Disconnect first. For a serial or network companion, see [USB and TCP](/radio/manual-links/). |
