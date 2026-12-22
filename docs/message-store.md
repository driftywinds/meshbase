# The message store

The radio keeps no history: it holds a 16-slot RAM queue drained by
`SYNC_NEXT_MESSAGE` and persists only identity, preferences, contacts, channels
and advert blobs. **Meshbase is the system of record.** This document specifies
what the store holds and the rules that keep it honest.

Storage is SQLite through `sqflite` (ADR-0003); search uses LIKE because Android
OEM SQLite builds cannot be relied on to include FTS5 (ADR-0004). Tests run the
same schema on `sqflite_common_ffi`.

Implemented in `lib/core/app_store.dart`, currently **schema v9**. Drained
messages are written before the model is rebuilt, so a frame the radio has
already handed over is not lost if the app closes. A database that cannot be
opened is deleted and recreated: an unusable store is worse than an empty one.

## Tables

```sql
-- Channel slots that carry a conversation. The PSK is not stored: it can be
-- read back from the radio when the user edits a channel.
CREATE TABLE channels (
  id     TEXT PRIMARY KEY,     -- radio slot index as text
  name   TEXT NOT NULL,        -- at most 31 bytes on the wire
  hash   INTEGER NOT NULL      -- SHA-256(16-byte secret)[0], one byte
);

-- Contacts mirror the 148-byte contact frame (flags, path, lastmod included).
CREATE TABLE contacts (
  id           TEXT PRIMARY KEY,     -- first 6 public-key bytes, hex
  name         TEXT NOT NULL,
  type         INTEGER NOT NULL,     -- 0 none, 1 chat, 2 repeater, 3 room, 4 sensor
  publicKeyHex TEXT NOT NULL,
  lastAdvert   INTEGER,              -- sender clock, unix ms
  flags        INTEGER NOT NULL DEFAULT 0,
  outPathLen   INTEGER NOT NULL DEFAULT 255,  -- encoded; 255 = unknown/flood
  outPathHex   TEXT NOT NULL DEFAULT '',
  lastmod      INTEGER NOT NULL DEFAULT 0,    -- radio clock for incremental sync
  latE6        INTEGER,              -- millionths of a degree
  lonE6        INTEGER,
  localName    TEXT NOT NULL DEFAULT '', -- app-only display label
  advertName   TEXT NOT NULL DEFAULT ''  -- app-only last advert node name
);

CREATE TABLE messages (
  id            INTEGER PRIMARY KEY AUTOINCREMENT,
  client_id     TEXT NOT NULL UNIQUE,  -- app identity for one message
  thread_key    TEXT NOT NULL,         -- channel:<slot>, contact:<id>, cli:<id>
  direction     INTEGER NOT NULL,      -- 0 inbound, 1 outbound
  text          TEXT NOT NULL,
  sent_at       INTEGER NOT NULL,      -- unix seconds
  received_at   INTEGER NOT NULL,      -- app clock, unix seconds
  status        INTEGER NOT NULL,      -- 0 queued, 1 sent, 2 acknowledged, 3 failed, 4 none
  ack_tag       INTEGER,               -- expected ACK from RESP_CODE_SENT
  sender_name   TEXT,                  -- channel claims only; never verified
  txt_type      INTEGER NOT NULL DEFAULT 0, -- 0 plain, 1 CLI data, 2 signed, 3 CLI command
  sender_prefix TEXT,                  -- 8 hex characters for type 2
  attempt       INTEGER NOT NULL DEFAULT 0, -- firmware attempt byte
  snr           REAL,                  -- dB: received V3 contact/channel or channel-data only
  path_length   INTEGER,               -- encoded receive path_len; null when not reported
  ack_trip_ms   INTEGER,               -- SEND_CONFIRMED radio trip time, matched direct ACK only
  dedupe_key    TEXT NOT NULL UNIQUE
);

CREATE INDEX messages_thread_time ON messages (thread_key, sent_at, id);
CREATE INDEX messages_ack ON messages (ack_tag);

-- Persisted read position per thread: the newest message row id the reader
-- has seen. Inbound rows with id > last_read_id are unread (see below).
CREATE TABLE thread_state (
  thread_key   TEXT PRIMARY KEY,
  last_read_id INTEGER NOT NULL DEFAULT 0
);

-- Device summary and the remembered radio, as JSON.
CREATE TABLE meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

-- Every accepted advert observation, per radio + full 32-byte node pubkey.
CREATE TABLE heard_nodes (
  radioPublicKeyHex TEXT NOT NULL,     -- companion radio's full public key, hex
  publicKeyHex      TEXT NOT NULL,     -- heard node's full public key, hex
  name              TEXT NOT NULL DEFAULT '', -- claimed advert name
  type              INTEGER NOT NULL DEFAULT 0, -- ContactType.index: 0 chat, 1 repeater, 2 roomServer, 3 sensor, 4 unknown
  advertTimestamp   INTEGER NOT NULL DEFAULT 0, -- sender clock, unix seconds; 0 unknown
  lastmod           INTEGER NOT NULL DEFAULT 0, -- radio contact-table modification clock; not a last-heard time
  latE6             INTEGER,           -- advertised position, millionths of a degree
  lonE6             INTEGER,
  outPathLen        INTEGER NOT NULL DEFAULT 255, -- outbound contact route from snapshot; 255 unknown
  outPathHex        TEXT NOT NULL DEFAULT '',
  inPathHex         TEXT,              -- inbound advert path; null: advert pushes do not carry it
  radioRetained     INTEGER NOT NULL DEFAULT 0, -- details came from the radio's contact table
  appObserved       INTEGER NOT NULL DEFAULT 0, -- this app accepted an advert push
  saved             INTEGER NOT NULL DEFAULT 0, -- currently in the radio's contact table
  firstObservedAt   INTEGER NOT NULL DEFAULT 0, -- phone clock, unix seconds
  lastObservedAt    INTEGER NOT NULL DEFAULT 0, -- phone clock; advances only on app-observed pushes
  PRIMARY KEY (radioPublicKeyHex, publicKeyHex)
);

CREATE INDEX heard_nodes_radio_time
  ON heard_nodes (radioPublicKeyHex, lastObservedAt DESC);
```

The app never stores a channel PSK, a private key or a radio PIN. Channel keys
are fetched from the radio for an edit, and private-key export shows the key
once without persisting it.

### Map state

The Maps tab persists its camera and filters under the `meta` key `mapState`
as UTF-8 JSON, currently version 2:

```json
{
  "version": 2,
  "center": { "lat": 12.5, "lon": 77.25 },
  "zoom": 15.0,
  "filters": {
    "visibleKinds": ["chat", "unknown"],
    "maxAgeHours": 24,
    "keyPrefixEnabled": false,
    "keyPrefix": ""
  }
}
```

`visibleKinds` contains the enabled contact filter kinds (`chat`, `repeater`,
`roomServer`, `sensor`; `unknown` is always included as the fallback marker
category). `maxAgeHours` is `0` for all-time or a positive cutoff. The key
prefix fields are optional in version 1 (default disabled/empty) and required
valid types in version 2 (`keyPrefix` at most 64 characters; validity is
enforced by the filter UI, an invalid prefix does not filter markers).
`AppStore.loadMapState()` returns null for missing, malformed, unknown-version
or out-of-range values (latitude ±90, longitude ±180, zoom 2–19, non-empty
kind names, age 0–4380) so the map falls back to its normal defaults. Camera
and filters are saved together after a 250 ms debounce and flushed on dispose;
changing the JSON shape requires a version bump and a migration/fallback plan.

### Main-tab toolbar

The selected optional icons and their left-to-right order are stored under
the `meta` key `toolbarConfig` as a UTF-8 JSON array of action names:

```json
["bluetooth", "signalInfo"]
```

Only selected actions are stored; the always-present advert menu is not part
of the array. `[]` is a valid explicit choice (no optional icons). A missing
key, malformed JSON, a non-list value, or a non-empty list with no recognised
action falls back to the defaults `["bluetooth","signalInfo"]`. Unknown or
duplicate entries in an otherwise valid list are dropped; LoRa scan is
`loraScan`. `AppModel.toolbarConfig` is loaded by the controller at restore
and handshake and saved through `RadioController.setToolbarConfig`.

### Theme and accent

Appearance is stored as two plain `meta` rows, independent of any radio
(ADR-0007):

- `themeMode`: `dark` (default), `light` or `system`.
- `themeAccent`: `green` (default), `blue`, `teal`, `amber`, `rose` or
  `violet`.

Missing, malformed or unknown values fall back to the defaults. The controller
loads both in `restore` and after a handshake even when no radio is saved, and
`RadioController.setThemeMode` / `setAccent` apply and persist changes. The
preference is deliberately decoupled from `meta.device`.

### Channel notification modes

A channel's local notification preference is one of All (default), Mentions
only or Muted. It is stored only on this phone and never sent to the radio:
Muted reuses the existing `mutedThreads` list (the same list direct threads
use), and Mentions only is a separate JSON array of channel thread keys under
the `meta` key `mentionsOnlyThreads`. A missing or malformed
`mentionsOnlyThreads` value reads as empty. If both lists contain a key (a
legacy or interrupted state), Muted wins and the overlapping mentions-only
entry is dropped when loading. The controller loads both sets at restore and
after the connect handshake (`AppModel.replaceMuted` /
`AppModel.replaceMentionsOnly`) and saves both rows in **one SQLite
transaction** through `AppStore.saveThreadNotificationState` (called by
`RadioController.setThreadNotificationMode` and the existing `setThreadMuted`),
so a kill cannot persist half of a mode change. Unmuting clears both sets and
therefore always returns to All; any later mode write rewrites both rows and
reconciles stale entries. Clearing the history keeps both lists, like mutes.

### Guided onboarding

The persisted first-run state is the `meta` key `onboarding`: one of
`stage:connect`, `stage:radio`, `stage:nodeName`, `stage:channel`,
`stage:finish`, `completed` or `skipped`. Unknown values are treated as
absent. The controller loads it in `restore` and saves every stage, Skip and
Finish through `RadioController.setOnboardingStage`, `skipOnboarding` and
`completeOnboarding`; none of those three methods sends a radio command.
When the row is absent, restore makes the first-run choice once (no saved
device → start at connect; a saved device → write `completed`), after which
the flow is driven only by this row and never by `model.device`. See
[onboarding.md](onboarding.md) for the step-by-step radio writes and the
offline preset snapshot.

### Heard devices

`heard_nodes` is a local advert-observation history, scoped to the companion
radio's full public key (`meta.device.publicKeyHex`). It is not a radio
history: the radio keeps no history and only pushes adverts while the app is
connected. The firmware facts (pinned `meshcore-dev/MeshCore`
`companion-v1.19.0`):

- `PUSH_CODE_NEW_ADVERT` (0x8A) carries the full 148-byte `ContactInfo`
  snapshot, but only for a node the radio did **not** store (auto-add rejected
  it, it exceeded the hop limit, or the table was full; `BaseChatMesh.cpp:123-202`,
  `MyMesh.cpp:359-393`). Meshbase records this as an app-observed, unsaved
  snapshot in `heard_nodes`; it no longer writes it into `contacts`, because
  the radio does not know the node and cannot chat, run telemetry or discover a
  path for it.
- `PUSH_CODE_ADVERT` (0x80) carries only the 32-byte public key
  (`MyMesh.cpp:359-367`). Meshbase persists that key and the phone observation
  time *before* the `GET_CONTACT_BY_KEY` lookup, so a failed lookup still keeps
  the observation. A successful lookup enriches the same row with the returned
  contact (radio-retained and app-observed) and keeps the normal contact entry.
- Existing contacts with a nonzero advert timestamp are seeded as
  radio-retained: at the v7 migration and on every contact sync. A contact
  added by hand with no advert timestamp is not a heard device.
- Only advert pushes accepted while this app is connected are captured. The
  radio does not queue advert pushes, so the screen never claims a complete
  reception history. Advert pushes carry no RSSI or SNR; none is stored or
  shown.
- No advert push carries the inbound path. `inPathHex` exists only for a
  future truthful source and is null for rows this app records. The radio's
  16-entry advert-path cache is separate, keyed by 7-byte prefix, evicting and
  not enumerable (`MyMesh.cpp:359-389`); `outPathLen`/`outPathHex` in a snapshot
  are the radio contact's outbound route, not the path the advert arrived on.

Coalescing is by `(radioPublicKeyHex, publicKeyHex)` — the radio plus the full
32-byte node key, never a prefix. `firstObservedAt` keeps the first record;
`lastObservedAt` advances only for an app-observed advert push (a seed or
contact sync records the row without claiming the app saw the advert).
`appObserved` and `radioRetained` are sticky source flags and can both be true.
A newer snapshot replaces the claimed advert name, type, timestamps and route; a newer advert
without a position keeps the last advertised position, as the radio does for a
known contact; an older snapshot never replaces a newer one. `saved` follows
the live contact table: removing or overwriting a contact clears only `saved`
and never deletes the heard row. A complete unsaved snapshot can be added back
through `CMD_ADD_UPDATE_CONTACT` only while the radio is connected; the write
is a success only when the radio acknowledges it **and** the following
`GET_CONTACTS` reports a contact with the same full key. The written frame has
flags 0, omits `lastmod` so the radio stamps its own, and carries the snapshot's
advert timestamp, position and route.

The claimed name comes from the advert (`advertName`), not from a later
user-edited contact-table name. An empty raw advert name stays empty and is
not a complete snapshot; the UI's "Unknown node" display fallback is never
written back as an identity.

The "last heard" age uses only advert evidence. A row this app observed uses
the phone observation time and is labelled "Heard live" in the Heard list
(the unsaved detail page still calls that clock "Observed by this phone"). A
radio-retained row uses the sender's advert timestamp and is labelled "Sender
clock"; when no advert timestamp exists it falls back to the phone record time
("Recorded on this phone"). In the list, `radioRetained` is shown as
"Radio record" (the details came from the radio contact record) and `saved`
as "On radio" or "Not on radio" (current contact-table membership); all of
these distinct facts share the row's metadata line. The radio's `lastmod` is a
contact-table modification clock and changes on edits such as favourite or path
updates, so it is stored for diagnostics but never treated as a last-heard
time.

There is **no automatic deletion or cap**: one row per radio + full public key
remains until the user chooses **Clear heard devices** or switches radio.
Clear deletes all `heard_nodes` for the current radio; contacts, messages and
settings stay. A store failure is reported and leaves the rows in place, not
a success. Radio-retained rows reappear on the next contact sync because
they come from the radio's contact table; app-observed rows stay gone until
another advert is accepted. Switching to a radio with a different identity
archives the whole database (including `heard_nodes`) through
`archiveRadioData` and clears `heard_nodes` with messages, contacts, channels
and read marks, so rows never leak between radios. The new radio's contacts
seed new rows. Reads filter by the radio id, skip corrupt rows (bad keys,
unexpected value types, missing observation times) and fall back safely on
corrupt field values; an unreadable/missing table reads as empty.

The v7 migration seeds only contacts with a full 64-hex key and a nonzero
`lastAdvert`, converting the stored milliseconds to seconds, under the device
summary's full radio key. A missing or corrupt device summary seeds nothing;
the next successful connect seeds from the live contact table. Contacts that
an older build persisted from an app-only `NEW_ADVERT` are indistinguishable
before that sync and are seeded as radio-retained for that window.

## The dedupe key

Each received frame gets its own local ID. The unique keys are
`out|<client id>` and `in|<thread key>|<client id>`. Repeating a write
for that same ID is harmless. Two distinct deliveries with identical text,
sender and timestamp are kept. The host cannot reliably distinguish a replay
from an intentional repeat because no wire message ID is available.

## Outbound status and attempts

| Value | Meaning |
| --- | --- |
| `queued` | persisted, not accepted by the radio yet (offline compose or a retry in flight); the thread marks it `Waiting to send` |
| `sent` | the radio accepted the frame and returned its expected ACK |
| `acknowledged` | `PUSH_CODE_SEND_CONFIRMED` matched the stored `ack_tag` |
| `failed` | the send failed, or the radio's suggested timeout passed without a confirmation |
| none (`4`) | channel messages, which have no recipient acknowledgement |

A failed direct message can be retried; its `attempt` byte increments each time.
Attempts 0–3 are encoded in the plaintext; above 3 the firmware appends an extra
byte and the text limit becomes 158 bytes (`BaseChatMesh.cpp:463-482`), which the
controller enforces. Timeouts always come from the radio's `SENT` response, never
from an invented constant.

## Message metadata (schema v8)

Schema v8 adds three nullable per-message fields. A null value means **Not
reported**, never zero and never an estimate. Rows written before v8 migrate
with all three null; the migration only adds columns and never fills a default.
All values are stored with the message and survive restart and pagination.

- **`snr`** — received signal-to-noise ratio in dB, stored only when the radio
  reported one. V3 contact/channel receive frames and channel-data frames carry
  a signed SNR byte scaled by four; legacy contact/channel frames and all
  outbound messages do not (`MyMesh.cpp:432,550,598` at
  `companion-v1.19.0`; `docs/companion_protocol.md` "Contact Message Format",
  "Channel Message Format", "PACKET_CHANNEL_DATA_RECV"). The parser exposes it
  as `ReceivedMessage.snr`, the view stores `snr`, and the info card labels it
  "Received SNR" with the measurement provenance. The Contacts row summary
  reads only the newest received message in a direct `contact:<id>` thread
  (`AppModel.latestReceivedSnrFor`), hides the SNR section when that stored
  value is null, and never uses channel/CLI rows or radio-wide statistics.
- **`path_length`** — the encoded `pkt->path_len` byte received for a flooded
  packet; the firmware writes 0xFF for a direct route and sends no path bytes
  to the host (`MyMesh.cpp:440,559,604`; `docs/companion_protocol.md` says
  `path_len = 0xFF` on receive means direct and the field is metadata only).
  The lower six bits are the hop count and the top two bits plus one are the
  hash size; hash size 4 is reserved and the total path bytes may not exceed
  64 (`src/Packet.cpp:13-17`, `src/MeshCore.h:22`). The controller stores only
  valid, non-0xFF encoded bytes; 0xFF and invalid values are stored as null.
  The UI shows hops/hash size only when the byte exists and never invents a
  hop count. This is ingress metadata, not the contact's outbound route.
- **`ack_trip_ms`** — the radio-reported ACK trip time in milliseconds from a
  `PUSH_CODE_SEND_CONFIRMED` push whose ACK matched the message's stored
  `ack_tag` (`MyMesh.cpp:404-425`; the 9-byte firmware frame includes the
  trip-time u32 and is documented in `docs/protocol.md`). Only a direct send is
  placed in the controller's ACK map, so channel and CLI messages never carry
  an ACK trip time. A missing ACK, timed-out send, queued/sent/failed state and
  all migrated rows leave it null; `0 ms` is a real reported value and is kept.
  A late ACK that upgrades failed to acknowledged stores the reported time too.

A confirmation identifies a send by its radio-supplied tag. If two tracked
attempts share that tag, neither gets an acknowledgement or trip time from
it. The tag remains ambiguous until all its mappings retire. Each attempt
retains its own timeout and only an explicit retry resends a failed message.

## Unread

Unread is **per thread and persisted** in `thread_state.last_read_id`: the
newest message row id at the last read mark. `loadUnreadState` returns, per
thread, both the count of inbound rows (`direction = 0`) above that mark and
the `client_id` of the earliest such row by row id; `loadUnreadCounts` is the
counts-only view. The boundary is chosen by row id, never by sender timestamp
or display order, so a slow peer clock cannot move the divider onto a read
bubble. The controller loads counts and boundaries at restore and after the
connect handshake, so a restart shows only messages that were never marked
read.

Opening a thread (`ThreadRoute`) captures `unreadFor(threadKey)` and
`unreadFirstMessageIdFor(threadKey)` **before** marking the thread read.
`ChatThreadPage` places the unread divider above the bubble whose client id is
that boundary, or at the top edge of the loaded page (`Unread messages above`)
when the boundary is not among the messages currently loaded. An older page
that brings the boundary in moves the divider to the real first unread message.
A new message arriving while the thread is open is not counted unread and has
its own client id, so it never moves the divider or changes its count.

`markThreadRead` writes `MAX(messages.id)` for the thread; clearing a thread or
all history deletes the read mark with the messages. After a read mark is
persisted, a later launch has no unread count for that thread and therefore no
divider. There is no separate unread table or invented read position: absent
marks mean `last_read_id = 0`, and the UI shows only what the stored rows
support.

## Retention

There is no automatic deletion. Per-thread clearing deletes the messages and
persisted read mark of one `thread_key`; the App → Chats **Clear message history** action is a global,
explicitly confirmed deletion of all locally stored messages and `thread_state`
read marks. It preserves contacts, channels, mutes, app preferences and other
metadata, and cannot be undone. The controller also cancels pending send
timeouts, clears ACK mappings and ignores replies for sends that were in flight
when history was cleared, so an old send cannot reappear as a status update. A
clear started while inbound messages are being drained or persisted discards
the remaining pre-clear messages, and older-page loads that return after the
clear are ignored. The database is cleared before the visible model is reset;
if that write fails the history stays visible, the failure is reported and the
action remains retryable.
Deleting a contact or channel keeps its history until the thread is cleared: a
conversation belongs to the user, not to the contact row that happened to
address it.

## Search

A substring `LIKE` over `text`, escaping `%`, `_` and the escape character
(ADR-0004). Results are local, ordered newest first, and work with no radio.
Typing pauses for 200 ms before a read. Submit runs a pending search immediately.
Load older messages continues after the last displayed timestamp and row ID.
Pages contain up to 200 hits, with newer row IDs first for same-second ties.
Tapping a result opens a highlighted local snapshot with up to ten nearby
messages on either side. Back preserves search. Open chat enters the live thread.

## Reconnect reconciliation

On launch:

1. **Restore** the device summary, channels, contacts and threads from SQLite so
   the app is usable before Bluetooth is up. Persisted unread counts from
   `thread_state` are loaded with them.
2. **Connect** in the background to the remembered radio; the app does not block
   the first frame on Bluetooth.

On every successful connect:

1. **Handshake** — app start, device query, time, contacts, channels, drain.
2. **Snapshot** — persist the device summary, replace contacts and channels with
   what the radio reported, insert every drained message, then rebuild the model
   from the store. Radio-backed fields win; history is preserved.
3. **Drain again on `MSG_WAITING`** — each frame is inserted (or ignored as a
   duplicate) before it appears in the model, and a notification is raised for a
   conversational frame that is not on screen.
4. **Resume queued direct messages** — outbound direct messages still in
   `queued` state are sent once. Messages in `sent` state may already be on the
   air and are never replayed.

## Migrations

`PRAGMA user_version` carries the schema version; `AppStore.schemaVersion` is the
current value. Every change adds an `onUpgrade` step and a test that opens an
older database, migrates it, and asserts the new shape and preserved data.

| Version | Change |
| --- | --- |
| 1 | Initial schema with an FTS5 table |
| 2 | Drops FTS5 (Android system SQLite lacks it); search uses LIKE |
| 3 | Contact flags/path/lastmod and message text type/sender prefix; `favourite` folds into `flags` |
| 4 | Message `attempt` byte |
| 5 | Contact `localName` (app-only display label; the node `name` stays authoritative) |
| 6 | Contact `advertName` (last advert node name, kept separate from an edited contact name) |
| 7 | Radio-scoped `heard_nodes` advert-observation history; seeded from contacts with a nonzero advert timestamp |
| 8 | Nullable per-message `snr`, `path_length` and `ack_trip_ms`; old rows remain null (Not reported) |

A migration is never edited after it ships; a wrong one is followed by a new
one.

## Open questions

1. **Duplicate identity** — the dedupe key is the best the wire allows; hardware
   captures of retries and ACK table eviction would settle whether it is enough.
2. **Timestamp provenance** — a contact message's timestamp is the sender's
   clock and a receiving radio can also update `lastmod`; ordering across
   senders is therefore approximate.

## Telemetry (schema v9)

The phone keeps the latest 25, 100 or 250 (default) decodable CayenneLPP
replies per known node
(including self) in the local telemetry table. It stores raw payloads, which
can include reported locations, and the phone receipt time in milliseconds.
Rows are ordered by receipt sequence, independent of a device clock change.
History retention is scoped by radio and node in meta. Reducing it confirms
deletion and trims old rows transactionally. Compare readings charts up to
three channels separately on a shared timeline. Choose Compare another
node to load saved readings from another node associated with this radio.
Only matching numeric measurement types appear. Matching measurements
share a vertical scale even when the nodes use different channel numbers.
Long intervals break the line according to the selected gap duration.
CSV export includes all saved components (including GPS if present).
After a privacy warning, save a plain file with the Android document picker
or copy to the clipboard. A cancelled picker writes nothing. The app does
not retain URI access or request broad storage permissions.
The responding six-byte prefix must identify one full key among current
contacts and the connected radio. Unknown or ambiguous responses remain live
only. Switching radios archives and clears this table with the rest of the
radio data. Clearing messages does not clear live telemetry history.

## Composer drafts

Direct and channel drafts live in the same local SQLite database as chat
history, keyed by stable thread identity under the chat/ prefix in meta.
CLI input can include credentials and stays in memory. Clearing history
also clears the associated saved drafts. Switching radios archives these
rows with their messages and removes them from the active database.
A storage error leaves the current edit available in memory.

### Telemetry alerts

In telemetry history, Sensor alert sets one optional rule per radio and
node in meta. A rule tracks a specific channel and measurement type. Enable
sensor notifications in Settings → App → Notification rules. Thresholds
are exclusive. A sample alerts when entering a new out-of-range state.
Missing-data checks run at startup, on resume and every five minutes while
the app runs. The interval starts at rule creation or the last matching
receipt. A stale episode alerts once, subject to quiet hours and cooldown.
No background scheduler or radio polling is involved. Clearing a node's
history also removes the rule.

## Message filters

Open Settings → App → Message filters. All rules are opt-in and apply on this
phone to future arrivals. A direct block matches a chat thread by the public
key prefix exposed by the radio. A prefix collision affects the same thread.
CLI replies are unaffected. Channel names are unverified, case-insensitive
exact matches across channels. Phrase rules match literal substrings in the
channel body regardless of case. Repeat suppression compares identical bodies
from the same claimed name on one channel within a minute of the previous
receipt. It tracks up to 256 recent combinations in memory and resets when
rules change or the process restarts.

During connection and live drains, matching messages go to a separate local
review list before normal chat insertion. They produce no notification or
unread count. The latest 200 matches are retained across all threads, with
older matches discarded. Restoring appends the message to chat as unread
without triggering a notification or changing filters. Discard removes it.
Clearing history also clears corresponding hidden messages. Both rules and
hidden messages are local SQLite metadata, excluded from portable backup and
reset when switching to a different radio. They do not block radio traffic.

## Channel history retention

Channels default to keeping all history. On startup and radio resync, before
loading unread boundaries, Meshbase applies the selected period to rows
strictly older than the cutoff using this phone's receipt time. This also
applies to the hidden review list for that channel. Starred
messages, queued or sending messages, drafts and direct chats are protected.
An old message restored from a backup is subject to the same policy.
Policies stay local to this installation, keyed by channel slot, name and
hash. They are excluded from backups. The selection does not modify the radio.

Open Channel info, tap Message retention and choose Keep forever (default),
7, 30, 90 or 365 days. Choosing a chip only previews the policy. Tap Enable
deletion to confirm. Turning it off stops future expiry.
