---
title: "Use contact tools by node type"
description: "Choose the right actions for chat nodes, room servers, repeaters and sensors."
sidebar: { order: 5 }
---

Tap a row in **Contacts** to open its details. The top shows the name, type chip, last-heard age and route. After the **Message** button (or a note explaining why chat is unavailable), the page puts **Delivery insights** for chat contacts, **Admin** for repeaters, room servers and sensors, then **Node tools** and **Details**. **Reset path** and **Remove contact** are last. A missing Message button can be normal even with a healthy radio connection; the type chip and **Details → Type** show why.

| Type | Start here |
| --- | --- |
| **Chat** | Tap **Message** for a direct conversation. Open [Delivery insights](/insights/delivery/) to review acknowledgements. |
| **Room server** | Choose **Admin → Log in** using the room credentials. Open **Message** after login. Posting requires permission from the server. |
| **Repeater** | Use **Node tools** for route checks. Authorized operators can log in for status or administration. |
| **Sensor** | Try **Request telemetry** to read the measurements the node exposes. Administrative actions require login. |

Repeaters and sensors don't accept ordinary chat. If a contact was entered with the wrong type, verify its identity and type with the owner before editing it.

![Node tools menu for a chat contact with options to refresh the contact, request telemetry and check routes](/screens/node-tools.webp)

*Refresh from radio reads the saved entry. Choose Discover path to request a route over the mesh.*

## Check or update a contact

Choose **Node tools → Refresh from radio** to update Meshbase's copy from your companion. This reads the stored contact entry. It doesn't check that the remote person is online.

With the radio connected, tap **Edit contact**. Review the name, type, flags and path, then tap **Save**. If the radio update succeeds but saving a local name fails, keep the radio fields unchanged and tap **Save** again to retry the local edit.

**Favourite** stars the contact. The other flags cover base, location and environment telemetry and remote CLI access. Review each one separately. These settings concern what the node allows, and do not give you access to someone else's equipment.

:::caution
Leave **Allow location telemetry** and **Allow remote CLI** off unless you intend to grant those capabilities. A matching name alone doesn't verify a node. Check the public key before changing access.
:::

## Ask for readings

1. Open **Node tools → Request telemetry** while connected. The request uses radio airtime.
2. Check which values came back. A missing sensor value differs from a reading of zero.
3. Open **Telemetry history** for earlier samples saved on this phone. For a fuller workflow, see [Read sensor data](/telemetry/readings/), [Compare or export readings](/telemetry/compare-export/) and [Set telemetry alerts](/telemetry/alerts/).

For a quiet sensor, first check the connection and [outbound route](/contacts/paths/). The node may also restrict the measurements it shares.

## Manage a node you operate

On a repeater, room server or sensor, the **Admin** card sits directly below the top message or note. Choose **Admin → Log in**. After a successful login, **Request status**, **CLI transcript** on supported firmware, and **Log out** become available. A successful room login doesn't guarantee administrator rights. See [Remote administration](/tools/remote-admin/) before issuing commands.

**Binary request** and **Anonymous request** are for specific node applications with a known request format. See [Packet tools](/tools/packets/) for that workflow. They aren't needed for a normal message or telemetry reading.
