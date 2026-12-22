---
title: "Interpret Signal info"
description: "Read Bluetooth strength, LoRa RSSI, SNR, noise floor and voltage in the right context."
sidebar:
  order: 2
---

Tap the signal bars in the main toolbar, or open **Meshbase Insights → Troubleshoot → Open Signal info** while connected. The sheet requests fresh BLE and RF readings; battery is from the last device-info read. Use the information controls beside each group to check where the reading came from. Tap refresh after moving the phone or after the packet you want to observe.

![Signal info showing BLE link strength, the radio’s last RSSI and SNR, noise floor and battery voltage.](/screens/signal.webp)

*Use the BLE bars to check the phone link and the LoRa readings to assess radio reception.*

## Phone to radio

**BLE link RSSI** measures Bluetooth reception at the phone. In dBm, −55 is stronger than −85. The bars use the following display scale.

| Reading | Bars | Practical check |
| --- | --- | --- |
| −60 dBm or stronger | 4 | Use as a close-range reference. |
| −70 to below −60 dBm | 3 | Compare with the same phone in its normal carrying position. |
| −80 to below −70 dBm | 2 | Try moving the phone closer if the connection drops. |
| Below −80 dBm | 1 | Bring the phone next to the radio and refresh before diagnosing the mesh. |

A USB or TCP connection does not have a Bluetooth reading for this link. An unavailable measurement is different from a very weak reading. These bars cannot predict LoRa distance.

## Radio to mesh

- **Last RSSI**, in dBm, describes the strength of the last packet reported by the radio. A packet from another sender can replace it before you open the sheet.
- **Last SNR**, in dB, compares signal with noise. A negative number is possible even for a decoded LoRa packet. Compare repeated measurements with the same tuning and sender.
- **Noise floor**, in dBm, is the radio’s estimate of background noise. A change from −110 to −95 dBm is a rise in noise. Compare against a familiar location with the same radio settings. There is no universal pass mark.

If Bluetooth is strong but reception varies, leave the phone beside the radio. Compare readings away from nearby electronics. Ask a known station to send one agreed test and refresh promptly. The most recent radio-wide reading still cannot identify a particular hop or contact by itself.

## Battery

The voltage comes from the last device-info read for the **companion radio**, not a live poll; a reading of 3.85 V equals 3,850 mV. It does not give the phone battery level or hours remaining. Statistics and [Live radio trends](/insights/statistics/) request a fresh battery reading separately.

If the sheet loses its connection, reconnect before interpreting readings. Older firmware may report only some measurements. An absent figure should be treated as unknown.
