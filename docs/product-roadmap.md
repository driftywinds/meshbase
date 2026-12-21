# Meshbase beyond protocol compatibility

**Product roadmap proposal · Baseline v1.6.1**

The release numbers below suggest a sequence for discussion. They carry no
delivery commitments. See the [README](../README.md) for shipped features.

Meshbase should be the MeshCore client people trust when connectivity is
unpredictable. A first-time user should be able to send a message and
understand what happened. An experienced operator should be able to inspect
the evidence, diagnose a problem and choose what to do next.

## Five priorities

1. **Dependable messaging.** Make every pending transmission visible and
   distinguish a local failure from a missing acknowledgement.
2. **Meshbase Insights.** Explain observed radio and network behaviour in
   plain language, with the underlying measurements one tap away.
3. **A phone-side directory.** Let people keep contacts and conversations
   even when their radio runs out of slots.
4. **Offline maps.** Show observed paths, recent activity and locally
   recorded coverage without needing an internet connection.
5. **A polished Android experience.** Make everyday messaging fast,
   accessible and consistent across the app, notifications and home screen.

## Where Meshbase can stand out

[MeshCore Open](https://github.com/zjs81/meshcore-open) already offers path
visualization and [adaptive delivery estimates](https://meshcoreopen.org/docs/additional/).
[KiekR](https://docs.kiekr.app/getting-started) brings mesh status to the
home screen. [MeshCore SAR](https://github.com/dz0ny/meshcore-sar) combines
offline maps with field coordination.

Meshbase can connect those kinds of capabilities around everyday decisions.
For example, when a message goes unconfirmed, the user should be able to
check the radio link, see recent results for that contact and decide whether
to retry, all without leaving the conversation.

## 1. Messaging and delivery

The [chat interface](chat-thread.md) already splits long text, queues rapid
submissions and offers a combined view of complete numbered messages. The
[message store](message-store.md) provides the basis for recovery. The next
step is to give users control over the queue and explain uncertainty.

### Outbox

Show the queue from Chats and link to the relevant entry from each pending
bubble. A typical outbox might look like this.

| Conversation | Progress | Available action |
| --- | --- | --- |
| Alex | Radio accepted the message, waiting for an acknowledgement | View details |
| Public | Waiting for the radio | Cancel |
| Sam | 1 of 3 parts accepted | View parts or cancel remaining parts |
| Chris | No acknowledgement received | Review before retrying |

- Show queue position, multipart progress and an estimated wait only when
  sufficient timing data exists. Explain a stalled queue.
- Let users pause, resume, reorder or cancel unsent work. Keep the parts of
  a draft in order. Explain that transmitted parts cannot be recalled.
- Restore pending work after restart. Offer expiry for time-sensitive
  messages so a delayed reconnect doesn't send stale instructions.
- Keep per-part outcomes visible and retry only eligible parts.

### Delivery states

A recipient can receive a message even if the acknowledgement (ACK) never
makes it back. [Users have reported this exact experience](https://www.reddit.com/r/meshcore/comments/1ym93yo/failed_to_send_but_still_received/).
The distinction matters because a retry can create a duplicate.

| Proposed label | What Meshbase knows |
| --- | --- |
| Queued | The message is waiting locally. |
| Sending | Submission to the radio is in progress. |
| Accepted | The radio accepted the message. This can be the final state for a channel send. |
| Acknowledged | A matching direct-message ACK arrived. This does not establish that a person read it. |
| Unconfirmed | No matching ACK arrived in time, or the link dropped with the outcome unknown. |
| Rejected | The radio explicitly refused the submission. |
| Failed locally | A known local error prevented submission. |
| Expired | The send deadline passed before submission. |
| Cancelled | The user cancelled before submission. |

Respect the radio's timeout and ACK window. Cap retries and back off when
busy. Offer route rediscovery after repeated failures. Warn about duplicates
before resending unconfirmed text. If the radio gives no timeout, explain the
wait and offer recovery options without inventing a delivery result. Preserve
late ACKs when they can still be matched unambiguously.

### Everyday conversation tools

- Persist drafts across restarts. Add pinning, archiving, mark unread,
  starred messages, local Saved Messages and bulk selection.
- Add sender and date filters, in-thread search and jump to date.
- Offer swipe-to-reply with readable quoted text and a byte-cost preview.
  Use interoperable reaction formats with a first-send airtime notice.
- Allow complete multipart sequences to collapse while preserving the
  original parts and their delivery details. Keep uncertain matches separate.
- Show UTF-8 usage, multipart overhead and optional airtime estimates when
  the necessary radio parameters are available. Suggest shortening text
  without silently changing it.
- Add quick replies, reusable templates and explicit previews before
  inserting coordinates. Recognize links, coordinates and phone numbers.
- Offer conversation-specific sounds, contact colours and accessible
  compact and comfortable layouts.

## 2. Meshbase Insights and diagnostics

Build on [Signal info](signal-info.md), recent activity, telemetry and saved
delivery outcomes. Keep analysis on the phone. Show a short explanation first
and make the observation period, sample size and raw evidence easy to inspect.

| Question | Evidence to show |
| --- | --- |
| Is my phone connected? | Transport, connection events and Bluetooth strength when available |
| Is the radio responding? | Last successful request, battery and reported errors |
| Is the mesh active here? | Last observed traffic, recently heard nodes and repeaters |
| Can I reach this contact? | Recent direct-message ACKs, last heard time and observed paths |
| Has anything changed? | Comparable activity windows, delivery timing and battery trends |

For example, a contact profile might say **18 of 20 direct messages
acknowledged in the last seven days, median confirmation time 3.4 seconds**.
Show which attempts count, separate retries and exclude channel sends.
Suppress conclusions when the sample is too small. A quiet observation
period does not prove a node is offline.

Offer relevant next steps. A weak Bluetooth link might warrant moving closer
to the radio. Repeated unconfirmed messages on a saved route might warrant
a path check. Keep route changes under user control.

A diagnostics view could include reconnect history, firmware capabilities,
reported uptime, storage pressure and a privacy-redacted export. Longer-term
insights could cover busy periods, recurring repeaters, retry outcomes,
estimated airtime and delivery trends by location where explicitly enabled.

## 3. Contacts beyond radio capacity

[Contact storage can fill up](https://www.reddit.com/r/meshcore/comments/1pflxtc/contact_list_full/).
Build a local directory alongside the radio's active contact list.

- Show used and available slots. Distinguish on-radio, local, archived
  and recently heard entries using the [contact model](contact-types.md).
- Preserve public contact information, aliases and conversations locally.
  Restore eligible contacts when a slot is available.
- Suggest inactive entries for archiving. Protect favourites, preview bulk
  changes and confirm radio writes before reporting success.
- Use identity information to distinguish duplicate names and track name
  changes. Add private notes, labels, groups and identicons.
- Bring first and last observations, location age, route history, delivery
  results, telemetry and shared messages into each profile.

## 4. Offline maps and field use

Extend the [existing map](maps.md) with downloadable regions, offline vector
maps and supported map-package imports. Show size, progress, cancellation
and storage controls. Use sources whose licences permit offline use and
keep attribution visible.

- Toggle contacts, repeaters, sensors, recent activity, telemetry, private
  waypoints, shared locations and observed routes independently.
- Replay traces with hop counts and measured signal quality. Let users
  inspect repeaters, compare past routes and see when each was recorded.
  Distinguish configured paths, observed hops and uncertain matches.
- Offer opt-in coverage recording. Associate phone positions with relevant
  radio observations, preserving timestamp and accuracy. Separate where a
  signal was heard from where a remote node claims to be.
- Keep recordings local by default. Make recording obvious, provide a stop
  control and let users delete sessions. Label estimated coverage clearly.

## 5. Telemetry, notifications and automation

Extend existing history and graphs with configurable dashboards, multiple
metrics, min/max/average summaries, time ranges, battery trends, comparisons,
retention controls and CSV export. Mark stale values and gaps. Estimate
battery life only when the observations support it, with uncertainty shown.

Let users opt into local rules for favourite contacts or repeaters heard,
mentions, keywords, low battery, a sustained disconnect, sensor thresholds,
missing readings and expired messages. Include quiet hours, cooldowns,
priority controls and optional daily or weekly summaries.

Start with local notifications. Automatic radio transmissions require a
separate assessment of congestion, airtime and user consent.

## 6. Android experience

Keep Chats, Contacts, Map and Settings as the primary destinations. Put
advanced tools behind relevant details and actions. Follow the
[design system](design-system.md) throughout.

- Add notification replies, share-sheet support, launcher shortcuts and a
  Quick Settings connection tile.
- Support predictive back, adaptive icons, optional dynamic colours,
  edge-to-edge layouts and responsive tablet, foldable and landscape views.
- Use restrained haptics and motion for delivery changes, new messages,
  unread counts and transitions. Respect reduced motion, screen readers,
  large text and touch-target requirements.

## 7. Configuration and data ownership

Support named configurations for **one connected radio at a time**. Preview
changes, validate firmware support, confirm disruptive operations, read back
results and offer restoration where supported.

Offer encrypted local backups, selective restore, chat and telemetry exports,
contact-directory export and import of compatible settings. Keep identity
material and sensitive radio credentials separate from ordinary backups.
Explain what is included before exporting or restoring anything.

## Proposed sequencing

Priority and effort are planning estimates. Validate them against firmware
support, Android behaviour and physical radio tests before scheduling.

| Candidate release | Scope |
| --- | --- |
| v1.7 | Reactions, local filters, unread inbox, channel retention, chat shortcuts and preferences, opt-in India preset and accessibility |
| v1.8 | Detailed offline map packs, GPX trails, field drawings, terrain analysis and coverage heatmaps |
| v1.9 | Live noise and battery trends, node watchlists and experimental delivery predictions |
| v2.0 | Mesh health, troubleshooting guidance and field mode |

### Future Android integrations

Explore Android Auto voice replies and Wear OS notifications and actions in
a later round. Keep previews private and make stale connection information
explicit. The home-screen widget is parked. Meshbase targets Android only.
Translation is outside the project scope.

### Experimental work

Label experimental controls and entry points **Experimental** and keep them
off by default. This includes delivery prediction, automatic route selection,
learned spam filtering and future voice or image transfers. The v1.7 filters
are explicit local rules.

Before enabling media, test interoperability and measure airtime with real
radios. Start with direct messages, manual retrieval, short clips and small
images stripped of metadata. Require confirmation with a packet estimate.
Bound decoding, storage, retries and airtime. Prioritize text, allow cancellation
and resume only missing fragments. Keep media out of v1.7.

## How to judge progress

- **Messaging** — Test bursts, restarts, partial multipart sends, delayed
  ACKs and lost links. Check for lost drafts, accidental duplicates and
  misleading delivery labels.
- **Diagnostics** — Give users a weak phone link, a quiet mesh and an
  unconfirmed send. Check whether they can tell the situations apart.
- **Contacts** — Fill the radio, archive and restore a contact, then verify
  favourites, aliases and history survive.
- **Field use** — Open a saved region without internet, inspect a recorded
  path and delete a coverage session.
- **Android** — Test with physical radios, large text, TalkBack, reduced
  motion and background restrictions. Measure battery use, startup and
  conversation scrolling against the previous release.

## Scope boundaries

Keep one active radio, no required account and no cloud dependency. Preserve
interoperability with other MeshCore clients. Avoid aggressive retransmission,
constant polling, automatic location uploads and unsupported presence claims.
Defer bandwidth-heavy voice and image features while reliable text messaging
and offline use remain higher priorities.
