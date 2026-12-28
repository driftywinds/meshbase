# AGENTS.md

Meshbase is a Flutter Android client for **MeshCore** mesh radios: a modern
Material 3 client driven by the firmware's companion protocol over Bluetooth.
Every task is one work item with
one owner and one verification path, and nothing lands without a test and a
green PR.

## Agent skills

### Issue tracker

Issues live in GitHub Issues on `driftywinds/meshbase`. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context. See `docs/agents/domain.md`.

### Style sheet

Read `docs/style-sheet.md` before adding or changing anything a user can see. It
says how every element must look, read and behave. If an element is missing, add
its rule in the same PR instead of inventing a look. Information density is
intentional: never remove or hide radio or contact facts to simplify a screen.

## Hard constraints

These are decisions already made. Do not "fix" them without an ADR that
supersedes them.

- **Theme modes.** Dark is the default; Light and System plus curated accent
  colours are supported (ADR-0007 supersedes ADR-0002 for theme modes). Never
  write a raw colour where a theme token exists; read `context.palette`.
- **Clean-room protocol.** Never depend on, vendor or copy `meshcore_dart`
  (`wel97459/meshcore.dart`) — it is **GPL-3.0** and would relicense this app.
  The firmware and every official client library are **MIT**. Implement from
  `examples/companion_radio/MyMesh.cpp` and `docs/companion_protocol.md`.
- **The firmware is the spec.** The protocol doc lags the implementation (doc:
  v1.12.0+, firmware HEAD: v1.19.0 / code 14, ~20 commands undocumented). When
  they disagree, `MyMesh.cpp` wins and the divergence is written down.
- **Nothing about the hardware is constant.** Channel slots are 1, 8 or 40 and
  the contact cap is 100, both build-time firmware flags surfaced by
  `DEVICE_INFO`. Read them at connect time; never hardcode.
- **The radio keeps no history.** The companion radio holds a 16-entry RAM
  queue drained by `SYNC_NEXT_MESSAGE`. Chat history, unread counts and
  scrollback belong to the app, which is therefore the system of record.
- **176 bytes is the ceiling.** One host frame per BLE write, 176 bytes
  including the type byte; message text is 160 bytes. Chunking is our job.
- **Group messages are unauthenticated.** No sender signature; the sender name
  is spoofable. Never render a channel message as verified.
- **Secrets never enter the repo.** The release keystore exists only in GitHub
  Actions secrets.

## Evidence, not assumption

MeshCore is a radio protocol. A guessed byte, timeout or limit does not raise an
exception — it produces silence on the air and hours of confusion. Nothing here
may be assumed, estimated, or filled in with a plausible default.

- **Every opcode, frame layout, constant, limit and timing is traced to a
  primary source** and cited next to the code that depends on it: the firmware
  (`examples/companion_radio/MyMesh.cpp`, `src/...`), the protocol docs
  (`docs/companion_protocol.md`, `docs/packet_format.md`), or a capture from
  real hardware. The pinned reference is upstream `meshcore-dev/MeshCore` at
  firmware **v1.19.0 / code 14**; when the pin moves, it moves in the same
  commit as the code following it.
- **When a fact cannot be established, stop and say so.** Open a research
  ticket or state plainly that it is unverified. Never invent a value to keep
  moving, and never let a test encode a guess.
- **Firmware beats documentation.** The protocol doc lags the implementation by
  ~20 commands. Where they disagree, follow the source and record the
  divergence where it is handled.
- **The interface may not claim what the radio cannot report.** No invented
  position accuracy, signal strength, delivery guarantee, sender verification or
  timing estimate. If the protocol does not carry it, the UI does not show it.
- **Test numbers are copied from source or captured from hardware**, never
  written to make a test pass.

## Environment

| Tool | Path | Notes |
| --- | --- | --- |
| Flutter SDK | `W:\repos\OTDA\.tmp\flutter-sdk\flutter` | Reuse this SDK. Do not download another. |
| Android SDK | **none, by design** | Never install one. APKs are built only in GitHub Actions. |
| Java | Temurin 17 | Required by the Android Gradle Plugin. |
| `gh` | Authenticated as `driftywinds` | `repo` + `workflow` scopes; the tracker and releases go through it. |

The local SDK is **Flutter 3.50.3 / Dart 3.14.3**, which is current stable on
this machine. CI pins the same version string in every workflow. A version skew
between the two is a bug in CI, not in the app.

**There is no Android SDK on this machine and there must not be one.** It is
several hundred megabytes of platform and build-tools that will not fit, so
`flutter build apk` is expected to fail here and that is not a bug to fix. The
local gate is `dart format`, `flutter analyze` and `flutter test`; the APK is the
release workflow's job. A local Android build is never proof.

**`dart.exe` on this box cannot write outside `W:`.** An AV/EDR rule denies
unsigned binaries access to `C:\`, `%APPDATA%`, `%LOCALAPPDATA%` and `%TEMP%`
(`cmd.exe` and `java.exe` are signed and unaffected). Flutter's tool state,
pub cache and temp directories must therefore be redirected onto `W:` before
invoking `flutter.bat`, or it exits with "failed to write `.flutter_tool_state`".
`tool/dev-env.ps1` sets that environment; source it first when a command fails
for that reason.

## Layout

```text
lib/
  app/         theme, router, shell, bottom navigation
  features/    chats/ contacts/ map/ settings/ connect/
  core/        database, transport, models, l10n
packages/
  meshcore_protocol/   pure Dart, no Flutter imports, golden-byte tested
test/                  unit, widget, protocol vectors, fixtures
docs/                  ADRs, agent docs, architecture
```

The protocol package must stay Flutter-free so it can be tested on the Dart VM
and reused by a desktop or web build later.

## The loop

### Roles

- **Lead** — owns the goal, scope, plan, integration and the final answer.
- **Builder** — implements on one branch, adds tests, hands back proof. A
  builder never merges its own change.
- **Reviewer** — read-only. Checks the diff against the plan and this file.
- **Release owner** — tags, dispatches the release, verifies assets.

One agent may hold several roles. The lead always owns the final answer.

### Subagents

- **Use subagents proactively on every task where they can shorten or
  strengthen the work** — do not wait for the user to ask. Research, codebase
  reconnaissance, independent test/review passes and separable verification
  are the default candidates.
- Use **up to three subagents in parallel** per task, each with a focused,
  self-contained brief. A subagent gets a fresh context, so include the goal,
  constraints, files/areas to inspect and the exact output expected.
- Research subagents are read-only by default: no edits, no commits and no
  tracker changes unless the lead explicitly assigns that work. The lead
  reviews their findings, checks citations and owns the integrated result.
- Do not delegate a tiny or blocking single-step change when delegation would
  cost more than it saves. Skip subagents only when they are not useful, not
  merely because the task looks quick.

### Stages

| Stage | Do | Done when |
| --- | --- | --- |
| **Intake** | Restate the goal in one sentence; check branch and tree; name the owner. | Goal, lane and owner are written down. |
| **Recon** | Read this file, the glossary, relevant ADRs and the existing pattern before inventing one. List files, APIs and tests you expect to touch. | Touchpoints and unknowns are listed; no edit has started. |
| **Plan** | Choose the smallest reversible change; name the test that will prove it; decide what is out of scope. | Plan and proof are written; rollback is obvious. |
| **Build** | Branch. Implement, add tests, run the formatter. Keep unrelated cleanups out. | Diff is scoped and tests cover the change. |
| **Prove** | Run the cheapest checks locally, then the real gate: the PR's `analyze-and-test` job. | Green CI, or a documented exception. |
| **Review** | Compare diff to plan. Check error paths, permissions, offline behaviour, docs. | Approved, or a concrete change list. |
| **Land** | Squash-merge by default; when the issue/PR explicitly requires preserving multiple commits, rebase-merge after green CI. Delete the branch, sync the target branch. | Target contains the change and the tree is clean. |
| **Record** | Update docs, glossary, ADRs and the issue when behaviour or vocabulary changed. | The record explains what shipped and how it was proved. |

### Lanes

| Lane | Path |
| --- | --- |
| **Code** | Branch → PR → CI → review → squash-merge by default, or rebase-merge when commit history is explicitly required. |
| **Docs** | Branch → PR → merge straight away. Check links and tables locally, and do not wait for CI. Applies only when the diff is documentation alone. |
| **Research** | Primary sources, then a note under `_research/` (git-ignored) or `docs/`. No code. |
| **Release** | Tag on `main`, dispatch the workflow, verify assets and notes. |

## Commits and pull requests

- **One logical change per commit.** Conventional Commits: `feat:`, `fix:`,
  `test:`, `docs:`, `refactor:`, `perf:`, `chore:`, `ci:`.
- **Big feature → branch + PR**. Small fix → PR as well; nothing goes straight to
  `main`.
- Squash-merge PRs by default. When the issue or PR explicitly requires
  preserving multiple logical commits (for example one commit per requested
  point), **rebase-merge** after green CI instead of squashing; never discard
  commits the task explicitly asked to keep. Rebase-merge keeps history linear.
- Never force-push `main`. Never rewrite shared history.
- A PR body says what changed, why, how it was proved (commands and CI run),
  what it deliberately does not do, and shows screenshots for UI work.

## Testing

- Every behaviour ships with a test. A bug fix starts with a failing test.
- Protocol code is tested against golden byte vectors derived from firmware
  frames; the transport is a fake, so the whole protocol suite runs without
  hardware in CI.
- Every screen gets widget tests for its empty, loading, populated and error
  states.
- Database tests run on `sqflite_common_ffi`; no test touches a real radio.
- CI on every PR runs `dart format --set-exit-if-changed`, `flutter analyze`,
  `flutter test --coverage` and the protocol package tests. The Android APK is
  built by the release workflow, not on pull requests.

## Keep documentation in sync

- Follow the [localization guide](docs/localization.md) when changing UI text.
  Keep Flutter messages in `lib/l10n/app_en.arb` and native Android labels in
  `android/app/src/main/res/values/strings.xml`. Update affected translations,
  preserve placeholder types and run `flutter gen-l10n`. Keep generated Dart
  out of Git and use stable identifiers for behavior and stored data.
- For every code change, check the affected user journeys against the Android
  user manual in `manual/src/content/docs/`, the README, and relevant `docs/`
  references. Update affected pages in the same PR, including cross-links,
  screen names, defaults, limits, permissions, errors and recovery steps.
  Check related guides when moving, renaming or retiring a control.
- Verify instructions against the implementation and tests. Identify features
  that require a newer build or firmware, and mark experimental features.
  Keep version and download references current when cutting a stable release.
- Review affected screenshots and captions. Replace outdated images with
  approved, sanitised captures, or remove misleading images and record the
  exact replacement screen and state in `manual/SCREENSHOTS.md`. Never commit
  keys, QR credentials, private conversations or real personal locations.
- For manual changes, run `npm ci` and `npm run build` from `manual/` with
  the Node version in `.node-version`. Check changed pages on a phone-sized
  viewport and desktop. Include documentation changes and verification in
  the PR summary, or explain why the change has no documentation impact.

## Release

- Trigger: pushing a tag `vX.Y.Z`, or `workflow_dispatch` with a tag input.
- `versionName` comes from the tag, and the tag is compiled into the app as
  `--dart-define=MESHBASE_BUILD=<version>`. `versionCode` is `10000` plus the
  workflow run number: one code for every artifact (all APKs and the AAB), above
  the legacy ABI-offset codes. `abis: all` builds each ABI as its own
  single-target build, never `--split-per-abi`, so AGP adds no ABI offsets.
- Default artifact is a single **arm64-v8a** APK. Manual dispatch additionally
  offers `armeabi-v7a`, `x86_64`, a universal APK and an AAB.
- Every release is published as a **prerelease** with `SHA256SUMS`.
- Signing material arrives as `ANDROID_KEYSTORE_BASE64`,
  `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`.
  A CI release build refuses to produce an unsigned artifact.

## Handoff

Every handoff — to a reviewer, a subagent or the next session — carries:

```text
Goal:
Scope / non-goals:
Branch + commit:
Files touched:
Proof (commands, CI run, read-back):
Open questions / risks:
```

## Definition of done

- The issue's acceptance criteria are met, and anything deferred is named.
- Tests cover the new behaviour and the failure mode.
- `dart format`, `flutter analyze` and `flutter test` pass locally and in CI.
- Docs, glossary and ADRs match what the code now does.
- The diff contains no secrets, no build output and no unrelated formatting.
