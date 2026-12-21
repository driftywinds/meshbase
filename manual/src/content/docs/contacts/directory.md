---
title: "Organize contacts and free radio slots"
description: "Set local aliases, add private notes, archive contacts and restore them safely."
sidebar: { order: 2 }
---

Use **Contacts** for the radio's current list. Open **Contacts → Archive** for the **Contact directory**, which includes entries kept only on this phone. The radio slot counter shows how close you are to the device's limit.

## Tell similar names apart

Search Contacts by display name, radio name or public-key prefix. Tap **Sort contacts** to switch between **Last heard**, **A–Z** and **Last modified**. The arrow reverses the order. Last heard uses the sender's advert time. Last modified uses the radio's clock.

![Contacts with sort controls above a chat contact and a repeater, both names hidden.](/screens/contacts.webp)

*Use the sort button to choose a field, then tap the arrow to reverse the order.*

Open a contact and check the **Public key**. Under **Details**, choose the pencil beside the name you want to change.

- **Local name** changes the label shown on this phone. For two contacts called Alex, try `Alex · West team` for one. Clear the alias to return to the radio name.
- **Node name** updates your radio's contact entry. A later advert can replace this name. This doesn't rename the other person's device.

Swipe left on a Contacts row to toggle its favourite status, or choose **More → Add to favourites**. Swipe right on a chat contact to open its conversation. These directions apply to a left-to-right layout. Favourite contacts also appear in [Field mode](/maps/field-mode/).

## Add groups and private notes

1. Choose **Contacts → Archive**. Find the entry by name, group or public key.
2. Tap the row. Verify the key, especially if there's a **Shared name** label.
3. Enter comma-separated **Groups**, for example `Family, Field team`. The field allows 160 characters. **Private notes** allows 2,000.
4. Tap **Save locally**. Search for `Field team` to see contacts with that label.

Groups help you find people. They don't create a channel or send a group message.

## Free slots without losing chat history

![Contact directory toolbar with the radio slot count, search box and contact filters](/screens/archive.webp)

*Use On radio to find entries occupying slots and Local only to check what you’ve archived.*

1. Connect the radio. In the directory, choose **On radio** or **Review**. Review suggests non-favourites with an advert timestamp older than 90 days. An inaccurate sender clock can put an active node here.
2. Select the checkboxes beside the entries you want to archive. Favourites and unknown contact types cannot be selected.
3. Tap **Archive selected** and check the names and key prefixes. Confirm **Archive** to save a local snapshot and remove the selected entries from the radio.
4. Check **Local only** and the slot counter. If a batch stops after an error, check which entries moved before selecting the remainder.

## Restore or forget an entry

Under **Local only**, open the entry's menu and choose **Restore to radio → Restore**. You need a connection, a free slot and a known contact type. A matching key or a conflict with the key prefix of an existing contact can prevent restoration.

:::caution
Restored entries start with permissions off and no saved route. Review [contact flags](/contacts/tools/) and [paths](/contacts/paths/) before using special features. **Forget local copy** deletes the private notes and snapshot. Chats and Heard records remain.
:::

**Remove contact** on the normal contact page removes the contact from the radio and device while keeping message history. Use the directory archive workflow when you want a copy to restore later. [Archiving a chat](/chats/inbox/) only changes how Chats is organized.
