---
title: "Compose, reply and share"
description: "Use the byte counter, numbered messages, mentions, editable templates and coordinates."
sidebar: { order: 2 }
---

In a direct or channel chat, tap the message field to type. Meshbase keeps your draft for that conversation. The send arrow submits the draft. The **+** button inside the field opens the insertion menu.

![Empty direct message field with a plus button, send arrow and byte counter below](/screens/composer.webp)

*Tap the count below the field to check how much text fits in one transmission.*

## Check how many messages you'll send

The small count below the field measures **UTF-8 bytes**. Tap it for an explanation. You can collapse the explanation even near the limit. With large Android text and the keyboard open, scroll the details to read the rest.

- A direct message has **157 bytes** available in one part.
- A channel message has **160 bytes minus your radio's name and the following colon and space**. For example, `Ravi: ` uses six bytes, leaving 154.
- An ordinary English letter usually costs one byte. The character `é` uses two bytes in its single-character form. An emoji may use several.

Long chat text splits automatically. Look for the part count before sending and the notice afterwards. Numbering such as `[1/2] ` consumes space in each part. Extra spaces and quoted text count too. For a time-sensitive update, shorten the draft until it fits one part.

Each part travels separately. A recipient can read the numbers in another client, and a later part can arrive even if an earlier one goes missing. Check individual results in [Outbox](/chats/outbox/). CLI commands must fit a single command.

:::tip
When a complete numbered sequence arrives together from the same sender, look for **Read together** or **Collapse numbered parts**. **Show original parts** restores the separate bubbles. If a part is missing, messages are interleaved or the timing doesn't match, read the originals individually.
:::

## Reply or mention someone

Swipe right on a plain-text message in a left-to-right layout, or hold it and choose **Reply with quote**. Each quoted line starts with `>` above your existing draft. Edit the quote to keep just the relevant words.

In a channel, type `@` at the start or after a space, then part of the person's radio name. Choose a suggestion to insert text like `@[Ravi] `. Suggestions use recent channel names and contacts' radio names. If the token would exceed the available bytes, shorten the draft first.

A mention is ordinary channel text. Everyone with access to the channel can read it. A leading mention can look like a reply in another client. Try `Hello @[Ravi] are you at the gate?` for clarity.

## Adjust typing and reading

In **Settings → App**, enable **Open keyboard in chats** to focus the field when entering a conversation. Turn it off if you usually open chats to read. **Capitalize sentences** asks your keyboard to capitalize the first letter of new sentences.

To enlarge the text inside bubbles, choose **Settings → App → Chats → Text size** and select **Small**, **Default**, **Large** or **Extra large**. This changes message text independently of the rest of the app.

## Customize every quick reply

1. Open **Settings → App → Quick replies**, or in a chat tap **+** and choose **Edit** beside the **Quick replies** heading. Editing from the composer keeps your unsent draft, and the insertion sheet reopens with the updated replies.
2. Edit any row, remove unwanted replies or choose **Add reply**. For example, save `At the meeting point. Waiting for your update.`
3. Tap **Save replies**. Return to a chat, tap **+** and choose the reply to insert it at the cursor. Review before sending.

Removing every row and saving hides quick replies. To get the original set back, choose **Restore defaults** and **Save replies**. These preferences apply across chats on the phone. For longer reusable notes, use [Saved messages](/chats/search/).

## Share a point, contact or text

![Chat insertion menu with options to choose coordinates or share a contact](/screens/insert.webp)

*Open this menu with the plus button inside the message field. Coordinates go into your draft, while a confirmed contact card goes out separately.*

- **+ → Choose coordinates** opens a map picker. Select the point and check the decimal coordinates in the preview before inserting them. Edit or remove the text before sending.
- **+ → Share contact** lets you find a public contact by name or key. Verify the recipient and full key. Confirmation sends a separate card that must fit one part. Your current draft stays in place.
- From another Android app, share text to **Meshbase**, choose a conversation and review the draft. Shared text appends to an existing draft. Tap **Send** only when ready.

## Use a link or location you received

Hold a plain-text message containing a web link, phone number or coordinate pair. Tap the matching row beside its copy icon to copy just that item. This avoids copying the surrounding instructions. Meshbase doesn't automatically visit the link or dial a number.

Tap a coordinate chip below the bubble to **Preview on map**. The temporary marker leaves your saved map view alone. If you're using live maps, opening the preview can request tiles for that area. Select a [downloaded region](/maps/offline-maps/) first if you need to stay offline.

:::caution
A draft can stay on the phone after you leave. Delete sensitive coordinates from the field if you decide against sharing them.
:::
