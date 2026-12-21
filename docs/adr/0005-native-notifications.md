# ADR-0005: native Android notifications over a MethodChannel

## Status

Accepted for v1.0.

## Context

Inbound messages arrive while the app is in the background or the user is on a
different screen. The reconciliation requirement for #16 is one local
notification per conversation, opening that thread when tapped, with no claim
about delivery.

The app already owns a small native Android surface (`MainActivity` and the
foreground `LinkService`) and asks for `POST_NOTIFICATIONS` during the scan
flow. Adding a notification plugin would bring a dependency, a second permission
path and a second style of lifecycle for a feature the platform API already
covers in one file.

## Decision

Post notifications natively with `NotificationManager`:

- a single `meshbase_messages` channel (high importance) and one notification
  id derived from the thread key, so a new message replaces the conversation's
  previous notification;
- `BigTextStyle`, a message category, an auto-cancel tap and a `PendingIntent`
  that carries the thread key into `MainActivity`;
- `MainActivity` exposes `com.dw.meshbase/notify` (`notify`, `cancel`,
  `getLaunchThread`) and forwards `onNewIntent` taps; a cold-start key is kept
  until Dart asks for it;
- Dart wraps the channel in `ChatNotifications`, which turns taps into a stream
  of thread keys. `MeshbaseApp` pushes the matching `ThreadRoute` and ignores
  keys whose contact or channel no longer exists;
- the controller decides what notifies: inbound direct/channel text only, never
  CLI data, channel data, or the thread already on screen. Opening or clearing a
  thread cancels its notification.

Notification content says only that a frame reached the app; the app does not
claim delivery, identity or that the user has read anything.

## Consequences

- Notifications are Android-only in v1.0. A desktop or iOS front end can
  implement the same `ChatNotifications` seam.
- Native code is not covered by the Dart test suite; `ChatNotifications` and the
  controller's routing/suppression are tested with a mock method channel and a
  notifier seam. The Android build is proved by the release workflow and the
  behaviour on hardware.
- If `POST_NOTIFICATIONS` is denied the app keeps working; `show()` is a no-op
  at the platform level.

## Local rules

Settings → App → Notification rules sets local quiet hours, a per-thread or
per-alert cooldown, keyword filtering on eligible channel text and priority
direct contacts. Explicit mutes always win. Optional favourite/repeater
advert, low voltage (mV), sustained disconnect, queued expiry and telemetry
alerts use existing observations. Rules never send a radio command.
Cooldown memory and timers live only while the app runs. Voltage updates
on attach and device refresh. Hidden previews apply to alerts too.

## Android extensions

The Conversation sounds picker opens Android 8+ settings for a dedicated
channel with an opaque ID per conversation. Other threads continue to use
the Messages channel. On Android 7+, direct chat notifications can offer a
short reply. A private, one-shot receiver requires an unlocked device and
an active Flutter engine. Dart checks the radio and peer identity again and
only queues a single-frame plain text reply. Hidden previews disable reply.
Use the composer for longer drafts. See the Android notification guide at
https://developer.android.com/develop/ui/views/notifications/build-notification.

### Android entry points

Long-press the launcher icon for radio controls, search or the outbox.
Add Radio connection to Quick Settings to open the same controls without
triggering an automatic disconnect. Shares accept only plain text up to
16,384 UTF-16 code units. The user chooses a destination and reviews the
draft in the composer before sending. No external intent sends messages.
Native build and physical-device checks remain release verification tasks.

Per-channel words override the global list for a specific slot, name and
channel hash. Muting and mentions-only still apply. Repeater filters match
full saved public identities. Favourite alerts are independent.

The opt-in activity summary counts locally recorded incoming chat frames
and acknowledged direct sends from the previous complete local day or
Monday–Sunday week. It skips CLI, muted threads and empty periods. It uses
the phone's receipt time for incoming frames and local compose time for
outbound frames. Only the latest period is eligible after 09:00 local time,
at startup, resume or while the app runs. Quiet hours defer the check.
There is no alarm service or radio traffic. Stored period markers prevent
duplicate summaries after a restart.
