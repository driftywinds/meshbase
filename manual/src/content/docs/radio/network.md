---
title: "Flood scopes, path hashes and auto-add"
description: "Control flood forwarding, route hash width and which heard nodes the companion stores."
sidebar: { order: 6 }
---

Connect the companion and open **Settings → MeshCore → Manage → Radio settings → Network**. Note the current values before editing them. A dash can mean that the radio supplied no value. If you expected a saved setting, refresh the connection before replacing it.

## Choose a flood scope

Scope helps determine which repeaters forward flooded traffic. A scope key and a channel key have different jobs. Changing one leaves the other alone.

### For the current session

Open **Session flood scope**. The **Flood scope** dialog shows the default name when available. Choose one of these actions.

- **Use default scope** returns to the radio's saved setting.
- **Send unscoped** selects unscoped flooding for this session.
- **Set session key** accepts a 16-byte key written as 32 hexadecimal digits.

![Flood scope choices for using the default, sending unscoped or setting a session key](/screens/flood-scope.webp)

These actions set a preference for subsequent traffic. They don't send a test message. After a temporary test, choose **Use default scope**. Check your selection again after reconnecting.

### For future sessions

1. Open **Default flood scope**.
2. Enter the scope name, a comma and the 32 hexadecimal digits of the supplied key. The name must fit in 30 UTF-8 bytes and cannot contain a comma or a null character.
3. Tap **Save** and check the displayed scope name. Select **Use default scope** if you had a session override.

To remove the saved default, empty the entire field and save. Cancel to keep it unchanged. Keep the populated editor out of screenshots because it can display the key.

## Path hash mode

On companions reporting firmware code 10 or higher, select **Path hash mode** and enter **1**, **2** or **3** bytes per hop. Meshbase displays byte counts, so enter `2` for a two-byte hash even if another tool calls that mode 1.

Longer hashes take more packet space but reduce the likelihood of different repeaters sharing a short identifier. Use the width expected by your network. A [saved route](/radio/paths/) also carries its own width. Changing this setting won't turn existing route bytes into wider identifiers.

## Auto-add config

On firmware code 14 or higher, open **Auto-add config**. The row says in words what the radio will do. Enter two decimal integers separated by a comma in the editor: the first selects behaviours using a mask from 0 to 255 and the second is a hop value from 0 to 64. `0` means no limit, `1` means direct only and a higher value allows up to one hop fewer than the number.

| Add this value | Behaviour selected |
| --- | --- |
| 1 | Permit overwriting a stored contact |
| 2 | Add chat nodes |
| 4 | Add repeaters |
| 8 | Add room servers |
| 16 | Add sensors |

For example, `6,2` combines chat nodes and repeaters up to one hop away and leaves overwrite off. With **Manual add** on, the row shows **Chat, repeater · up to 1 hop**. While **Manual add** is off under **Other parameters**, the radio ignores the type choices and adds every type. Check [Radio activity](/tools/nearby/) for a full contact list or overwrite notice.

:::caution
Enabling overwrite can displace a radio contact when slots fill. Review **Contacts → Archive** and your radio's available slots before enabling it.
:::

## Other parameters

Under **Advanced → Other parameters**, Meshbase edits four values together. Preserve all fields you do not intend to change. In order, enter manual add (0 or 1), telemetry mode (0–63), advert location policy (0 or 1) and multi-acks (0–255), separated by commas. Check the meaning of the numeric modes for your firmware before saving. Range validation alone cannot tell you which telemetry or location details will be shared.

For **Allowed repeat frequencies**, **Client repeat** and **Tuning parameters**, see [Radio tuning](/radio/tuning/).
