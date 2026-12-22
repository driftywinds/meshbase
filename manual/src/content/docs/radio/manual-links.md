---
title: "USB serial and TCP over Wi-Fi"
description: "Use an experimental wired or network companion link and return to Bluetooth later."
sidebar: { order: 2 }
---

Both manual connections are **Experimental**. Use a companion that exposes the matching MeshCore transport. Connecting a USB cable to a Bluetooth-only build for power does not enable the serial protocol.

Open **Settings → MeshCore → Connect radio**. If you are already connected, disconnect first. Finish or cancel any Bluetooth scan. The two experimental buttons appear below **Scan for radios** when the radio is disconnected and no connection is in progress.

![Connect radio with the experimental TCP and USB choices below Scan for radios](/screens/manual-links.webp)

:::caution
A successful manual connection replaces the remembered Bluetooth link. Neither manual transport starts the Bluetooth foreground service or reconnects automatically. If the cable comes out or the network changes, reconnect manually. To restore Bluetooth reconnect, [scan for and connect to the Bluetooth radio again](/radio/bluetooth/).
:::

## USB serial

1. Connect the radio to an Android device with USB host support using a **data cable** and a host adapter if required.
2. Tap **USB serial · Experimental**. Check the product name or device path. If you attached the radio after opening the list, tap **Refresh**.
3. Tap the matching device and allow Android's USB access request. Meshbase sets **115200 baud, 8 data bits, no parity, one stop bit** automatically.
4. Return to **Settings → MeshCore** and check the device identity and **Connected** state before using it.

If the list is empty, try a known data cable and check USB host support. If the port appears but the connection fails, release it from any serial terminal and verify that the firmware exposes a companion serial interface. A USB debug log or interactive terminal cannot substitute for the framed companion protocol.

## TCP over Wi-Fi

:::caution
TCP traffic on this link is unencrypted. Use a trusted network and verify the endpoint before connecting. Avoid sending credentials or handling private identity data across an untrusted link.
:::

1. Join a network that can reach the TCP-enabled companion.
2. Tap **TCP / Wi-Fi · Experimental**.
3. In **Host or IP address**, enter a host name or address only, for example `192.168.1.42`. Leave out the URL scheme, slashes and port. Enter the listening **Port** separately. Meshbase suggests `5000` and accepts 1–65535.
4. Tap **Connect now**. Verify the radio identity under **Settings → MeshCore → Device**.

The socket connection has a five-second timeout. If it fails, confirm the current address, listening port and network reachability. Wi-Fi showing as connected only confirms the phone joined a network. If the address changed, reopen the dialog and enter the new one.

## Check the right signal

USB and TCP use the same local chat history and outbox as Bluetooth for a given radio. They do not supply a phone-to-radio Bluetooth RSSI value. Use radio-reported LoRa measurements to investigate the mesh side of the link.
