# Design system

Meshbase ships Dark (default), Light and System themes plus six curated accent
colours ([ADR-0007](adr/0007-theme-modes-and-accent-colours.md), superseding
ADR-0002). Screens never write a raw colour, radius or gap: they read a
semantic token from `context.palette`, or use one of the shared widgets below.
The chat thread has its own page, [chat-thread.md](chat-thread.md). The rules for
every kind of element are in [style-sheet.md](style-sheet.md); read it first.

## Tokens — `lib/app/theme/meshbase_theme.dart`

| Group | Names | Use |
| --- | --- | --- |
| `context.palette` (`MeshbasePalette`) | `ground`, `terminal`, `surface`, `surfaceRaised`, `surfaceHigh` | Page, terminals, cards and bars, raised controls, menus and snack bars |
| | `textPrimary`, `textSecondary` | Body and headings, metadata and disabled content |
| | `accent`, `accentContainer`, `onAccentContainer`, `onAccent` | Selection, primary actions, connection state; `onAccent` is the content drawn on the accent fill |
| | `danger`, `dangerContainer`, `onDangerContainer`, `onDanger`, `warning`, `warningContainer` | Failures and destructive rows, unverified or cautionary notes |
| | `ownBubble`, `onOwnBubble`, `onOwnBubbleMuted` | Outbound message bubbles and their text/metadata |
| | `favourite` | Favourite stars, kept apart from the accent |
| | `mapChat`, `mapRepeater`, `mapRoomServer`, `mapSensor`, `shadow` | Map marker fills and floating-control shadows |
| `context.palette.toneFor(seed)` / `MeshbaseTone` | eight tonal pairs per brightness | Stable avatar and claimed-name colour for a node, channel or sender |
| `MeshbaseSpace` | `xs 4` `sm 8` `md 12` `lg 16` `xl 24` `xxl 32`, `gutter 16` | Every gap and page padding |
| `MeshbaseRadius` | `sm 8` `md 12` `lg 16` `xl 24` `pill` | Cards 16, fields 16 (search and composer: pill), dialogs 24 |

`MeshbaseTheme.dark()` and `MeshbaseTheme.light()` build the `ThemeData` and
`ColorScheme` from the palette and accept a `MeshbaseAccent` (green default,
blue, teal, amber, rose, violet). They style app bars, navigation, list tiles,
dividers, input fields, dialogs, sheets, snack bars, menus, buttons and
tooltips, so a plain `ListTile`, `AlertDialog` or `FilledButton` is already
on-system in either brightness.

## Shared widgets — `lib/app/widgets/mesh_widgets.dart`

| Widget | Purpose |
| --- | --- |
| `MeshAvatar(seed, icon?, size)` | Round avatar, initial or glyph, toned by `seed`. Channels use `Icons.tag`; repeaters, room servers and sensors use a type glyph. |
| `StatusBanner(text, icon, tone)` | One factual line: radio offline, login needed, an error. Wrap in `ClipRRect(lg)` when it sits inside a padded list. |
| `EmptyState(icon, title, body?, action?)` | Empty, not-yet and nothing-found. |
| `LoadFailure(error, onRetry)` | A radio read that failed, with `Refresh`. |
| `LoadingView` | A centred spinner while the radio is read. |
| `SectionHeader(title)` | Quiet grey section label. Has the page gutter built in. |
| `MeshCard(children, margin, dividers)` | Grouped rows on borderless `surface` with hairlines. A `Material`, so rows keep their ink. |
| `ValueRow(label, value, monospace, onTap)` | Values wrap below their labels when needed. Read-only rows are compact (40 dp); tappable rows are 48 dp and show a chevron. `monospace` for keys, paths and hex. |
| `MeshChip(label, icon, color, background)` | A small tonal label: node type, favourite. |
| `StatusDot(color)` | A filled dot beside a name. |

`formatAge` (`lib/core/chat_message.dart`) gives `just now`, `12m ago`, `3h ago`,
then the list timestamp. `formatListTimestamp` is the chat-list time.
`formatShortAge` drops only the `ago` suffix for the contacts row's compact
heard age.

## Screen conventions

- **Lists of facts** sit in a `MeshCard` under a `SectionHeader`; tappable rows
  carry a trailing `chevron_right`. A row that needs a connected radio is
  `enabled: false` while the radio is away.
- **Every screen that reads from the radio** has the same four states:
  `LoadingView`, `LoadFailure`, an `EmptyState` and the populated list.
- **Avatars are tonal**, never grey: the same node or channel looks the same in
  the chat list, the contact list, a thread and its detail page.
- **Chat and contact rows** give the name the full title line, wrapping to two
  lines when needed. A chat row puts its time at the end of the title line. Contact
  ages, type chips and status icons sit in the subtitle, and only the unread badge
  or overflow action stays in the trailing slot.
- **Contact rows** keep route, short heard age and, only when reported,
  `last msg SNR +X dB` in compact wrapping fragments; an unavailable SNR is
  omitted, never shown as a placeholder, and the SNR is never ellipsized at
  phone widths or large text scales. Swiping acts without dismissing the row
  (toward the end: Message for chat contacts; toward the start: Favourite),
  and the overflow keeps the remaining actions.
- **A one-line condition** (offline, login needed) is a `StatusBanner`, never a
  bare `Text` in a coloured box.
- **Console text** (CLI, transcripts, keys, paths) is monospace on `surface`.
- **Forms** keep their field order; groups of switches live in a zero-margin
  `MeshCard` under a `SectionHeader`.
- **Honesty rules still apply** (AGENTS.md): nothing in the UI claims a signal,
  accuracy, delivery or identity the protocol does not carry. `Heard 12m ago`
  is derived from the advert timestamp the radio reported, nothing more.

## Radio parameter safety

Settings → Radio edits Frequency, Bandwidth, Spreading factor and Coding rate.
Any change to one of those four values opens a confirmation **before** the
write, saying that the radio can lose contact with the local mesh and the
current network, that Bluetooth stays connected, that the firmware applies the
new parameters immediately without a reboot or flash, and that the accepted
ranges are firmware bounds only — not regulatory or regional approval.
The onboarding preset step uses the same shared confirmation before
`CMD_SET_RADIO_PARAMS`.

- `Cancel` closes the dialog without calling `RadioController.setRadioParams`,
  so no `CMD_SET_RADIO_PARAMS` frame is sent.
- `Apply parameters` sends the command once and then re-reads the radio's
  state through the normal `refreshSelf` path.
- A timeout (`MeshcoreTimeoutException` / `TimeoutException`) or any other
  failure is reported as unconfirmed: the new parameters may already be
  applied, so the user should check the radio settings before trying again.
  The app never auto-retries and never claims a rollback; the firmware handler
  has none and a timeout does not reveal whether the frame arrived.
- Toggling only the `Repeat` switch does not change those four parameters, so
  it uses its existing immediate write and allowed-frequency validation.

The wording lives in `Strings.radioParamsWarning*` /
`Strings.radioParamsUnconfirmed`; `describeRadioParamsError` in
`lib/core/error_text.dart` chooses the honest failure sentence. The source for
the immediate-apply behaviour and the range checks is the firmware
`CMD_SET_RADIO_PARAMS` handler cited in `lib/features/settings/radio_settings_page.dart`
(`MyMesh.cpp:1415-1450` at the v1.19.0 / code 14 pin).

## Main-tab toolbar

`MainTabToolbar` (`lib/app/widgets/main_tab_toolbar.dart`) is the shared
top-right action row on the four main tabs only — Chats, Contacts, Map and
Settings. Pushed screens, onboarding, dialogs and bottom sheets never carry
it.

- The advert three-dot menu (`RadioAdvertMenu`) is always the last action and
  cannot be disabled or reordered.
- The optional icon pool is exactly Bluetooth (the existing connected /
  disconnected flow with its disconnect confirmation and Connect page), Signal
  Info (`SignalInfoAction` → `showSignalInfo`) and LoRa scan (`openLoraScan`).
  Defaults are Bluetooth then Signal Info, with LoRa scan off.
- Selected icons appear in the saved order. Chats keeps its search action as a
  separate leading app-bar action, but no longer owns a Bluetooth button:
  turning the universal Bluetooth icon off removes it from every main tab.
- Settings → App → Main tab toolbar shows a checkbox per optional icon and a
  `ReorderableListView` of the same three rows. Only selected rows carry a
  drag handle; unchecked rows stay in the pool below them. The three-dot menu
  is not listed. The four main tabs rebuild reactively from
  `AppModel.toolbarConfig`.
- The group uses the normal `SectionHeader`, `MeshCard`, `Checkbox` and theme
  tokens, and fits a 360 dp phone width.

## Logo and app icon

`assets/meshbase-logo.svg` is the plain black, transparent mark. The app never
ships a coloured copy: `MeshLogo` (`lib/app/widgets/mesh_widgets.dart`) tints it
with a theme colour, and uses it on the onboarding/connect header and the App
tab's About header. Keep the mark on `context.palette.accent` or
`context.palette.onAccentContainer`, never a raw colour.

`assets/meshbase-app-icon.svg` is the launcher icon source only. The generated
Android assets are committed:

- legacy `mipmap-*/ic_launcher.png` and `ic_launcher_round.png`;
- adaptive `mipmap-anydpi-v26/ic_launcher.xml` / `ic_launcher_round.xml` with the
  SVG's own `#D5F0F9` background and `mipmap-*/ic_launcher_foreground.png`;
- `values/colors.xml` holds that background colour.

Themed icons (Android 13+) use `drawable/ic_launcher_monochrome.xml`, a vector of
the path in `assets/meshbase-logo.svg`. Launchers tint this layer by its alpha
alone, so it must stay the bare globe on transparency. Never point it at
`ic_launcher_foreground`: that image has an opaque tile and renders as a solid
block. If the logo path changes, copy it into this file too.

After changing the icon SVG, regenerate with:

```powershell
flutter test tool/render_brand_assets_test.dart
```

The tool is not part of CI's `test/` run; regenerating the binaries is a
deliberate, reviewable step.

## LoRa nearby scan screen

`lib/features/scan/lora_scan_page.dart` is opened through the reusable
`openLoraScan(context, model: ..., controller: ...)` entry point; the optional
LoRa scan icon in the universal main-tab toolbar calls it.

- The standard app bar carries `LoRa nearby scan`. A single primary
  `Scan nearby` / `Scan again` button starts one 12 s session; while it is in
  flight the same spot shows a linear progress indicator, `Listening for
  replies…` and `Cancel scan`. `Scan finished.` / `Scan cancelled.` are quiet
  secondary lines, never a claim of delivery or completion by the radio.
- Honest top banners: disconnected (`Connect a radio to scan nearby nodes.`),
  connecting, device info unavailable, firmware below code 8
  (`Nearby scan needs a radio with firmware code 8 or newer.`) and a failed
  send (`StatusBanner` danger). A failed or empty scan still offers scan again.
- **Answered scan** is a `SectionHeader` with a note explaining the
  two SNRs. It shows only live tagged replies: type, RSSI, local SNR (this
  radio), remote SNR (reported by the answerer) and reply path. A known
  contact gives the name and opens its normal contact detail; a known contact
  with a plausible reported position also gets the `map` action that opens a
  pushed `MapPage` focused on its marker (`initialMarkerId`). An unknown node
  with a full key has an add Contact form prefilled with key/type; a
  prefix-only unknown node is labelled as not addable. Unknown nodes never get
  message or telemetry actions.
- **Recently heard** is a separate `SectionHeader` with the note that these
  nodes did not necessarily answer. It lists saved contacts that have a
  `lastAdvert`, newest advert first, minus the identities that answered this
  session. Rows show type plus `Heard <age>` and open the normal contact (and
  map marker where available). The empty state is `No saved contact has a
  recorded advert yet.`
- The whole screen is `ListView` + `MeshCard` + theme tokens, tested at 360 dp
  phone width in the dark theme.

## Contact QR screen

Two tabs (`Scan`, `My QR`) under the standard app bar. The scan preview sits
under a quiet instruction banner and, when needed, the radio-offline warning;
the detected-contact card is a surface card at the bottom with the avatar, type,
monospace public key, an `Add contact` filled button and `Scan again`. Permission
and camera errors are centred icon/title/body states with one action.

The generated QR is always pure dark-on-white in a white rounded tile, never
tinted by the active theme — contrast is the point. It carries a semantics label
naming the node. Keep the URL generated by `lib/core/contact_qr.dart`; do not
hand-roll the query string.

## Contact cards in threads

A message whose whole text is a valid `meshcore://contact/add?…` link renders
as a card inside the normal bubble: a type icon, the contact name, a quiet
`LoRa contact (<kind>) · <KEY PREFIX>` line, one body line and the usual time /
delivery metadata. Outgoing cards say "Your LoRa contact card: people here can
add your radio"; received cards invite a tap. The card uses the same bubble
background, radius and text colours as the thread; the body text is not a raw
URL. A tap on a received card opens the standard confirmation dialog before
`CMD_ADD_UPDATE_CONTACT`; an outgoing card is not tappable. Unknown or partial
links render as ordinary text.

## Admin login dialog

The login dialog is titled `Log in` and shows the node name, one 15-character
obscured password field and a `Remember password` switch with the
secure-storage note. `Cancel` and `Save` sit in the standard dialog action row.
The dialog never shows login and logout together; after the node's
`LOGIN_SUCCESS` push, the contact page's Admin section swaps `Log in` for the
admin tools and `Log out`. The switch is off by default for a first login and
on when a saved password was prefilled. The password is never shown in clear,
logged or put in the database.

## Signal info sheet

`SignalInfoAction` is the reusable top-bar action for the Signal info bottom
sheet ([signal-info.md](signal-info.md)); the optional Signal info icon in the
universal main-tab toolbar uses it. The sheet has a compact title row with
Refresh and Close,
scrolls within a height-capped safe area, and uses the same
`SectionHeader` and `MeshCard`/`ValueRow` facts as Statistics for its three
groups: phone ↔ radio BLE link RSSI, radio latest LoRa RF stats and radio
battery. The BLE group pairs the exact dBm with four short bars (active in
`context.palette.accent`, inactive in `context.palette.outlineStrong`) and a word; bar heights
are a UI scale, not a link-quality measurement. Each card ends in quiet
`bodySmall` captions for scope and freshness. An unavailable or failed group
is an inline info/error notice in the card, never a placeholder reading or
empty bars. The no-radio state is the shared `EmptyState`. No raw colours or
percentage battery display are used.

## Tests that pin the UI

Several widget tests find text exactly once (`Strings.connectRadio` on the
connect screen, `Strings.pairingHint`, `'2'` for an unread count, a contact's
name on the list). When restyling, keep a string on screen once, and do not
reuse `Icons.bluetooth_disabled` anywhere on the Chats screen except the
universal Bluetooth action.

### Adaptive states

Status actions move below their notice when text scaling leaves little room.
Empty states use the active accent pair. Failed reads use the danger pair
and retain a retry action. The loading spinner has a spoken label.

The Settings connection card keeps the Bluetooth avatar, connected name
and Disconnect icon in one row. The name wraps as needed. The icon retains
a 48 dp target, tooltip and confirmation. Board and firmware details appear
once in the Device section.

### Telemetry history

Open a contact’s Node tools or the radio’s Advanced tools and select
Telemetry history. Scalar readings are grouped by channel and type.
The graph uses the phone receipt time on the horizontal axis and reports
the observed range in the selected unit. A single point waits for a second
reading. Vector and location readings remain visible in the timestamped
list. Refresh reads local history without sending a command. Clearing the
selected node’s history requires confirmation.
