---
title: "Back up and restore a phone"
description: "Create a passphrase-protected .mbak file and merge selected sections for the same radio."
sidebar:
  order: 3
---

Open **Settings → App → Backup and restore** after pairing with the intended radio. Check its identity first. Meshbase uses the radio identity to decide which backup belongs here. The backup protects phone data. Restoring it does not configure the radio.

## Choose what to save

| Section | What to consider |
| --- | --- |
| Chat history and saved notes | Direct and channel text, drafts, local conversation information and notes may contain names, meeting points or coordinates. |
| Contacts and private notes | Useful for rebuilding the phone directory. Radio permission flags are excluded. |
| Appearance and toolbar settings | Restores eligible preferences. Keep your original custom font file separately. |
| Sensor readings including locations | May reveal where equipment has been deployed. Large histories can increase the file size. |

The maximum file size is **32 MiB**. CLI transcripts, private keys, PINs, passwords, radio credentials, connection addresses, channel configuration, offline maps and coverage logs are excluded. Keep separate copies of map sources and export important trails or sensor data using their own tools.

![Backup and restore with section checkboxes above Create encrypted backup and Restore from file.](/screens/backup.webp)

*Check the selected sections before either action. The same choices control what you save or restore.*

## Create a backup

1. Select the sections you need. The initial screen selects all sections. Leave at least one checked.
2. Tap **Create encrypted backup**. Enter a unique passphrase of **12–512 characters** and repeat it exactly. If the entries differ, the app saves nothing.
3. Choose a destination in the Android file picker. Select local storage if the file must remain offline. A document provider may sync to a cloud account.
4. Wait for **Encrypted backup saved**. Find the timestamped `.mbak` file in the destination and check that it has a nonzero size.
5. Keep a second copy away from the phone if you need protection against losing it. Store the passphrase separately. Keep the last known good backup until the replacement is verified.

:::caution[Before replacing a phone]
A lost passphrase cannot be recovered. Preserve access to the same radio identity. Changing the radio’s identity before migration can prevent restoration. Android automatic app backup and device transfer are disabled for Meshbase.
:::

## Restore selected data

1. On the destination phone, pair with the same radio. If this phone already holds important data, create its own backup first.
2. Select only the sections to import. Tap **Restore from file** and select a trusted Meshbase backup.
3. Enter the original passphrase. Review **Restore on this phone?** and compare the listed sections with your intention. Cancel if the section you need is missing.
4. Tap **Restore** once. Wait for the result. Close and reopen Meshbase to reload history and preferences.
5. Verify a known message, private contact note and sensor timeline. Check that nothing unexpected is queued in Outbox.

## What happens when records overlap?

Existing entries take priority. A sensor that already has readings on the destination is skipped rather than merged sample by sample. Restored contacts appear in the local directory. They do not consume radio slots automatically.

Queued and in-flight messages restore as cancelled. Accepted direct sends without confirmation restore as unconfirmed. The restore process cannot safely infer what reached the other station, so it never transmits restored messages.

## Recover from an error

- **Different radio** — reconnect to the original identity. A matching display name is insufficient.
- **No selected sections** — select an area actually included in the file.
- **Cannot restore** — check file size, exact passphrase and whether the file copied completely. Try the previous known good backup.
- **Cannot save** — check free space and permission to write to the destination. Try fewer sections in separate files.
