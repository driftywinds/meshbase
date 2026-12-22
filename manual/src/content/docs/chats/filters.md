---
title: "Manage noise and message retention"
description: "Mute a channel, review hidden messages and set automatic deletion for a channel."
sidebar: { order: 7 }
---

Choose the control based on what you want to keep.

| Goal | Control |
| --- | --- |
| Read messages later without alerts | Mute the conversation. |
| Keep certain incoming messages out of Chats | Set a message filter and review matches separately. |
| Remove old channel history from the phone | Set a retention period for that channel. |

## Change alerts for one conversation

In a channel, choose **More → Channel settings → Channel notifications**. Choose **All messages**, **Mentions only** or **Muted**. These settings work locally without fetching the channel key. In a direct chat, open **More → Mute conversation**. Choose **Unmute conversation** to allow alerts again.

For a radio named Ravi, **Mentions only** looks for `@[Ravi]` or `@Ravi` as a complete mention in the message body, ignoring case. The sender's name doesn't count. Muting an alert leaves the incoming message and its unread count in Chats.

## Set a message filter

Open **Settings → App → Message filters**. You can also reach these same rules from **Channel settings → Message filters**. Changes affect future arrivals on this phone.

![Message filters with controls for blocking contacts and sender names, hiding phrases and repeats, and reviewing hidden messages.](/screens/message-filters.webp)

*Use Block contact for direct messages or Block channel name for a sender across channels.*

- **Block contact** diverts direct messages from a selected chat contact. Meshbase uses the public-key prefix the radio supplies. Contacts sharing that prefix can be affected together. CLI replies are unaffected.
- **Block channel name** matches the entire claimed **sender name** across all channels, ignoring case. For example, blocking `Beacon` also matches `BEACON`, but leaves `Beacon North` alone.
- **Hide phrase** matches text anywhere in a channel message, ignoring case. A rule for `test` also matches `contest`. Choose a distinctive phrase.
- **Hide repeats** catches identical bodies from the same claimed sender in one channel less than a minute apart. The recent list resets after changing rules or restarting the app.

These rules can't stop anyone transmitting. A channel sender can change names, and someone else can use the same name.

## Recover a hidden message

Open **Message filters → Hidden messages**. Matches skip normal chat notifications and unread counts. Choose **Restore** to append an item to its conversation as unread without a notification, or **Discard** to remove it. Restoring leaves the rule in effect. Unblock the contact or name, or remove the phrase, to let future messages through.

:::caution
The review list keeps only the latest 200 matches across conversations. Older entries drop off. Clearing history removes corresponding hidden messages. Filters and hidden messages are excluded from portable backups and reset when switching to a different radio.
:::

## Automatically delete old channel messages

1. In the channel, open **More → Channel settings → Message retention**.
2. Choose **7**, **30**, **90** or **365 days**. Read the preview. Selecting a period alone makes no change.
3. Tap **Enable deletion**. At the next app launch or radio sync, Meshbase deletes messages older than the selected period using the phone's receipt time.
4. To stop future deletions, choose **Keep forever** and **Turn off**. Keeping everything is the default.

![30 days selected in Message retention before enabling deletion](/screens/retention-preview.webp)

Unread, hidden and restored messages can expire. Starred messages, queued or sending messages, drafts and direct chats are protected from this channel cleanup. Star important instructions before enabling deletion.

Retention stays on this installation and is excluded from backups. Turning it off cannot recover expired history. **Clear all messages** in a conversation is a separate, immediate deletion after confirmation.
