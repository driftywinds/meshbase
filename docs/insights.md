# Meshbase Insights

Open Settings → MeshCore → Tools → Meshbase Insights or tap Delivery
insights on a chat contact. Refresh updates the history snapshot.

Incoming activity counts stored direct and channel messages by phone
receipt time for the last seven days and preceding seven days. CLI traffic
is excluded. A unique busiest local hour is shown from three observations.
Advert counts use distinct app-observed devices in the last 24 hours.

Direct results count stored outbound parts by creation time, with the latest
status for each part. A retry is counted once. An acknowledgement of a
retried message cannot prove which attempt succeeded. Only measured ACK
trip times contribute to the median. Missing ACKs do not prove message loss.
Deleted history disappears from the next snapshot.

The link log retains the latest 32 events in memory and counts drops, errors
and reconnect attempts for this app session. Copy diagnostics includes only
protocol version, event labels and counters. Signal info and radio statistics
remain on demand. No polling or uploads are added.
