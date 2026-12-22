# Meshbase Insights

Open Settings → MeshCore → Diagnostics → Meshbase Insights or tap Delivery
insights on a chat contact. Refresh updates the history snapshot.

**Mesh health** appears at the top of the main Insights page. It separates
the phone connection and last radio reply from incoming messages or observed
adverts in the last 24 hours. A quiet history can reflect time disconnected.
Unconfirmed direct parts are counted separately over seven days. Refresh
after a late acknowledgement. This summary makes no extra radio requests.

Expand **Troubleshoot** to check connection problems, quiet periods, the
configured battery threshold, full contact slots and pending or unconfirmed
sends. Opening Signal info requests fresh readings. Compare noise against
your own baseline. The suggestions never change tuning, routes or retries.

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

## Delivery predictions (Experimental)

Open **Contacts → a chat contact → Delivery insights** and turn on
**Delivery predictions · Experimental**. This phone-wide preference starts
off. Each chat uses only its own local history. Refresh after a late ACK,
retry or deletion. The estimate never sends packets, changes routes or
adjusts retries. No prediction history is saved or copied to diagnostics.

The estimate answers “How likely is an ACK for the next part under similar
conditions?” An ACK does not prove anyone read a message. A missing ACK
does not prove loss. Direct chats use the radio's six-byte key prefix, so
nodes sharing a prefix can contribute to the same conversation.

Unlike the totals above, the estimate uses the phone's submission timestamp
for the last seven days. It counts outbound direct parts with a recorded ACK
tag and a current status of acknowledged or unconfirmed. Multipart parts
count separately. A retry replaces the original attempt, so the entire
retried part is excluded. Frequent retries can remove more misses than
successes and make the estimate too optimistic. Pending sends, restored rows without ACK tags,
local failures and rejections are excluded.

The estimate needs at least ten eligible parts spanning 24 hours, including
one in the last 72 hours. These are app safeguards against a single burst
or stale history. Add-one smoothing gives `(ACKs + 1) / (parts + 2)`.
For example, eight ACKs from ten eligible parts produce a 75% estimate.
Conditions can change and parts from the same burst can be correlated.
