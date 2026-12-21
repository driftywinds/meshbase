---
title: "Manage Outbox and retries"
description: "Interpret delivery states, control queued messages and avoid duplicate retries."
sidebar: { order: 3 }
---

Open **Chats → Outbox** in the top bar, beside Search. To locate a particular pending message, hold its bubble and choose **View in outbox**. Check the conversation name, text preview and queue position before changing anything.

![Outbox with no pending messages, a pause switch and a retry limit control.](/screens/outbox.webp)

*An empty Outbox means nothing is waiting to send. Check the direct chat for an acknowledgement.*

## What happened to my message?

| Status | What you know |
| --- | --- |
| **Waiting to send** | The message is queued locally. Check the connection, pause switch and any waiting notice. |
| **Sending** | Submission to the radio has begun. Wait for the result. |
| **Sent to radio** | The radio accepted the message. A direct acknowledgement may follow. Channels have no recipient acknowledgement. |
| **Acknowledged (ACK)** | The radio matched an acknowledgement to this direct send. This can't tell you whether someone read it. |
| **Unconfirmed** or **No ACK** | A reply didn't arrive in time or the outcome is uncertain. The original may have arrived. |
| **Failed locally** | Meshbase encountered a problem before submission. Check the message and recipient. |
| **Rejected** | The radio explicitly refused the request. Review the cause before retrying. |
| **Cancelled** or **Expired** | Waiting work was stopped before submission. |

To see text beside the status icons, choose **Settings → App → Delivery status display → Descriptive**. Hold a bubble for its time, status, attempt and any radio measurements.

## Control waiting messages

1. Turn on **Pause chat sends** while you review the queue. New chat messages wait too. This doesn't stop a submission already underway or pause foreground CLI commands.
2. Open **Message options** on a waiting entry. **Move to front** prioritizes it. **Move draft to front** moves the waiting parts together in order.
3. Choose an expiry of **15 minutes** or **1 hour** for information that will go stale. **Remove expiry** clears the deadline. You can also **Cancel send**, **Cancel this part** or **Cancel remaining parts** as available.
4. Turn off **Pause chat sends** to resume. Pause, order and deadlines persist across restarts.

For example, if part 1 of 3 was accepted and the meeting point changes, cancelling the remaining parts leaves part 1 in circulation. Send a clear correction if necessary. Meshbase cannot recall a transmission.

## When the queue looks stuck

Meshbase waits for radio responses between submissions. A burst of direct sends can occupy the radio's eight acknowledgement slots. Wait for the next required slot to clear. If the radio supplies no timeout and the queue stays blocked, reconnect to reset the window. Check uncertain outcomes before resending.

**Busy radio retries** applies only when the radio explicitly reports a full queue for a direct message. Choose **Off** or one to three retries. The default is two. This setting doesn't resend every message that lacks an acknowledgement.

:::caution
A late acknowledgement can still arrive. Retrying an unconfirmed message may send a second copy. Check the conversation first, then use **Retry** in Outbox if you still need to send it. For repeated direct failures, **Discover route** may be available. See [Check a contact's route](/contacts/paths/).
:::
