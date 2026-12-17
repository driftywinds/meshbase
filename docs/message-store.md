# The message store

The radio keeps no history: it holds a 16-slot RAM queue drained by
`SYNC_NEXT_MESSAGE` and persists only identity, preferences, contacts, channels
and advert blobs. **Meshbase is the system of record.** This document specifies
what the store holds and the rules that keep it honest.

Storage is SQLite through `sqflite` (ADR-0003); search uses LIKE because Android
OEM SQLite builds cannot be relied on to include FTS5 (ADR-0004). Tests run the
same schema on `sqflite_common_ffi`.

Implemented in `lib/core/app_store.dart`, currently **schema v6**. Drained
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
  dedupe_key    TEXT NOT NULL UNIQUE
);

CREATE INDEX messages_thread_time ON messages (thread_key, sent_at, id);
CREATE INDEX messages_ack ON messages (ack_tag);

-- Reserved for a future persisted read position. Unread is currently in
-- memory only (see below).
CREATE TABLE thread_state (
  thread_key   TEXT PRIMARY KEY,
  last_read_id INTEGER NOT NULL DEFAULT 0
);

-- Device summary and the remembered radio, as JSON.
CREATE TABLE meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);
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

## The dedupe key

The radio's queue can hand the same frame over more than once (a reconnect, or
a crash between insert and acknowledgement), and the wire has no message id.
The key is deterministic where it can be:

```
outbound: out|<client id>
inbound:  <thread_key>|in|<unix seconds>|<sender_name or ''>|<text>
```

`INSERT OR IGNORE` on the unique key turns a re-drain into a no-op. The
limitation is real: two genuinely different messages with the same text, the
same second and the same claimed sender cannot be told apart at the host layer,
because the protocol carries no id. The app does not invent one.

## Outbound status and attempts

| Value | Meaning |
| --- | --- |
| `queued` | persisted, not accepted by the radio yet (offline compose or a retry in flight) |
| `sent` | the radio accepted the frame and returned its expected ACK |
| `acknowledged` | `PUSH_CODE_SEND_CONFIRMED` matched the stored `ack_tag` |
| `failed` | the send failed, or the radio's suggested timeout passed without a confirmation |
| none (`4`) | channel messages, which have no recipient acknowledgement |

A failed direct message can be retried; its `attempt` byte increments each time.
Attempts 0–3 are encoded in the plaintext; above 3 the firmware appends an extra
byte and the text limit becomes 158 bytes (`BaseChatMesh.cpp:463-482`), which the
controller enforces. Timeouts always come from the radio's `SENT` response, never
from an invented constant.

## Unread

Unread is **per session and in memory**: an inbound message increments a counter
unless its thread is on screen, and opening the thread clears it. It is not
restored after a relaunch yet; `thread_state` is reserved for that change. The
UI therefore never claims a persistent unread count it cannot prove.

## Retention

There is no automatic deletion. Per-thread clearing deletes the messages and
persisted read mark of one `thread_key`; the App → Chat **Clear message history** action is a global,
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

## Reconnect reconciliation

On launch:

1. **Restore** the device summary, channels, contacts and threads from SQLite so
   the app is usable before Bluetooth is up. Unread starts empty.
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

A migration is never edited after it ships; a wrong one is followed by a new
one.

## Open questions

1. **Duplicate identity** — the dedupe key is the best the wire allows; hardware
   captures of retries and ACK table eviction would settle whether it is enough.
2. **Timestamp provenance** — a contact message's timestamp is the sender's
   clock and a receiving radio can also update `lastmod`; ordering across
   senders is therefore approximate.
3. **Persisted unread** — needs a read position written on every thread open;
   not part of v1.0.
