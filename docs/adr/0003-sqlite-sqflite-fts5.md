# SQLite via sqflite with FTS5 for search

> **Amended by ADR-0004:** the FTS5 part did not survive contact with Android's
> system SQLite. SQLite and sqflite stand; search uses LIKE.

The message store is SQLite, opened through `sqflite`, with an FTS5 virtual
table for search.
 
The store is the system of record for chat history, so it is the piece of the
app least pleasant to replace later. SQLite is the default that is actually
present on every Android device, sqflite has no native build step to maintain in
CI, and FTS5 gives real full-text search with triggers, all testable on the Dart
VM through `sqflite_common_ffi`.

**Considered Options**

- *`drift`*: typed queries and migrations, but a code-generation step and a
  larger dependency surface for queries that are a dozen lines of SQL.
- *An object store (Hive/Isar)*: faster to start, weaker for relational queries
  (unread per thread, dedupe on a composite key, FTS).
- *A plain JSON file*: no transactions, no indexes, no schema history.

**Consequences**

Schema changes travel as `PRAGMA user_version` migrations with their own tests;
query code is hand-written SQL, reviewed like any other SQL. Search runs
locally and offline, because it is the same database the messages are in.
