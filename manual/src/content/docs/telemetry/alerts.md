---
title: "Set a sensor alert"
description: "Set a threshold or stale-reading alert for a node, enable Android notifications and understand when another alert can fire."
sidebar: { order: 3 }
---

Meshbase can notify you when a saved sensor reading falls outside a range or when a reading stops arriving. Each node has **one rule** for the selected companion radio. A rule monitors a single measurement and sensor channel.

## Enable notifications

1. Allow Meshbase notifications in Android.
2. Open **Settings → App → Notification rules**.
3. Enable **Sensor threshold or stale reading**. Review **Quiet hours** and **Cooldown per conversation or alert**, then tap **Save**.

This switch controls notifications for all sensor rules. The next step defines which readings should trigger one.

## Set the rule

1. Open **Contacts → a saved node → Node tools → Telemetry history**. If the history is empty, [request telemetry](/telemetry/readings/) first.
2. Tap **Sensor alert**. Choose a measurement and verify its channel and latest displayed value. The selector needs a numeric reading with a single value.
3. Enter a number in **Alert below**, **Alert above** or both. Use the units shown for that sensor. If you set both limits, the lower one must be smaller.
4. Choose **No stale alert** or a **No reading for** interval of 1, 6, 12, 24, 48 or 168 hours. You can leave both numeric limits blank for a stale-only rule.
5. Tap **Save**. Saving starts the stale timer. The next matching reading evaluates the limits.

![Sensor alert editor with voltage thresholds and the stale reading selector before saving](/screens/sensor-alert.webp)

:::tip
For a temperature probe, set **Alert below** to **5**, **Alert above** to **30** and **No reading for 6 h**. The first reading of 31 °C can trigger an alert. Another reading of 32 °C stays on the same side and does not repeat it. A reading of 30 °C is back within range. A later 31 °C can trigger a new alert, subject to your notification rules.
:::

## What resets an alert?

- A reading exactly on a limit is within range. An alert becomes eligible when a new reading enters a different out-of-range state, including a change from below the lower limit to above the upper one.
- Only a reading of the selected type on the selected channel resets the stale timer. A battery report does not reset a temperature alert.
- A stale alert is evaluated once per gap until a matching sample arrives. Meshbase checks after startup, when the app resumes and about every five minutes while it can run.
- Quiet hours and cooldowns can suppress notifications. A suppressed event may already have changed the rule’s state. Do not expect it to replay at the end of quiet hours.

:::caution
The rule never polls the node. If you normally request every reading by hand, a stale alert can simply mean you have not requested another one. Android can suspend the app, and a disconnected radio cannot deliver new reports. A stale reading alone cannot establish a sensor failure.
:::

## Change or remove the rule

Return to **Telemetry history → Sensor alert**. Edit the existing rule and tap **Save**, or tap **Remove** to keep history without monitoring that measurement. If retention has removed all samples for the selected measurement, Meshbase offers to keep or remove the existing rule. Remove it before choosing a different sensor.

To stop all sensor notifications temporarily, turn off **Sensor threshold or stale reading** and save the notification rules. **Clear history** also deletes the node’s rule.
