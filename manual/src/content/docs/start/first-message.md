---
title: "Send your first message"
description: "Run a two-person test with a shared channel and a direct message, then read the outcome."
sidebar:
  order: 2
---

For a useful first test, put two companion radios within direct range and have each person open their own phone. A working test starts with a shared plan. Agree on a channel and a short reply like “Heard Oak 1”.

## Check both ends

1. On each phone, open **Settings → MeshCore** and confirm the connected radio’s name. Check that frequency, bandwidth, spreading factor and coding rate match.
2. Check that both radios have the same channel configuration. Two channels can share a display name while using different keys. The standard Public channel is a convenient test when you intend everyone listening to hear it.
3. Start with a neutral test phrase. Keep names, personal data, exact positions and secrets out of shared channels.

## Try a channel

1. Select **Chats**, then the channel under **Channels**. If it’s missing, check **Settings → MeshCore → Manage → Channels**. A full radio needs a free slot before you can add a new channel.
2. Type a short message such as **Oak 1, radio check**. Watch the byte count below the typing pill. Keep this first test to one part.
3. Tap **Send** once. Look in **Chats → Outbox** if the message waits. The phone can queue work while the radio is busy.
4. Ask the other person to reply with the phrase you agreed on. A channel send can finish when your own radio accepts it. You need a reply or confirmation from the listener to know they heard it.

## Try a direct message

Have each person share a public contact card or send an advert from the three-dot menu. Use a zero-hop advert for a nearby test. Check **Contacts → Heard** for the other node and add it if needed. Verify the public key with the other person, especially if several entries have the same name.

Open the chat contact and start a direct conversation. Send **Oak 2, direct check**. Inspect the message status. An acknowledgement is a matching response from the far end. It cannot tell you whether the person read your message.

| Result | Next step |
| --- | --- |
| Both people can hear each other | Try a slightly longer message. Compare the part count with the first test. |
| Outgoing message stays queued | Open Outbox and check connection, pause state and earlier sends. |
| They heard it but you see Unconfirmed | A return acknowledgement can be missed. Confirm with the recipient before retrying. |
| Only one direction works | Swap who sends first. Check both radios, the saved paths and each end’s latest readings. |
| No channel message arrives but direct works | Recheck the channel key, selected channel and any local message filters. |

:::caution[Prevent duplicate test messages]
A resend is another transmission. A late acknowledgement can change an earlier result. Look at the original message and [Delivery insights](/insights/delivery/) before sending the same text again.
:::
