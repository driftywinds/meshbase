---
title: "Set up your first radio"
description: "Install the Android app, pair a MeshCore companion, check its settings and reach the Chats screen."
sidebar:
  order: 1
---

Allow about ten minutes with your phone and a powered MeshCore companion radio. If someone else set up the radio, ask whether it already works with your local mesh. You can keep its settings throughout setup.

## Before you install

- **Phone** — Meshbase 2.0.2 is for Android. You can explore the app without a radio, but a phone by itself cannot send LoRa messages.
- **Radio** — Use a board running **MeshCore companion firmware**. A repeater, room server or sensor is a node you can interact with through a companion. Check the firmware role before trying to pair. Meshbase uses companion firmware v1.19.0 (protocol code 14) as its reference. Older radios may offer fewer tools.
- **Network** — For a first test, ask someone nearby to listen on an agreed channel. Ask for their frequency, bandwidth, spreading factor and coding rate. Use a compatible antenna and settings appropriate for your equipment and location.

## Install the Android app

Choose Google Play or a GitHub APK. Using one source for later updates is simplest.

### From Google Play (closed testing)

Use the same Google account for every step.

1. Join the Google Group [meshbase-closed-testing@googlegroups.com](https://groups.google.com/g/meshbase-closed-testing).
2. Open the [Meshbase testing page](https://play.google.com/apps/testing/com.dw.meshbase) and tap **Become a tester**.
3. Follow the link on that page to install Meshbase from Google Play.

If the page says the app isn’t available, check that you joined the group with the Google account you are signed in with. A new membership can take a while to be recognised.

### From GitHub

1. Open the [v2.0.2 release](https://github.com/driftywinds/meshbase/releases/tag/v2.0.2) on the phone and expand **Assets**. Most current phones use [arm64-v8a](https://github.com/driftywinds/meshbase/releases/download/v2.0.2/meshbase-2.0.2-arm64-v8a.apk). Choose **armeabi-v7a** for 32-bit ARM Android or **x86_64** for a compatible Intel or AMD Android environment. Check the device specification if unsure.
2. Download the matching **.apk**. The **.aab** is an app bundle for distribution. Source archives contain project files. **SHA256SUMS** lists checksums for verifying downloads.
3. Open the APK from Downloads. If Android requires permission to install from this source, review the source and grant it to the browser or file manager you used. Select **Install**. You can turn that permission off again afterwards.

### Open the app for the first time

Open Meshbase. Allow nearby device access for Bluetooth discovery when requested. Older Android versions may ask for location access to scan. Notification permission lets Meshbase alert you to incoming messages.

:::tip[Updating an existing installation]
Make an [encrypted backup](/settings/backups/) first. Update from Google Play, or install the newer APK over a copy that came from GitHub. If Android refuses the update, check the architecture, signing source and whether you already have a newer build. Uninstalling or clearing app data can erase history that the radio cannot restore.
:::

## Complete the setup screens

1. **Connect Bluetooth.** Turn on Bluetooth and bring the companion close. Select the radio you recognise and respond to Android’s pairing prompt if shown. Use the PIN configured on that radio. Wait for Meshbase to read its details.
2. **Choose radio settings.** Choose **Keep current** for an already configured radio. Otherwise compare the local values with a starter preset, including **India (Meshbase)** if appropriate, or choose **Custom…**. Review the impact before **Apply preset**. Verify **Radio reports** matches the intended values. A working phone connection alone tells you nothing about the selected LoRa network.
3. **Name this node.** Keep the name or enter a recognisable public name of 1–31 UTF-8 bytes. Accented characters and emoji can use several bytes. **Save name and continue** writes the name and sends a zero-hop advert. Nearby listeners can see it. Choose **Keep current** to avoid this write.
4. **Join the Public channel.** Let the app check all slots. If you want the shared channel and there’s room, choose **Add Public channel**. If a different channel already has that name, it stays unchanged. Use **Check again** after a failed read. You can also **Add a first contact (optional)** or continue without one.
5. **Finish.** Check the radio identity in **Settings → MeshCore**, then go to **Chats**. Follow [Send your first message](/start/first-message/) with a second station.

## If you skip or get interrupted

**Skip setup** or **Continue without a radio** saves the choice on the phone. It does not undo earlier changes you confirmed. If an unfinished setup resumes without a connection, reconnect first. After skipping, connect from the toolbar and manage tuning, node name and channels in **Settings → MeshCore**.

If a write was unconfirmed, reconnect and read the values before repeating it. A lost reply can leave the correct value on the radio. For pairing or silence, use the [troubleshooting sequence](/insights/troubleshooting/).
