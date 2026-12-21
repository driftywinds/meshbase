# Node watchlist

Open **Contacts → Heard → Node watchlist** (the eye icon). Meshbase needs a known radio identity first. Search by name or public key, then tap **+** on a saved contact or a node from Heard. Tap the abbreviated key to inspect the full key. Use **−** to remove the watch.

Watches are local to this phone and radio. They use full public keys, so changing a name or sharing a short key prefix does not combine two nodes. Watching never adds a radio contact, polls a node or transmits anything.

**Advert received** shows the phone's local time when Meshbase observed a live advert push from the radio. It does not establish current presence or direct range. A contact sync or sender timestamp alone cannot produce this status. Clearing Heard history also removes these observation times, unsaved names and alert cooldown timestamps for that radio. Your watches and alert choices stay in place, so the next eligible advert can alert you immediately.

## Optional alerts

Watches start silent. Tap the bell to enable or disable watch alerts for one node. Separate favourite and repeater rules remain available when watch alerts are off. When enabled, a watch alert replaces those alerts for the same advert. Quiet hours and hidden previews apply. Meshbase waits at least five minutes per node between watch alerts, or longer if your notification cooldown is longer.

The latest alert replaces the previous watch notification for that radio. Tap it to open the list if the same radio identity is still loaded. Notifications need Android notification permission and an active connection receiving advert pushes. Missed alerts are not replayed.
