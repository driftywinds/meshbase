# Meshbase style sheet

**Read this before adding or changing anything a user can see.** It says how
every kind of element must look, read and behave. If an element is not covered,
use the closest one here and add a rule in the same pull request. Do not invent
a new look.

- This file: the rules for every element.
- [design-system.md](design-system.md): token values and details of specific screens.
- [chat-thread.md](chat-thread.md): the conversation screen.
- `lib/app/theme/meshbase_theme.dart`: the tokens. Code wins if a value differs.

"Must" and "never" are requirements. A change that breaks one needs the owner's
agreement and an edit to this file.

## 1. What Meshbase should feel like

Meshbase is a control hub for radios and contacts. It should feel like a good
instrument: dense, calm, exact and quick to scan.

1. **Dense on purpose.** Never remove, hide or collapse a radio fact, contact
   fact or tool to make a screen look cleaner. Fix order, grouping and format.
2. **Order shows priority.** The reason someone opened the screen comes first,
   reference facts later, destructive actions last.
3. **Quiet frame, clear data.** Headings, borders and captions step back so
   values stand out.
4. **Say it once.** One label, one value, at most one short caption.
5. **Honest.** Never show signal quality, delivery, accuracy or identity that
   the radio does not report.

## 2. What changed in 2.0.2, and why

| Element | Until 2.0.1 | Now | Reason |
| --- | --- | --- | --- |
| Section heading | Accent green | Grey | Green had stopped meaning anything |
| Card | Border and dividers | Fill and dividers, no border | Boxes inside boxes |
| Row subtitle | White in many rows | Always grey | A theme setting overrode the grey |
| Read-only fact row | 56 dp | About 40 dp | More facts per screen |
| Long value | Squeezed its label | Wraps below the label | Labels broke mid-word |
| Favourite star | Accent green | Amber `favourite` token | Not an action or a live state |
| Coding rate | `5/5` | `4/5` | The radio stores the denominator |
| Dates | Four formats | One short, one full | Same event looked different |
| Battery, uptime | `4034 mV`, `27668s` | `4.03 V`, `7h 41m` | Units people read |
| Explanations | Paragraphs | One sentence, only if it prevents a mistake | The interface was narrating itself |

## 3. Colour

Always read `context.palette`. Never write `Color(...)` or `Colors.*` outside
the theme file. Check dark and light.

| Token | Use for | Never for |
| --- | --- | --- |
| `ground` | Page background | Cards |
| `surface` | Cards, sheets, bars, floating map controls | Page background |
| `surfaceRaised` | Inputs, chips, dialogs, menus | Whole sections |
| `surfaceHigh` | Snack bars, tooltips, pressed states | Resting content |
| `textPrimary` | Names, labels, message text | Captions |
| `textSecondary` | Values beside labels, subtitles, headings, idle icons | The only copy of a warning |
| `accent` | Main action, selection, live connection, unread | Headings, favourites, decoration |
| `accentContainer` | Selected chip, tab pill, empty-state disc | Ordinary buttons |
| `favourite` | Favourite and pinned-contact stars | Warnings |
| `warning`, `warningContainer` | Something needs care | Emphasis |
| `danger`, `dangerContainer` | Failure and destructive actions | Negative numbers |
| `map*` | Map marker types | Anything off the map |
| `toneFor(name)` | Avatars and claimed sender names | Status |

- If three or more unrelated things on a screen are green, one is wrong.
- Colour never carries meaning alone. Add an icon or a word.
- No gradients, glows, glass effects or coloured shadows.

## 4. Type

The theme names one font family everywhere: Roboto, or the font the user
imported. A new component theme with a `TextStyle` must pass `fontFamily: font`,
or that text falls back to the phone maker's font.

Use `Theme.of(context).textTheme`. Never set a literal `fontSize`, except in
terminal views and the unread badge.

| Style | Size | Use |
| --- | --- | --- |
| `headlineSmall` | 24 | Onboarding titles only |
| `titleLarge` | 21 | App bar title, a contact's name on its page |
| `titleMedium` | 16 semibold | Empty-state title, sheet title |
| `titleSmall` | 14 semibold | Label above a group of chips or swatches |
| `bodyLarge` | 16 | Row titles, message text |
| `bodyMedium` | 15 | Values, paragraphs |
| `bodySmall` | 12.5 grey | Captions, metadata |
| `labelLarge` | 14 semibold | Buttons |
| `labelMedium` | 12 semibold | Section headings |
| `labelSmall` | 11 semibold | Small chips |

- Two weights per row at most. Bold is for unread and for titles.
- Changing numbers use tabular figures. `ValueRow` already does.
- Monospace is for keys, hex, paths, coordinates and console text only.
- Never use all caps, italics or wide letter spacing for effect.

## 5. Space, shape and depth

- Gaps come from `MeshbaseSpace`: 4, 8, 12, 16, 24, 32. The page gutter is 16.
- `SectionHeader` and `MeshCard` already include the gutter. Never put them in a
  list with its own side padding.
- Radii come from `MeshbaseRadius`: chips and labels 8, floating controls 12,
  cards and inputs 16, dialogs 24. Search and the message composer are pills.
- Only things that float have a shadow: map controls, menus, the add button.
- Never nest a card in a card.

## 6. Page structure

**App bar.** Plain title, left aligned, naming the thing. At most two actions on
a pushed page, then a menu. Main tabs use `MainTabToolbar`; do not add icons
beside it. Help is always `ManualHelpButton`.

**Section heading.** `SectionHeader`, one to three words, sentence case. It must
describe every row under it. Do not head a single obvious item.

**Order on a page:** current state, main action, controls, facts, diagnostics,
danger.

**Pull or refresh.** A refresh icon in the app bar. State when a reading was
taken if it can be old.

## 7. Elements

### Rows
- **Read-only fact:** `ValueRow(label, value)` in a `MeshCard`.
- **Row that opens something:** `ValueRow` or `ListTile` with a trailing chevron.
  It is at least 48 dp tall.
- **Row that leaves the app:** `open_in_new` instead of a chevron.
- **Row that acts at once:** no chevron. If it transmits, the label says so.
- **Leading icons:** all rows in a card have one, or none do. Never use the same
  icon for two actions on one screen.
- **Subtitle:** only if it adds something the title does not say. Two lines at most.
- **Unavailable:** keep the row, disabled, and say why ("Connect your radio first").
- **Missing value:** `—`. Never invent, never write "N/A".

### Cards
`MeshCard`: groups related rows. No border, no shadow, no extra `Divider`
between children, because it draws them. Bare lists (chats, contacts, search
results) have no card.

### Buttons
| Kind | Use | Limit |
| --- | --- | --- |
| `FilledButton` | The screen's main action | One per screen |
| `OutlinedButton` | A secondary action | Two side by side at most |
| `TextButton` | Dialog actions, low-key links | |
| `TextButton` in `danger` | Destructive | Always confirmed |
| `FloatingActionButton` | Create, on a main list | One |

Labels are a verb and a noun: "Scan nearby", "Reset path". Never "OK" for a
consequence, never "Submit". More than three actions become rows.

### Choices
| Choice | Element |
| --- | --- |
| On or off, takes effect now | `SwitchListTile` |
| One of 2 to 6 short options | `ChoiceChip` in a `Wrap` |
| One of many or changing options | Dropdown |
| Several at once | `FilterChip`, or checkboxes in a list |

Do not add `SegmentedButton` or radio lists. Selected chips show a tick.

### Text input
Filled field from the theme. Label above or inside, never only a placeholder for
something hard to remember. Helper text gives the range or format. Errors say
how to fix it and keep what was typed.

### Chips and status
- `MeshChip`: a type or state, never a button. Three per row at most.
- `StatusDot`: only beside a word.
- Unread: `UnreadCountBadge`. Hide counts of zero.

### Banners, snack bars, dialogs, sheets
- **`StatusBanner`:** one ongoing condition, one sentence, one action.
- **Snack bar:** the result of an action, under eight words. Offer Undo if possible.
- **Dialog:** a decision or a small form. The title asks the question, the body
  states the consequence, the button repeats the verb.
- **Bottom sheet:** options or details for the thing just tapped. Main actions
  first, facts after.
- Never stack two dialogs or show a dialog to announce success.

### Menus
Icon and label per item, most used first, destructive last after a divider.

### Empty, loading and error
Every screen that reads the radio has all three.
- **Empty:** `EmptyState`. Say what will appear and offer one way to start.
- **Loading:** `LoadingView`. Keep old data on screen during a refresh.
- **Error:** `LoadFailure`. Say what failed and offer Retry.

### Avatars and icons
- `MeshAvatar`: initial for people, `#` for channels, a type icon for repeaters,
  room servers and sensors. The colour comes from the name.
- Material outlined icons. Filled only when selected.
- 24 dp in bars and rows, 16 dp inline. Every icon button has a tooltip.
- No emoji, sparkles or illustrations as interface decoration.

### Lists of nodes and chats
Name first, over two lines if needed. Time on the right of the title line for
chats. Then status in grey. Every value keeps its label or unit.

### Messages
Follow [chat-thread.md](chat-thread.md). Channel sender names always carry the
unverified mark. An acknowledgement is never called read or delivered to a person.

### Map
- All floating controls share one style: `surface`, radius 12, 48 dp.
  Accent only while that control is active.
- One icon, one meaning. Phone location and radio location differ in icon and
  tooltip.
- Marker labels hug their text. Attribution stays visible on one line.
- Never draw range, accuracy or a route the radio did not report.

### Charts
One measure per chart, unit on the axis, accent line, grey grid. Show gaps as
gaps. State the period. No 3D, pies or decorative fills.

### Consoles
Monospace on `terminal`, using `terminal_widgets.dart`. Only CLI screens use it.

### Motion
Use `motion.dart`. Short, only to show where something came from. Respect the
system's reduced-motion setting. Nothing pulses to attract attention.

## 8. Values

| Value | Format | Helper |
| --- | --- | --- |
| Row time | `15:58`, `Yesterday`, `Sun`, `21 Dec` | `formatListTimestamp` |
| Age | `12m ago`, `3h ago` | `formatAge` |
| Full time | `21 Dec, 15:58` (year if not this year) | `formatDateTime` |
| Duration | `45s`, `12m`, `7h 41m`, `3d 4h` | `formatDuration` |
| Voltage | `4.03 V` | `formatVolts` |
| Frequency, bandwidth | `867.200 MHz`, `62.5 kHz` | `RadioDevice` labels |
| Spreading factor, coding rate | `SF7`, `4/5` | `RadioDevice` labels |
| Signal | `-57 dBm`, `+12.5 dB` | Always name RSSI or SNR |

- One space between number and unit, except `s`, `m`, `h`, `d`.
- Never turn voltage into a percentage or runtime.
- The same fact looks the same on every screen. If two readings can differ, say
  when each was taken.

## 9. Words

- Sentence case everywhere. British spelling: colour, favourite, licence.
- Plain words first; the MeshCore term may follow. Always explain a term that
  changes what the user should do.
- Fixed words: **contact** (saved), **node** (any device heard), **radio** (the
  connected one), **phone** (never "device"), **advert**, **acknowledged**,
  **path** (the hops).
- Cut any sentence that describes the interface, its defaults or how it was built.
- Keep a sentence that prevents a mistake: lost data, lost contact with the
  mesh, an unverified name, something being transmitted.
- No opcodes, frame names or firmware variables, except in Advanced tools, the
  CLI and Radio activity.
- Avoid: seamless, powerful, simply, curated, smart, "please note", exclamation
  marks.

| Instead of | Write |
| --- | --- |
| Curated highlight colours tuned for both light and dark themes. | Nothing |
| Notification behaviour can be customised in Settings → App. | A button that opens it |
| Not a complete reception history... so this is not a complete reception history. | One sentence |

## 10. Accessibility

- Touch targets are at least 48 dp.
- Works at 360 dp wide and at 2x text without cutting off a value.
- Text contrast is at least 4.5:1 in both themes and every accent.
- Icon-only controls have a tooltip or semantic label; headings are marked.
- Anything done by swipe or drag also has a button or menu item.

## 11. Before you open a pull request

- [ ] I reused an element from section 7, or added its rule here.
- [ ] Nothing factual was removed or hidden.
- [ ] Accent only marks action, selection, unread or live connection.
- [ ] No literal colours, font sizes, gaps or radii.
- [ ] Dates, volts and durations use the helpers in section 8.
- [ ] Each sentence prevents a mistake or gives a fact.
- [ ] Checked dark, light, 360 dp and large text.
- [ ] Empty, loading and error states exist and are tested.
- [ ] `test/visual_rules_test.dart` passes. New shared rules got a test there.
- [ ] The manual and its screenshots still match.
