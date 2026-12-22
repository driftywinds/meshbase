# Field mode

Open **Settings → MeshCore → Manage → Field mode**. The dashboard uses the shared cards, section headings and text styles with your current theme. Every action is at least 56 dp tall. Close it with **×** or Android Back.

Sections run in field order:

- **Connection** — the phone’s link to the radio and the radio name, a normal battery line (`4.15 V`) with its reading time or **last device info**, and **Refresh voltage**. Refresh asks the connected companion for its battery reading. Neither reading indicates remaining runtime.
- **Mesh activity** — the latest advert observed by this phone for the current radio. It cannot prove a node is still online. **Heard devices** opens the history.
- **Phone location** — see below.
- **Map tools** — a 2x2 grid of large tiles at normal text sizes; at large text sizes the tiles stack in one column. Each opens its tool on the Map tab.
- **Favourites** — opens your starred contacts. Chat contacts open a conversation and other types open contact details.
- **Keep screen awake** — starts off, sits last, and applies only while the dashboard is visible. It can increase battery use.

## Phone location

Tap **Get location** for a single foreground reading. Android may ask for permission. The dashboard shows the phone’s fix time and horizontal accuracy when available. **Update location** requests another reading. **Clear location**, backgrounding the app or closing the dashboard clears the displayed fix.

**Get location** is the only filled button; the other actions are outlined.

- **Save private waypoint** saves the displayed point with a timestamped label on this phone. It uses the existing map waypoint library, available across radio changes. Manage saved points under **Map → Field layers → Private waypoints**. Clearing the dashboard fix does not delete saved points.
- **Share coordinates** asks for confirmation. Choose a chat to append the displayed coordinates to its draft. The normal composer opens so you can review or delete them. Only pressing **Send** submits the draft. A draft can remain on this phone if you leave the chat.

## Map tools

Choose **Offline maps**, **Private waypoints**, **Trails** or **Coverage** to leave the dashboard and open the tool on the Map tab. The map uses the current map source, which can request online tiles. Select a downloaded region before heading offline. Opening a tool does not start a recording or transmit your position. Trail and coverage recording have separate start controls.
