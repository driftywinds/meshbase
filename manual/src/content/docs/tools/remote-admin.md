---
title: "Repeaters, room servers and sensors"
description: "Log in to a remote node, request status, distinguish room posts from commands and manage saved passwords."
sidebar: { order: 2 }
---

To administer a remote node, connect your own companion, then open **Contacts → the saved node**. Confirm its type and public key. Two operators can choose the same display name.

| Contact type | How to interact |
| --- | --- |
| Chat | Choose **Message** for ordinary direct messages. The infrastructure **Admin** panel is absent. |
| Repeater | Use **Node tools** for paths or telemetry. Log in with administrator access to issue commands. |
| Room server | Log in before using **Message**. A permitted message becomes a room post. Administrators use **CLI transcript** separately. |
| Sensor | Try **Request telemetry** for readings. Use an administrator login for configuration commands. |

A repeater or sensor can appear under Chats because it has a command history. It cannot receive an ordinary chat message. If a contact appears to have the wrong type, select **Node tools → Refresh from radio** to read its current stored record by full public key.

![Repeater contact showing Node tools and the Log in action under Admin](/screens/repeater.webp)

*You can check a repeater’s route before logging in. Log in to request its status.*

## Log in

1. In the contact details, choose **Admin → Log in**. For a repeater, room server or sensor the **Admin** card is directly below the message or note, above **Node tools**. While logged out, this is the only action in **Admin**.
2. Enter the remote node password supplied by its operator. It must fit within 15 characters and 15 UTF-8 bytes. The companion's Bluetooth pairing PIN serves a different purpose.
3. Decide whether to enable **Remember password** on this phone and submit the dialog.
4. Wait for **Logged in** or **Login failed**. A send confirmation alone means the request left the companion. The remote node must answer before the other actions appear.

**Remember password** stores a password in Android Keystore-backed storage under the node's full public key after successful login. The next login dialog can prefill it. To forget it, log out if needed, turn **Remember password** off and log in successfully again. A cancelled or failed attempt does not clear the saved password.

## Check status and permissions

Select **Admin → Request status**. The **Response** dialog shows printable text when possible and hexadecimal bytes otherwise. The format depends on the remote firmware.

![Admin actions after login including Request status, CLI transcript and Log out](/screens/admin-actions.webp)

After reconnecting, Meshbase asks the companion which remote sessions still exist. A restored session does not report the permissions granted by the remote node. If you can open a room but posts receive no response, check posting permission with its operator. Guest access can allow login without posting. Command access can also require a separate administrator role.

## Send an authorised command

1. Open **Admin → CLI transcript**. This action requires a compatible companion reporting firmware code 14 or newer. Use the contact's transcript when targeting a remote node. The [CLI console](/tools/console/) runs on your own companion.
2. Check the target name and login state. If the session expired, use the login action in the transcript toolbar or return to **Admin**.
3. Enter one command specified by that node's firmware documentation. Stay within 160 UTF-8 bytes. Send once and wait for a reply.
4. Read the transcript for the returned data. Commands have no recipient acknowledgement. If the reply is missing, check status or read back the setting before repeating a write.
5. Choose **Log out** when finished. This ends the session and leaves your saved password preference intact.

:::caution
A room's **Message** composer can publish what you type to other participants. Use the password dialog for login and the separate CLI transcript for commands. Command replies stay in the transcript, so avoid entering secrets into it.
:::

## Other operations

- **Node tools → Request telemetry** asks for a sensor payload. See [Readings](/telemetry/readings/) for decoding and saved history.
- **Node tools → Discover path**, **Advert path** and **Trace path** help diagnose [route problems](/radio/paths/). These remain available without an administrator login.
- **Share contact** asks the companion to send the stored contact advert nearby. **Export contact** displays a **Contact packet** for use with **Import advert packet**.
- **Binary request** and **Anonymous request** are available under **Admin** after login for these three node types. See [Packet tools](/tools/packets/) for input limits.

If **No reply from the radio** appears, check [Radio activity](/tools/nearby/#radio-activity) for a late event, verify the companion is still connected and inspect the route. A timeout alone cannot distinguish bad credentials from an unreachable node.
