---
title: "Inspect statistics and live trends"
description: "Compare radio counters and sample battery voltage and background noise while the screen is open."
sidebar:
  order: 3
---

Open **Settings → MeshCore → Diagnostics → Statistics** with the companion connected. The entry requires a radio reporting protocol version 8 or later. Use refresh to get another snapshot. The radio may support some groups and leave others unavailable.

## What each group measures

| Group | Readings | Useful question |
| --- | --- | --- |
| Core | Battery, uptime, error flags and outbound queue | Did the radio restart? Is it holding outbound work? |
| Radio | Noise floor, last RSSI, last SNR and transmit/receive airtime | Did the receive environment change? |
| Packets | Received, sent, flood, direct and receive-error counters | Did the radio observe any traffic between checks? |

Radio counters describe radio activity. A chat message can span multiple packets. Forwarded traffic can contribute without appearing in Chats. The radio’s outbound queue is separate from **Chats → Outbox**, which tracks work and delivery on the phone.

The battery row is read from the radio with this Statistics request. Signal info and Settings show the last device-info reading instead.

To compare periods, note uptime and the counter you care about. Refresh after the same interval in each location. If uptime decreases or the counter resets, begin a fresh comparison. For an unfamiliar error flag, record the displayed value and firmware version rather than guessing its meaning.

## Record a short comparison

1. Open **Live radio trends**. No sampling starts until you choose **Start sampling**.
2. Leave this screen visible. Meshbase requests the noise floor and battery voltage from the connected radio about every ten seconds. A slow response can extend the interval.
3. Wait for several samples. Inspect the current value, minimum, maximum and mean on each chart. The elapsed time and number of readings help distinguish a brief spike from a sustained change.
4. Change one thing at a time, such as moving away from a charger. Keep the radio, tuning and antenna arrangement consistent. A less negative noise reading means more noise.
5. Stop sampling before leaving the screen. Record any figures you need before starting again.

![Live radio trends sampling noise floor and battery voltage](/screens/trends.webp)

*Keep this screen visible for several readings before comparing the two charts.*

:::caution[Short-lived history]
The charts keep only the last 120 readings in memory. Starting again clears them. Leaving the screen, backgrounding the app or losing the link stops sampling. Return to Statistics and start a fresh session after reconnecting.
:::

If the radio returns just one measurement, the other chart can have gaps. Meshbase does not fill these with an old value. When neither measurement is available, check the link and firmware before starting again. For readings from a remote sensor, use the [telemetry history](/telemetry/readings/) instead.
