---
title: "Protect your identity and manage resets"
description: "Distinguish phone history, radio pairing, identity keys, reboot and factory reset."
sidebar:
  order: 4
---

Before maintenance, confirm the connected radio name and public key. Finish or cancel outstanding work in Outbox and make a [phone backup](/settings/backups/). Radio maintenance is under **Settings → MeshCore → Maintenance**. Availability depends on the connection and firmware.

![Maintenance menu with Bluetooth PIN, private key controls, reboot and factory reset](/screens/maintenance.webp)

*For a simple restart, choose Reboot radio. Factory reset erases the radio’s configuration.*

## Choose the least disruptive action

| Goal | Control | Effect |
| --- | --- | --- |
| Restart the device | **Reboot radio** | Interrupts the connection. Expect to reconnect. |
| Change Bluetooth access | **BLE PIN** | Saves the pairing PIN for the next radio boot. |
| Remove chat data on this phone | **Settings → App → Clear message history** | Removes local messages, unread marks and queued work. Keeps contacts, channels and settings. |
| Move an existing node identity | **Import private key** | Replaces the radio’s identity. Other stations may see a different node. |
| Erase radio configuration | **Factory reset** | Erases radio contacts, channels and settings. An app backup does not recreate them. |

## Change the Bluetooth PIN

Choose **BLE PIN**. Enter a six-digit number from 100000 to 999999, then enter the same value again. Store it somewhere private. Reboot the radio when you can tolerate an interruption. Use the new value when Android asks to pair.

:::caution[Zero removes the pairing barrier]
The special value 0 disables the PIN. A nearby phone could connect without pairing and reach maintenance functions. Leave a PIN set on equipment you take into public spaces.
:::

## Understand the three credentials

- **Public key** identifies a node. Compare it with the operator through a trusted channel before relying on a contact name.
- **Private identity key** allows another radio to act as that node. Keep it secret. Never send it in chat, paste it into a support request or include it in a screenshot.
- **Channel key** grants access to a shared channel. Treat invitation links and QR codes as credentials. Anyone holding the shared key may be able to participate under an arbitrary display name.

A Bluetooth PIN protects a nearby connection. It is independent of these keys and the passphrase used for backup files.

## Handle an identity transfer

Only use these controls for equipment and identities you administer. For routine contact sharing use a public contact card.

1. If preserving an identity, choose **Export private key** in private. Read the warning and authenticate with the phone screen lock when prompted. Export can be unavailable on some radios.
2. Store the key in protected storage. Meshbase shields the display from screenshots, but anyone physically viewing it can still copy it. If you use the clipboard, clear sensitive content afterwards.
3. Before **Import private key**, preserve the destination radio’s current identity separately if you may need it again. The import expects a 64-byte key represented as 128 hexadecimal characters.
4. Review **Replace the radio identity?** and cancel if there is any doubt. After a confirmed change, reconnect and verify the public identity before sending or restoring. Avoid operating two devices under the same identity.

## Clear history or reset deliberately

For one noisy channel, consider [message retention](/chats/filters/) first. **Clear message history** affects all local messages and unsent queue entries. Read **Clear all message history?** before choosing **Clear history**. It cannot recall transmitted messages.

Before a factory reset, record the settings you will need, preserve channel access separately and confirm that you can reconnect. Select **Factory reset** only after reading the confirmation. Do not assume a reset removes copies of messages already saved on phones or other radios.
