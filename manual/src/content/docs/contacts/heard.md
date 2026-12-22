---
title: "Find heard devices and watch nodes"
description: "Interpret advert history, add an unsaved node and enable optional watch alerts."
sidebar: { order: 3 }
---

Open **Contacts → Heard** to see which nodes your phone or radio has recorded. The list shows adverts received while the app was connected, plus contacts saved on the radio; it is not a complete history. An **advert** is a node announcement. Seeing one tells you about an observation at a particular time. It doesn't establish whether the node is still online or within direct range.

## Check where an observation came from

| Label | Meaning |
| --- | --- |
| **Heard live** | Meshbase accepted an advert event from the connected radio. The observation time comes from this phone. |
| **Sender clock** | The radio contact's advert timestamp came from the sender. The age is measured from that timestamp, not from a live observation by this phone. |
| **Recorded on this phone** | No advert timestamp was available, so the age is measured from when this phone first recorded the row. |
| **Radio record** | A contact record on the radio supplied, or confirmed, the advert details. It can appear with or without a live observation. |
| **On radio** | The key matches a current radio contact. You can open its usual contact tools. |
| **Not on radio** | A local observation exists, but the radio has no matching saved contact entry. |

Type, age, clock label, `Radio record` and `On radio` share one wrapping line on each row, for example `Repeater · 1h ago · Sender clock · Radio record · On radio`. An unsaved node's detail page calls the phone observation clock `Observed by this phone`.

Open an unsaved entry to inspect its public key, times, type and advertised position when available. The contact route is outbound. It doesn't show which repeaters carried this advert to you.

To save the node, verify the full key, connect the radio and tap **Add to contacts**. A key-only observation might lack the name or type required. In that case, choose **Copy public key** and obtain the missing details from the owner, or [scan their QR code](/contacts/add/).

## Watch a node without using a contact slot

1. In **Contacts → Heard**, tap the eye icon for **Node watchlist**. Connect your radio first if Meshbase has no stored identity.
2. Search **Available** by name or public key. Tap the short key to check the full value.
3. Tap **+** beside the saved or heard node. It moves to **Watching**. Watches begin silent.
4. Tap the bell to enable advert alerts for this node. Tap it again to silence them, or use **−** to remove the watch.

![Node watchlist with an empty Watching section, a search field and instructions for adding nodes](/screens/watchlist.webp)

*Search by name or public key to add your first node. Use the bell if you also want advert alerts.*

Watching is local to the phone and radio. It doesn't poll the node, transmit your location or consume a radio contact slot. For example, watch a trailhead repeater before a trip to learn when your phone next receives its advert.

## Why didn't I get an alert?

Check Android notification permission, your radio connection, the bell and quiet hours. Meshbase must receive a fresh advert event. Restoring a contact from the radio doesn't trigger one, and missed events aren't replayed.

Watch alerts for the same node are spaced at least five minutes apart, or longer if your configured cooldown is longer. An enabled watch alert takes precedence over a favourite or repeater alert for that advert. The latest watch notification replaces the previous one for this radio.

:::caution
**Clear heard devices → Clear heard** removes this radio's local observations, unsaved names and alert cooldown timestamps. Contacts, messages, watches and bell choices remain. A fresh advert can alert immediately. Cached entries can reappear at the next contact sync.
:::

## Announce your own radio

On a main tab, open the three-dot **Advert actions** menu. **Advert to nearby radios** (**Zero hop**) sends an announcement for nearby listeners. **Advert through the mesh** (**Flood**) allows it to travel through repeaters and uses more airtime. Choose the shortest reach that serves your purpose. A queued advert gives no guarantee that anyone received it.
