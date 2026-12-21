# Encrypted backups

Settings → App → Backup and restore works after pairing with a radio.
Choose sections to create an encrypted Meshbase file or import selected
sections from one. Store the passphrase separately. A trusted backup for
the same radio is required. The file limit is 32 MiB. Document providers
can include cloud storage, so choose a local destination for offline use.

The database transaction keeps existing entries. Sensors that already have readings are skipped. Contacts go to the local
directory, without radio permission flags. This feature never configures the
radio. Queued and in-flight messages restore as cancelled, and previously
accepted direct sends without a confirmation restore as unconfirmed. Only
saved direct and channel text, drafts, local conversation metadata and saved
notes are eligible for the chat section. No CLI transcripts, private keys,
PINs, passwords, channel settings or connection addresses are exported.
User text and telemetry may themselves contain secrets or locations.
Reopen Meshbase to reload the merged data.

The Meshbase1 file uses the cryptography package with PBKDF2-HMAC-SHA256
(600,000 iterations, a random 16-byte salt) and AES-256-GCM. The fixed header
is authenticated. A wrong passphrase or damaged file fails before import.
For the work factor see the [OWASP password storage guidance](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html#pbkdf2).
