# The message store

The radio keeps no history: it holds a 16-slot RAM queue drained by
`SYNC_NEXT_MESSAGE` and persists only identity, preferences, contacts, channels
and blobs. **Meshbase is the system of record.** This document specifies what
that store must hold and the rules that keep it honest.

Storage is SQLite through `sqflite`, with FTS5 for search (ADR-0003). Tests run
the same schema on `sqflite_common_ffi`.

Implemented in `lib/core/app_store.dart` (v1 schema). The radio's drained
messages are written to the store before the model is rebuilt, so a message
the radio has already handed over is never lost if the app closes.

## Tables

```sql
-- One row per channel the user has configured or received.
CREATE TABLE channels (
  id               INTEGER PRIMARY KEY AUTOINCREMENT,
  slot             INTEGER,            -- radio channel slot, NULL if not on the radio
  name             TEXT    NOT NULL,   -- at most 32 bytes on the wire
  psk              BLOB    NOT NULL,   -- 16 bytes
  hash             INTEGER NOT NULL,   -- SHA-256(psk)[0], the on-air channel hash
  created_at       INTEGER NOT NULL,   -- unix seconds, app clock
  UNIQUE (psk)
);

-- Contacts mirror the radio's 148-byte contact frame plus app-only fields.
CREATE TABLE contacts (
  pubkey           BLOB    PRIMARY KEY, -- 32 bytes
  prefix           BLOB    NOT NULL,    -- first 6 bytes, what a DM is addressed by
  name             TEXT    NOT NULL,
  type             INTEGER NOT NULL,    -- chat, repeater, room server, sensor
  flags            INTEGER NOT NULL,
  out_path         BLOB    NOT NULL,    -- up to 64 bytes of node hashes
  out_path_len     INTEGER NOT NULL,    -- 0xFF means unknown: flood
  last_advert_ts   INTEGER,             -- unix seconds from the advert
  lat              INTEGER,             -- latitude x 1e6, NULL if absent
  lon              INTEGER,             -- longitude x 1e6, NULL if absent
  lastmod          INTEGER,
  favourite        INTEGER NOT NULL DEFAULT 0, -- app-only
  last_heard_at    INTEGER              -- app clock, unix seconds
);

CREATE TABLE messages (
  id               INTEGER PRIMARY KEY AUTOINCREMENT,
  thread_key       TEXT    NOT NULL,    -- 'channel:<id>' or 'contact:<pubkey hex>'
  direction        INTEGER NOT NULL,    -- 0 inbound, 1 outbound
  text             TEXT    NOT NULL,    -- at most 160 bytes on the wire
  sent_at          INTEGER,             -- unix seconds from the radio; NULL if unknown
  received_at      INTEGER NOT NULL,    -- app clock, unix seconds
  status           INTEGER NOT NULL,    -- queued, sent, acknowledged, failed
  ack_tag          BLOB,                -- 4-byte tag from RESP_CODE_SENT, if any
  sender_name      TEXT,                -- claimed, not authenticated (channels)
  sender_prefix    BLOB,                -- 6-byte prefix where the wire gives one
  hops             INTEGER,             -- NULL when the radio does not report it
  dedupe_key       TEXT    NOT NULL UNIQUE
);

CREATE INDEX messages_thread_time ON messages (thread_key, sent_at, id);
CREATE INDEX messages_status ON messages (status) WHERE status IN (0, 1);

-- Per-thread read position. Unread is derived, never stored.
CREATE TABLE thread_state (
  thread_key       TEXT PRIMARY KEY,
  last_read_id     INTEGER NOT NULL DEFAULT 0
);

-- Full-text search, kept in sync by triggers.
CREATE VIRTUAL TABLE messages_fts USING fts5(text, content='messages', content_rowid='id');
```

App-only fields (`favourite`, `last_heard_at`, `thread_state`) are never pushed
to the radio. Radio-backed fields are overwritten on every contact or channel
sync; that is what the sync is for.

## The dedupe key

The same message can be drained from the queue more than once: after a
reconnect, or after a crash between insert and acknowledgement. The key is
deterministic and derived only from what the wire carries:

```
dedupe_key = thread_key | direction | sent_at | sender_key | sha256(text)
```

`INSERT OR IGNORE` on the unique key makes a re-drain a no-op. A message with no
radio timestamp gets `sent_at` from the app clock and is marked as app-timed, so
two different messages that genuinely arrive in the same second are not merged.

## Unread

Unread is **derived**: inbound messages in a thread whose `id` is greater than
`thread_state.last_read_id`. Opening a thread advances `last_read_id` to the
highest id shown. No counter is stored, so nothing can drift out of step with
the messages themselves.

## Retention

There is no automatic deletion. A thread is cleared only by the user, which is
an explicit destructive action with confirmation. Deleting a contact or channel
keeps its messages until the thread is cleared: a conversation belongs to the
user, not to the contact row that happened to address it.

## Search

FTS5 over `text` (and sender name for channel messages), synced by triggers.
Search is local and works with no radio connected. Results are grouped by
thread and ordered by `sent_at`.

## Reconnect reconciliation

On every connect, in this order:

1. **Session up** — app start, device query. Limits (channel slots, contact cap)
   come from `DEVICE_INFO`; nothing is hardcoded.
2. **Snapshot** — fetch contacts and channels, upsert radio-backed fields,
   preserve app-only fields, mark rows absent from the radio as stale rather
   than deleting them (their history stays).
3. **Drain the queue** — loop `SYNC_NEXT_MESSAGE` until the firmware says the
   queue is empty (**the exact termination response is unverified and owned by
   ticket #8**). Each message is inserted with `INSERT OR IGNORE`.
4. **Resume pending outbound** — messages in `queued` state are re-sent only if
   they carry no wire acknowledgement; anything already acknowledged is never
   sent twice.

While step 3 runs, the Chats tab shows "Catching up…" rather than an invented
progress percentage: the radio does not announce how many messages remain.

## Outbound status

`queued` → `sent` when the radio accepts the frame and returns the send
response; → `acknowledged` when the asynchronous confirmation push arrives
(matched by `ack_tag`); → `failed` only when the radio reports failure or the
suggested timeout passes with no confirmation. Timeouts come from the radio's
own response, never from a constant invented by the app.

## Migrations

`PRAGMA user_version` carries the schema version. Every schema change adds an
`onUpgrade` step and a migration test that opens a v(N-1) database, migrates it,
and asserts the v(N) shape and data. A migration is never edited after it
ships; a wrong one is followed by a new one.

## Open questions (evidence gaps, not guesses)

1. Whether a drained queue entry carries the sender's 6-byte prefix — the
   schema leaves `sender_prefix` nullable until firmware confirms. (#8)
2. The exact response code that ends a queue drain. (#8)
3. Whether the radio timestamp on a message is the sender's clock or the
   receiving radio's clock. (#8 — affects whether `sent_at` can be trusted for
   ordering across senders.)
