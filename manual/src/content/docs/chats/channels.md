---
title: "Join, create and share channels"
description: "Manage radio slots, channel keys and QR codes, and check who appears in a channel."
sidebar: { order: 6 }
---

Connect your radio and open **Settings → MeshCore → Manage → Channels**. Each configured channel uses a radio slot. If someone offers you a QR code, scanning it avoids typing the channel key.

## Join by QR code

1. Tap **Scan channel QR** at the top and allow camera access if prompted.
2. Scan the other person's channel code. A [contact QR code](/contacts/add/) belongs in Contacts.
3. Verify the name and any region information, then tap **Add channel**. This saves the channel to an empty slot. The optional region in a code leaves your radio's flood scope unchanged.
4. Open **Chats → Channels** and tap the channel to start reading.

If the name or key already exists, check the existing entry. If Meshbase cannot confirm an empty slot, refresh the channel list and check the connection. When the radio is full, decide which channel you can remove before trying again.

## Create a channel or enter a key

Tap **+** and enter a short **Channel name**. Stick to 31 UTF-8 bytes or fewer for compatibility. Choose how members will get the same key.

| Method | When to use it |
| --- | --- |
| **Generate key** | Create a new group. Save it, then share its QR code privately. |
| **Hashtag key** | For an open channel, use a name starting with `#`, such as `#trail`. Other users can derive the key from the same name. |
| **16-byte key in hex** | Join with an existing key. Enter 32 hexadecimal characters. An all-zero key is invalid. |

Tap **Save**. To rename a channel, tap its row, edit the name and save with the existing key. **Replace key**, **Generate key** and **Hashtag key** change what the other radios need to communicate. Coordinate changes with the group.

## Share the saved channel

Tap its row in **Channels**, choose **Show saved channel QR** and confirm your Android screen lock. If you've just edited the channel, save it first and reopen it. The code represents the saved radio settings.

:::caution
Anyone who gets the channel key or QR code can read and send channel traffic with that key. Show it only to intended members. Removing your local channel cannot revoke anyone else's access.
:::

## Inspect a channel from Chats

Tap the channel name or avatar for **Channel info**. A connected radio can return the key, so opening this view may ask for screen-lock verification. Use **More → Channel settings** for [alerts, filtering and retention](/chats/filters/) without reading the key.

![Public channel info while disconnected, with Message retention and the channel sender warning](/screens/channel-info.webp)

**Participants** lists names seen in channel traffic on this phone. A person who hasn't posted can be absent, and two people can use the same name. The shield beside a sender warns that the name is unverified.

If someone writes `#trail`, tap its shortcut to open that channel when exactly one other joined channel matches. An unknown hashtag won't join a channel.

:::tip
**Path hash size** affects radio routing beyond the current conversation. **Region scope** changes the [session's flood scope](/radio/network/). Leave both alone when you only need to change channel alerts.
:::

## Remove a channel or send special data

Use **Remove channel** in Channel info or the delete action in the radio's channel list. Confirm the channel carefully. This clears its radio slot and leaves existing message history on the phone.

The separate **Send channel data** button is for applications expecting binary packets. Only use it with an agreed format. Enter a hexadecimal type from `1` through `FFFF`, then a hexadecimal payload of up to 165 bytes. For ordinary text, use Chats.

An incoming bubble like `[data 0x1] 4142` shows the data type followed by the raw bytes in hexadecimal. The application that sent it determines what those bytes mean.
