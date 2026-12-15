# 0004 — Search with LIKE, not FTS5

- **Status:** Accepted
- **Date:** 2026-12-15
- **Amends:** ADR-0003 (SQLite with FTS5)

## Context

ADR-0003 chose SQLite through `sqflite` with FTS5 for search. FTS5 was tested
on Linux via `sqflite_common_ffi` and passed. When the store was first run on a
real Android phone (ColorOS, Android 17), opening the database failed:

```text
SQLiteLog: no such module: fts5
CREATE VIRTUAL TABLE messages_fts USING fts5(...)
```

Android links its own system SQLite. Whether that build includes FTS5 is an OEM
and OS-version decision — it is not something the app can assume. Because the
store's open was wrapped so a failure could not crash the app, the symptom was
silent: message history appeared to save, but a restart came back empty.

## Decision

The v2 schema keeps the same `messages`, `contacts`, `channels`,
`thread_state` and `meta` tables, removes `messages_fts` and its triggers, and
implements `searchMessageIds` with `LIKE '%term%'` (with `%`, `_` and `\`
escaped). The database version is 2; `onUpgrade` drops the FTS5 table and
triggers from any v1 database that managed to open on a device that has FTS5.

## Consequences

- Search works on every Android build, at the cost of a linear scan over the
  message table. For the message volumes a MeshCore radio produces this is
  more than adequate.
- History survives restarts on devices without FTS5.
- If the store still fails to open, `AppStore.open` deletes the unusable file
  and retries once, and the app logs the failure instead of discarding it.
- `docs/message-store.md` describes the current schema.
