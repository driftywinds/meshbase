---
title: "LoRa nearby scan and radio activity"
description: "Run a direct discovery request and read the companion’s recent event log."
sidebar: { order: 1 }
---

**LoRa nearby scan** uses your connected companion to find responding mesh nodes. To find a companion from Android, use [Bluetooth](/radio/bluetooth/) instead.

## Scan nearby

1. Open **Settings → App → Main tab toolbar**. Under **Toolbar icons**, enable **LoRa scan**. It starts off by default. Drag the icon's row to adjust its position.
2. Connect a companion reporting firmware code 8 or higher. Tap the radar icon on a main tab to open **LoRa nearby scan**.
3. Tap **Scan nearby**. The companion sends one zero-hop discovery request and Meshbase listens for 12 seconds. **Cancel scan** ends the wait. Disconnecting interrupts the scan.
4. Review **Answered scan** before using **Scan again**. Each new scan sends another request.

### Read the results

**Answered scan** lists repeaters, room servers and sensors that replied to this request. A normal chat contact can be active without appearing here.

![Completed nearby scan with one answering repeater and one recently heard contact. Names hidden](/screens/nearby-results.webp)

- **RSSI** measures received signal strength in dBm.
- **Local SNR** measures the answer as received by your companion. **Remote SNR** is the other node's measurement of your request. Both use dB. Different values are expected because you are measuring two directions.
- The reply path describes how the answer came back. A direct reply has zero hops.

Tap a known row for contact details. Where available, use **Show on map** to inspect the recorded position. An unknown node can offer an add action when its full key is available. A prefix alone cannot establish a unique identity. Obtain a full advert or contact QR if you only have a prefix.

**Recently heard** draws from saved contacts and their last adverts. For example, a repeater you heard yesterday may appear here even if it is out of range today. An empty **Answered scan** means only that no eligible reply arrived during that scan. Check [radio tuning](/radio/tuning/), move to a better position and repeat once if needed.

## Radio activity

Open **Settings → MeshCore → Diagnostics → Radio activity**. **Recent events** shows the newest entries first with the phone's local time. You can review the log after disconnecting. Meshbase holds up to 200 entries in memory. **Clear** removes the displayed history.

| If you are checking | Look for |
| --- | --- |
| A remote login or status request | Login success or failure, or a status entry with a key prefix and response length. |
| A route change | Path updates, the out and in paths of a discovery, or a trace tag, hop count and final SNR. |
| A sensor or binary request | Telemetry with a key prefix, or a binary response with its tag and byte count. |
| A nearby advert | The sender key, a storage notice, a full contact table or a displaced contact. |
| A received frame | Raw, control or Log RX entries with SNR, RSSI and length. |

:::tip
For one reproducible test, note the current time, perform one action, then return here and select the relevant lines. An event summary may survive a dialog timeout, but it won't recreate a missing payload. Remove keys and location details before sharing diagnostics.
:::
