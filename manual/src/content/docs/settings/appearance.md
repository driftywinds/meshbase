---
title: "Customise appearance and controls"
description: "Change colours, text size, app font and delivery labels, then arrange the toolbar and keyboard behaviour."
sidebar:
  order: 1
---

Open **Settings → App**. Changes here stay on the phone. You can check the result in an existing conversation without transmitting anything.

## Pick a readable theme

Under **Appearance**, choose **Dark** (default), **Light** or **System**. System follows Android’s choice. Under **Accent colour**, select a swatch or enable **Use Android colours** on a compatible phone to use the Android palette. Disable it to pick a swatch again. Open a chat with both incoming and outgoing messages to judge contrast, then check the selected controls in Settings.

Try **Light** outdoors if reflections make Dark hard to read. For larger controls without changing the whole app, open [Field mode](/maps/field-mode/).

## Make messages easier to read

1. Go to **Settings → App → Chat → Text size**.
2. Choose **Small**, **Default**, **Large** or **Extra large**. This scales the message body. Timestamps, headers and the typing area still use their own sizes.
3. In **Delivery status display**, choose **Descriptive** for larger icons and explicit state labels. Choose **Compact** to use icons when space is tight. Both display the same underlying delivery state.
4. Check a long message with the keyboard open. Near the limit, tap the byte count to collapse its explanation or scroll the details. This changes the display only. The byte budget still applies.

![Chat settings showing Delivery status display, Text size and App font together.](/screens/app-chat.webp)

*Use Text size to enlarge message bodies and App font to change the typeface throughout Meshbase.*

Use Android’s font and display size settings if the rest of the interface also needs enlargement. TalkBack users can move between section headings on supported screens. A wider window may switch the bottom navigation to a rail.

## Import or reset a font

- Open **App font** below **Text size** and choose a trusted **TTF** or **OTF** file up to **16 MiB**. It must be a text font containing Latin letters and digits. Colour emoji fonts are excluded.
- Check **Preview app font**. Look carefully at similar characters such as O and 0 or l and 1 before choosing **Apply font**. Check the scripts you actually read in messages as well.
- Tap **Custom · Tap to replace** to select another file. The restore icon beside a custom font is **Restore default font**. It appears after you apply a font.
- If the picker rejects the file, select the extracted font file instead of a ZIP, web font or emoji pack. If the preview looks wrong, cancel.

JoyPixels supplies the reaction artwork in chats. Changing your app font cannot change the recipient’s display or Android’s keyboard.

## Arrange the main toolbar

Scroll to **Main tab toolbar**. Enable or disable **Bluetooth**, **Signal info** and **LoRa scan**. Drag the reorder handles to change the order of selected controls. Bluetooth and Signal info start enabled. LoRa scan starts hidden.

![Main tab toolbar settings with a checkbox and drag handle for each optional control.](/screens/toolbar.webp)

*Check the tools you want to show, then drag their handles to arrange them.*

The three-dot advert menu always stays. The Chats search and Outbox actions have their own functions. To save room on a narrow phone, hide an optional tool you rarely use and check the result in Chats and Map.

## Configure the composer

Under **Composer**, enable **Open keyboard in chats** to focus the typing field when entering a chat. Turn it off if reading history is your usual first action. **Capitalize sentences** requests sentence capitals from the keyboard. Individual keyboards may handle this differently. Review your [quick replies and templates](/chats/compose/) before using them in the field.

At the bottom, **About → Version** identifies the installed build. Include this value when reporting a layout issue, together with the phone’s display size, text size and whether you use a custom font.
