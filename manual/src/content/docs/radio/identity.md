---
title: "Node name, position and adverts"
description: "Set the companion name, clock and position, then choose how to announce the node."
sidebar: { order: 5 }
---

Open **Settings → MeshCore → Manage → Radio settings** with your companion connected. Use **Device** to change what other people may see about this node. The clock is under **Radio** on this same page.

## Set the name

1. Select **Device → Node name**.
2. Enter the name you want the radio to advertise and tap **Save**. Keep it within 31 UTF-8 bytes. Plain English letters take one byte each, while many other characters use several.
3. Check the name in the device summary. To announce the change now, send one advert.

![Radio settings showing Node name, Location and the two advert actions. Private values hidden](/screens/node-adverts.webp)

A name can be shared by several nodes. Compare the public key when confirming whose advert you received. Editing a remote contact on your phone does not rename that person's radio.

## Set a fixed position

1. Open **Device → Location**. The **Choose location** screen uses the map centre.
2. Pan until **Map centre** shows the intended position. Alternatively, choose **Use current location** to centre on the phone and allow Android location access when prompted.
3. For exact coordinates, choose **Enter manually**. In **Enter coordinates**, enter signed decimal degrees, for example latitude `30.78838` and longitude `-97.44500`. Latitude must be between −90 and 90, longitude between −180 and 180. Tap **Apply** to move the map.
4. Check the centre before tapping **Set location**. This writes coordinates to the companion with millionth-of-a-degree precision. Check the refreshed **Location** row. Meshbase treats two zero coordinates as **Not set**.

If Android refuses a location fix, turn on location services, check app permissions in **Settings**, or use the manual option. A phone fix gives the phone's position, which may be some distance from a radio connected over Wi-Fi.

:::caution
Treat the position as information you may publish. Review the advert location policy in [Other parameters](/radio/network/#other-parameters) before sending. Changing it later cannot recall positions other devices have already recorded.
:::

## Check the clock

Select **Radio → Device time** to read **Radio clock**. A value at the start of 1 January 1970 indicates an unset clock. Check your phone's time first, then tap **Set to phone time**. If the link closes or the new value cannot be read back, reconnect and reopen **Device time** before setting it again.

## Choose an advert

An advert announces the radio's identity to other nodes. Use the **Advert actions** three-dot menu on a main tab, or the two send rows in **Device**.

| Toolbar action | Radio settings equivalent | When to use it |
| --- | --- | --- |
| **Advert to nearby radios** (**Zero hop**) | **Send advert (zero-hop)** | An operator within direct radio range wants to add you. |
| **Advert through the mesh** (**Flood**) | **Send advert (flood)** | You need eligible repeaters to forward the announcement. Check the [flood scope](/radio/network/) first. |
| **Copy my contact link** | — | Copy your contact link to share through another app without a radio transmission. |

**Queued with radio** confirms local acceptance. For a direct test, have the other operator open **Contacts → Heard** while connected, then send one zero-hop advert. Check the name, key and reception time together. A missing entry can also mean that their phone was disconnected or the radio did not retain the contact.
