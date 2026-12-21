---
title: "Add and share contacts"
description: "Exchange contact QR codes, add a public key and choose between contact cards and radio adverts."
sidebar: { order: 1 }
---

A contact identifies a node by its **public key**. A name alone can identify the wrong person. When two people are together, exchanging contact QR codes is usually the quickest way to start.

## Exchange QR codes in person

1. Open **Contacts → Share me** to show **My QR**. This is the radio's name, public key and chat type. If there's no identity yet, connect your radio first.
2. On the other phone, open **Contacts → + → Scan contact QR** and allow camera access. Keep the displayed code in view.
3. Compare the name, type and full public key with the other person's details. Tap **Add contact** with the receiving radio connected.
4. Swap roles if both people want a saved contact. Open **Contacts**, tap the new chat contact and choose **Message**.

If the camera is blocked, use **Allow camera** or **Open settings** on the Scan tab. A channel invitation belongs in [Scan channel QR](/chats/channels/).

:::caution
Scanning an existing contact can update its radio entry. QR imports start with permissions off and an unknown route. Check the flags and route afterwards if the entry had special settings. Never paste a private key into an add-contact screen.
:::

## Enter a public key without a camera

Open **Contacts → + → Add by public key**. Enter a **Contact name** of up to 31 UTF-8 bytes and the full **Public key** of 64 hexadecimal characters. Choose the type the owner gave you. Leave **Path unknown (flood sends)** enabled unless you have a known route, review the flags and tap **Save**.

A short key shown in a list or message is insufficient. Ask for the full key or a fresh QR code. If there are no free contact slots, [archive a contact](/contacts/directory/) first.

## Choose the right sharing method

| Goal | Action and result |
| --- | --- |
| Give someone your details without a radio transmission | Show **Contacts → Share me** or choose **Advert · To Clipboard** from the main tab's three-dot menu to copy your contact link. |
| Introduce yourself to a channel | Open the channel and choose **More → Share my LoRa contact**. Confirm to post your contact link to the channel. |
| Introduce a saved contact to a particular conversation | In the chat, tap **+ → Share contact**. Find the contact, verify its radio name, key and destination, then confirm the separate card. |
| Broadcast a saved contact's advert nearby | Open the contact and choose **Node tools → Share contact**. The radio transmits a zero-hop advert for that contact. |

A received contact card opens a confirmation before adding the entry. Verify the key independently, especially on a channel where anyone can claim a name. If a link is too long for one part, exchange a QR code instead.

## Transfer an advert packet

For a complete MeshCore advert in hexadecimal, use **Contacts → + → Import advert packet**. The radio must be connected. The input must decode to at least 98 bytes. **Import sent** indicates the command was submitted. Check the contact list for the result.

To obtain a packet from your own list, open a contact and choose **Node tools → Export contact**. A packet differs from a 64-character public key or a `meshcore://` contact link. Use the matching import method.
