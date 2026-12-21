---
title: "Set notification rules"
description: "Control quiet hours, exceptions, channel keywords, sounds, radio alerts and activity summaries."
sidebar:
  order: 2
---

Start at **Settings → App → Notification rules**. Tap **Save** after editing rules. Conversation sounds open Android’s own settings and changes there take effect immediately.

![Notification rules with Quiet hours off, a 0-minute cooldown and activity summaries off.](/screens/notification-rules.webp)

*Enable Quiet hours to set a schedule. A zero-minute cooldown turns off the general delay between alerts.*

## Set up quiet hours with one exception

1. Enable **Quiet hours**. Choose a **From** and **Until** hour in phone-local time. For example, 22:00 to 07:00 spans midnight and allows alerts again at 07:00. The two hours must differ.
2. Choose a cooldown per conversation or alert. Available intervals are 0, 1, 5, 15, 30 and 60 minutes. Zero disables the general cooldown. Watchlist alerts have their own minimum interval.
3. Expand **Priority contacts** and check the intended direct contact’s key prefix. Priority direct messages may pass through quiet hours and cooldowns. An explicit mute still wins.
4. Tap **Save**. Ask the priority contact and an ordinary contact to send one agreed message each. Compare the notifications with the actual inbox.

Android notification permissions, Do Not Disturb and channel settings still apply. Priority here does not grant a system-wide override.

## Reduce noise from a busy channel

Enable **Filter channel alerts by keyword**. Enter comma-separated fragments such as `bridge, convoy, checkpoint`. Any matching substring qualifies regardless of case. For example, `camp` also matches `campsite`. Blank defaults allow every word.

Expand **Per-channel keywords** to replace the default list for an individual channel. A blank override inherits the defaults. Review mention preferences as well. Muted channels remain silent. Use a test message that matches and one that does not.

**Keyword alerts** decide whether to notify you. [Message filters](/chats/filters/) determine whether an arrival is hidden from normal chat views. If a message never appears, check the hidden list before changing notification sounds.

## Choose sound and privacy

Expand **Conversation sounds** on Android 8 or later, choose an existing conversation and review its sound and vibration settings in Android. Return to Meshbase afterwards. CLI sessions do not appear as ordinary conversations here.

For lock-screen privacy enable **Settings → App → Hide message previews**. Incoming message notifications use “New message” instead of displaying the sender and message body. Also check Android’s lock-screen notification settings, especially on shared devices.

## Choose which radio events matter

| Rule | When to use it |
| --- | --- |
| Favourite advert received | Hear when the app observes an advert from a favourite. This does not confirm current presence. |
| Repeater advert received | Choose **Only specific repeaters** and review **Selected repeaters** to limit the rule. Favourite alerts remain separate. |
| Low radio voltage | Set **At or below** from 2,800 to 4,200 mV in 100 mV steps. Use a threshold appropriate to your equipment. The app checks on connection and device refresh. |
| Connection lost | Choose a sustained disconnect of 1, 5, 15, 30 or 60 minutes. A longer delay reduces alerts for short interruptions. |
| Queued message expired | Use this for time-sensitive Outbox items. Inspect the draft and current situation before resending. |
| Sensor threshold or stale reading | Enable the general rule and configure the particular [sensor alert](/telemetry/alerts/). |

For a specific saved or heard node, use the [node watchlist](/contacts/heard/). A watch alert takes precedence over overlapping advert alerts for that observation.

## Review a daily or weekly summary

Choose **Daily** or **Weekly** in **Activity summary**. The daily report covers the previous day. The weekly report covers the previous Monday through Sunday. The app checks after 09:00 local time when running. Muted chats are excluded.

These rules use observations available while Meshbase runs. They do not make a sleeping or disconnected radio report on demand. When investigating a missed alert, check Android permission, connection, local mute, hidden arrivals, quiet hours, keywords and cooldown in that order.
