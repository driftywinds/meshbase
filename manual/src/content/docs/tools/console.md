---
title: "Local CLI and custom variables"
description: "Run a command on the connected companion or edit a firmware-provided variable."
sidebar: { order: 3 }
---

Open **Settings → MeshCore → Diagnostics**. Both tools here operate on the companion connected to this phone. To manage a repeater, sensor or room server over the mesh, use its [remote CLI transcript](/tools/remote-admin/#send-an-authorised-command).

## CLI console

1. Check the device name and firmware in **Settings → MeshCore**. **CLI console** requires a live connection and companion firmware code 14 or higher.
2. Open **CLI console**. Start with a read-only command documented for your exact firmware. The radio determines which commands it accepts.
3. Enter one command in **CLI command**. The protocol requires at least two UTF-8 bytes. The editor allows up to 160 bytes, so non-ASCII text can reach the limit before 160 characters.
4. Tap **Send** once. Wait for the radio's reply or an error below the submitted command before entering another.
5. If you changed a value that also appears in **Radio settings**, reopen that page and verify it. Copy any non-sensitive result you need before leaving the console. The page keeps the exchange in memory.

:::caution
The console passes the command to the connected radio. A configuration change may interrupt the very link you are using. If that happens, reconnect using the updated settings and check the result before trying again.
:::

## Custom variables

1. Open **Custom variables**. Meshbase asks the companion for the names and current values it exposes. Tap **Refresh** if another client changed them.
2. Tap a row. Record the old value and check the meaning and units against that firmware's instructions.
3. Enter only the new value. Meshbase supplies the variable name and separator. Tap **Save**.
4. The list reloads from the radio. Check that the row now shows the intended value. To undo an edit, open the same row, restore the old value and verify again.

![Custom variables when the connected radio reports none](/screens/custom-variables.webp)

**The radio reports no custom variables** means the companion returned no editable entries. This screen edits existing rows only. If the list fails to load, restore the connection and refresh before assuming a variable is absent.

For the local companion's own sensors, open **Advanced tools → Self telemetry**. Use **Telemetry history** there to review [saved readings](/telemetry/readings/) for this radio.
