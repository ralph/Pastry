# App Store metadata

What is on the record in App Store Connect, and why each value is what it is.
Character limits are Apple's.

**Read `submission-blocker.md`** for what still stands between this and a
submission.

| | |
| --- | --- |
| App ID | `6833662343` |
| Bundle ID record | `TVTSP57476` (`de.rvdh.Pastry`, team `89S4HZY343`) |
| State | `WAITING_FOR_REVIEW` since 2026-12-30 |
| Review submission | `26c9bbe3-7bef-4db9-995c-259d1ee52707`, submitted 2026-12-30 |
| Previous submissions | `3fc0eed0-9dcb-4b9a-a710-76f68c1a2b04` (1.1.0), submitted 2026-12-27 and cancelled 2026-12-30 for 1.1.1; `8a15fe95-07ad-4f7f-895d-65a565e27314` (1.0.0), submitted 2026-12-16 and cancelled 2026-12-27 for 1.1.0; `c8da8ea3-54bd-4206-ba68-6c3c1f7d0186`, `82c5dae8-7211-4e69-bac5-bd0ad485aaa9` and `472f0599-47a5-4d15-969e-fca2a7fce1d3`, submitted 2026-12-02 and 2026-12-01 (twice); `e8374a51-5697-4e24-be56-bd630ecb04cf`, submitted 2026-11-19 and cancelled 2026-12-01 to resubmit with German; `ffeaf8c8-db9e-419d-8dc5-e170654ed04c`, submitted 2026-11-12 and rejected 2026-11-13 under Guideline 2.1 |
| Version record | `4b36da2c-8b65-4331-92db-22165befc675` — there is exactly one, reused and edited for each version rather than created afresh, which is why the id in the `review details-create` example below keeps working |

---

## Identity

| Field | Value |
| --- | --- |
| Name (30) | `Pastry: Clipboard Manager` |
| Subtitle (30) | `Clipboard history, instantly` |
| Bundle ID | `de.rvdh.Pastry` |
| SKU | `pastry` |
| Primary language | English (U.S.), with German alongside it — see [metadata-de.md](metadata-de.md) |
| Version | `1.1.1` |
| Build | `21.1`, attached; the one the tag `v1.1.1` uploaded |
| Release type | `AFTER_APPROVAL` — ships itself once review passes |
| Price | Free, all territories, available in new territories |
| Copyright | `2026 Ralph von der Heyden` |
| Age rating | 4+ (every content question declared none/false) |

### The app is not called "Pastry" on the store

It cannot be. App names are unique across **all** App Store Connect accounts,
including names merely *reserved* by developers who never shipped. Three were
refused with `ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE.DIFFERENT_ACCOUNT`:

```
Pastry                    TAKEN
Pastry Clipboard          TAKEN
Pastry Clipboard Manager  TAKEN
Pastry: Clipboard Manager available  ← chosen
```

A public store search for "Pastry" returns only bakery apps and match-3 games,
so these are reservations rather than shipped apps. Note that the public search
cannot tell you this — only an attempted create or rename can.

The app itself is still called Pastry: the bundle name, the site, the DMG and
the repository are unchanged. Only the store listing carries the longer name.

## Categories

| | |
| --- | --- |
| Primary | **Productivity** |
| Secondary | **Utilities** |

Productivity is where clipboard managers are found and browsed. Utilities as
secondary because a menu-bar tool with no document model fits there too.

## Keywords (100 characters)

```
paste,copy,snippet,pasteboard,menubar,hotkey,clips,buffer,productivity,shortcut,keyboard,text
```

93 characters. Notes on what is deliberately absent:

- **`clipboard`, `manager`, `history`** — all three appear in the name or the
  subtitle, and Apple indexes those already. `asc validate` flags the overlap
  as wasted characters, which it is.
- **`Pastry`** — the app name is indexed; repeating it wastes characters.
- **`Flycut`, `Jumpcut`** — competitor and predecessor names are a rejection
  risk under App Store Review 2.3.7, even though Pastry descends from them.
- Plurals of words already present: Apple matches them automatically.

## Promotional text (170)

Changeable without a new build, so it is the place for anything time-bound.

```
Pastry remembers what you copy and gives it back with a keystroke. Hold Shift-Command-V, tap back through your history, let go to paste. No sync, no telemetry.
```

159 characters.

**Apple rejects `⇧` and `⌘` in this field**, with
`An attribute value has invalid characters`. The modifiers have to be spelled
out here. The description field accepts them, which is why it still uses them.

## Description (4000)

2,308 characters. Held as prose with blank lines between paragraphs — the App
Store renders the text verbatim, so it must not carry the hard wrapping this
document uses.

On the record since 2026-12-27, with 1.1.0.

```
Pastry remembers what you copy, so you can paste something from five minutes ago without going to find it again.

It lives in the menu bar and stays out of your way.

GIVE IT BACK TWO WAYS

Hold ⇧⌘V and tap V to walk back through your history in a panel on screen. Let go of the modifiers and the clipping you stopped on is pasted where you were typing. It is one gesture, and your hands never leave the keyboard.

Or click the scissors in the menu bar for a list of recent clippings with a search field to filter them.

SEE ALL OF IT

Open the window for your whole history: every clipping, the app it came from and when, and its full text. Search by content or by app. Fix a typo, or take a password out of a clipping without losing the rest. Close the window and Pastry is back to being a pair of scissors in the menu bar.

BUILT FOR PEOPLE WHO COPY ALL DAY

- Walk the history with the arrow keys, with j and k, or jump to either end with Home and End.
- Or turn off pasting altogether: choosing a clipping then only puts it on the clipboard, and you paste it yourself.
- Search your history as you type.
- Paste your whole history at once, oldest first, one clipping per line — or export it to a text file.
- Delete a clipping you did not want kept, without leaving the panel.
- Choose your own hotkey. It takes effect immediately.
- Keep up to 1000 clippings, and decide how many the menu shows.

QUIET BY DESIGN

Pastry has no network access. It sends nothing anywhere, has no account, no sync and no analytics. Your clipboard never leaves your Mac, and its contents never reach the system log.

Clippings that an application marks as concealed — password fields, mostly — are skipped and never stored.

Your history is kept in a directory only you can read, and survives a relaunch. Deleting something removes it from disk straight away rather than at some later moment.

OPEN SOURCE

Pastry is MIT licensed and the whole of it is readable, including the design decisions and the mistakes made along the way. It is a Swift rewrite of Flycut, which was based on Jumpcut.

REQUIREMENTS

macOS 26 or later. Pasting into other applications uses macOS Accessibility, which you grant once when Pastry first asks. Without it, choosing a clipping still puts it on your clipboard — you just press ⌘V yourself.
```

## Localizations

| Locale | Where its copy lives |
| --- | --- |
| English (U.S.) | this document |
| German | [metadata-de.md](metadata-de.md) |

Both are on the record as of 0.2.0. Screenshots are per-locale and are not
inherited, so German has its own four; `tools/screenshots/README.md` covers
taking them, and a German system language is not needed for it.

## URLs

| Field | Value |
| --- | --- |
| Marketing URL | `https://pastry.saltybytes.de/` |
| Support URL | `https://pastry.saltybytes.de/support/` |
| Privacy Policy URL | `https://pastry.saltybytes.de/privacy/` |

On the record since 2026-12-27, with 1.1.0; before that all three were on
`pastry.rvdh.de`. The old domain is still redirected to the new one by
[ralph/saltybytes-redirect](https://github.com/ralph/saltybytes-redirect),
an app on Fly.io: it keeps the path, because `/support/` and `/privacy/` are
what the record linked to, and it answers HTTPS, which DNS Made Easy's own
redirection cannot.
`.github/workflows/site.yml` builds `site/` and publishes it to GitHub Pages,
served over HTTPS at `pastry.saltybytes.de` — a DNS CNAME to `ralph.github.io`,
with the custom domain set on the repository itself, because an Actions deploy
does not read the artifact's `CNAME` file.

Apple accepted the URLs without reachability checks at this stage. Review will
not: a dead privacy policy URL fails it.

## App Privacy

Every answer is "No". Pastry collects nothing, so the privacy nutrition label
is **Data Not Collected** with no categories ticked.

**Declared and published.** Data usage `dd5e1b3f-e86a-4e74-8401-e0a3619b0c6f`,
one tuple, `DATA_NOT_COLLECTED`, no categories and no purposes.

It is not in the *public* API — which is why `asc validate` still reports
`privacy.publish_state.unverified` and will keep doing so; it cannot read the
publish state, so it tells you to go and look. That note is not a failure. The
web-session API does have it:

```bash
asc web privacy pull --app 6833662343 --pretty      # current state
asc web privacy plan --app 6833662343 --file d.json # diff before touching
asc web privacy apply --app 6833662343 --file d.json
asc web privacy publish --app 6833662343 --confirm
```

with `d.json` being the whole of it:

```json
{ "schemaVersion": 1, "dataUsages": [ { "dataProtections": ["DATA_NOT_COLLECTED"] } ] }
```

Two things worth knowing if this is ever redone. `pull` reports
`DATA_NOT_COLLECTED` before anything has been declared — that is a derived
default, not a saved answer, and only `plan` reveals the difference by showing
the create. And `apply` does not publish: publishing is a separate call, which
is the state review actually checks.

Worth being exact about the answer itself: the clipboard contents Pastry
stores are not "collected" in Apple's sense — collection means transmitted off
the device, and Pastry has no network code at all.

## Screenshots

Six, each 2880×1800 — one of the four sizes Apple accepts for Mac. They go to
screenshot set `ff679f21-71fa-4cfc-94f2-991fbaad49b6` (`APP_DESKTOP`). The ones
in [screenshots/](screenshots/) show 1.1.0 and went on the record with it on
2026-12-27. Shot 2 has not changed, and the English one is only on the record,
not in the folder. So never upload the English folder with `--replace`: that
deletes shot 2, and `asc screenshots download` returns a re-encoded copy, not
the original.

| Order | Shot | Headline |
| --- | --- | --- |
| 1 | the menu open under the scissors | Everything you copied, one click away. |
| 2 | the bezel mid-walk, 3 of 10 | Hold ⇧⌘V. Tap back. Let go. |
| 3 | the menu filtered by a search | Find it by typing. |
| 4 | Settings, General | Your history, your limits. |
| 5 | the window, a piece of code selected | See all of it. |
| 6 | the window, a password selected in the editor | Take the password out. Keep the rest. |

Under the headline, 5 says "Your whole history in a window: every clipping in
full, and the app it came from." and 6 says "Edit a clipping without losing it.
If the clipboard still has the old text, that changes too." The login in shot 6
is made up, and `example.com` is reserved for that.

Shots 1, 3 and 4 were retaken for 1.1.0: the menu has gained **All Clippings**
and **Open Pastry**, and the limit in Settings can be typed.

They are real captures of the app, not mock-ups.

How a reshoot is done is in
[tools/screenshots/README.md](../../tools/screenshots/README.md), with the
script that does the arithmetic. What is worth knowing here:

- **Nothing of the user's is in them.** Pastry is launched against a throwaway
  home with `CFFIXED_USER_HOME` and a demo history of ten clippings. `HOME`
  alone does **not** work: `FileManager.urls(for: .applicationSupportDirectory,
  …)` resolves the real home regardless.
- **A backdrop**, because `screencapture -l` renders a window's vibrancy as
  flat grey: it has to be a full-screen capture over something real, cropped
  afterwards.
- **2880×1800 is larger than the screen.** The capture is cropped to 2160×1350
  and scaled up by 4/3 — so the backdrop is squashed by 4/3 first, or the
  gradient comes out stretched and no longer matches the shots beside it.
- **A reshoot copies everything but the menu from the shot it replaces** — the
  gradient, the headline, the scissors in the menu bar. That is what keeps the
  four of them from drifting apart, and it is why no fonts are needed for the
  headline and the menu bar needs no cleaning up.
- **The bezel.** Opened by synthesising ⇧⌘V with the modifiers held down, and
  dismissed with Escape *before* releasing them — releasing would paste into
  whatever was frontmost.
- **Alpha.** `screencapture` output carries an alpha channel and App Store
  Connect rejects it outright, even when every pixel is opaque.
- **ImageOptim** last, before uploading: about 12% off these, losslessly.

The site's two images are the same captures at their own scale, cropped
tighter. `site/assets/shot-menu.webp` still shows the menu of 1.0.0, without the
rows 1.1.0 adds.

## TestFlight

Separate from the store listing, and easy to forget because nothing in the
submission flow asks for it.

| | |
| --- | --- |
| Group | `Internal Testers`, internal, with access to all builds |
| Test Information | en-US and de-DE, set 2026-12-01 |
| Feedback email | the same contact as App Review |

**Internal testing needs no approval from Apple.** Beta App Review applies to
external testers only, so a build is available to the internal group as soon
as it finishes processing. What it does need is Test Information: without it
the Feedback button in the TestFlight app has nowhere to send, and external
testing cannot start at all.

**What it came down to was accepting the invitation.** The tester sat at
`INVITED` with the app nowhere in TestFlight, although the group said
`hasAccessToAllBuilds: true`, the build said `internalBuildState:
IN_BETA_TESTING`, and the tester's address matched the account holder's
exactly. Resending from the App Store Connect website and accepting that mail
is what moved it: the record went `INVITED` to `INSTALLED` and the app
appeared.

Two other things were tried within the same minute, so the ordering is not
proof, but neither looks like the cause: `builds individual-testers add`,
which pins one build to one tester outside the group, and cycling group
membership with `testers remove-groups` then `add-groups`, which is the only
resend the API offers. `builds add-groups` is refused outright for an
internal group — "Builds cannot be assigned to this internal group" — because
App Store Connect adds them automatically.

So if TestFlight is empty, look at the tester's `state` first. Everything
else here was already correct while nothing worked.

Also checked and ruled out along the way, in case the next symptom differs:
the build's minimum macOS against the Mac's version (TestFlight files a build
that is too new under "Incompatible"), and export compliance, which leaves a
build unavailable for testing when unanswered.

## Compliance declarations, which the public API cannot see

A third thing that lives only on the App Store Connect website, after App
Privacy and alongside the `demoAccountRequired` trap below. `asc review
doctor` says so rather than checking it:

```bash
asc web apps declarations list --app 6833662343
```

That command sees two on this app, and neither is marked `required`:

| Requirement | What it is | State |
| --- | --- | --- |
| `DAC7` | EU tax reporting for sellers | `COLLECTED` |
| `MEDICAL_DEVICE` | whether the app is a regulated medical device | `COLLECTED`, declared false, for EEA, GBR and USA |

It does not see all of them. See the section below.

`MEDICAL_DEVICE` sat at `PENDING_COLLECTION` until it was answered an hour
before submission. Nothing said it would block, and it may well not have. But
an unanswered compliance form is the same shape of problem as a privacy label
that is declared and never published, and that one does block:

```bash
asc web apps medical-device set --app 6833662343 --declared false
```

## The declarations `asc` cannot see at all

On 19 November 2026 the resubmission of 0.1.1 was refused like this:

```
appStoreVersions with id '4b36da2c-...' is not in valid state.
Associated errors for /v1/appInfos/00bccea0-...:
  - Cannot submit version due to unfulfilled compliance requirement.
  - Cannot submit version due to unfulfilled compliance requirement.
```

Every check available from the command line said the app was clean:
`asc validate` reported zero blocking errors, App Privacy was published,
content rights were declared, the age rating had no missing responses, both
program agreements were active, and `asc web apps declarations list` reported
`DAC7` and `MEDICAL_DEVICE`, both `COLLECTED`. Re-running
`asc web apps medical-device set` answered `Changed: false` — there was
nothing to re-sign. Apple's 409 carries no requirement name, and `--api-debug`
adds nothing to it.

The answer was only on the website, under App Information -> App Store
Regulations and Permits, which had grown two rows that day:

| Requirement | Countries or regions | Updated |
| --- | --- | --- |
| Security assessment | China, mainland | 19 Nov 2026 |
| AI-generated or synthetic content | China, mainland | 19 Nov 2026 |

Two rows, two identical errors. The app is available in all 175 territories,
mainland China among them, so both applied. Answering them on the website
cleared the submission.

Two things worth keeping from this:

- `asc web apps declarations list` is not a complete list of the compliance
  requirements that can block a submission. It reported two rows while four
  existed. When a submission fails on `unfulfilled compliance requirement` and
  everything readable looks clean, the website is the only source of truth.
- The requirements appeared the same day, with no change on our side. The
  12 November submission went through because they did not exist yet. A
  submission that worked last week is not evidence that the account is in a
  submittable state today.

## Cancelling a rejected submission before resubmitting

With the compliance errors cleared, the resubmission failed again:

```
conflict review submission ffeaf8c8-... could not be safely reused:
review submission ffeaf8c8-... is in state "UNRESOLVED_ISSUES", not "READY_FOR_REVIEW"
```

A rejected version stays attached to the submission it was rejected on, and
that submission is not editable. It has to be cancelled before the version can
join a new one:

```bash
asc submit cancel --id ffeaf8c8-db9e-419d-8dc5-e170654ed04c --confirm
asc review submit --app 6833662343 --version 0.1.1 --platform MAC_OS --latest --confirm
```

Cancelling costs less than it sounds like. The demo video stays, because it is
attached to the review detail rather than to the submission; so do the review
notes, the build, and the rejection in the version history. What ends is the
Resolution Center thread for that submission — a reviewer can no longer pick
up the reply and answer it.

## Review notes

On the record: review detail `cf439c93-b18f-4052-81ce-a6439eb1d58a`, with the
contact name, email and phone, and the notes from
`docs/appstore/review-notes.txt` — which is where they live, so the document
and the record cannot drift apart. Apple takes at most 4,000 characters there,
and the notes are close to it.

**`demoAccountRequired` comes back `true`.** `asc review details-create`
documents the flag as defaulting to false, and the created record said
otherwise. Left alone it tells App Review to expect sign-in credentials for an
app whose own notes say there is nothing to sign in to, and no credentials are
attached. Check it after creating, and turn it off:

```bash
asc review details-update --id REVIEW_DETAIL_ID --demo-account-required=false
```

To recreate this from nothing:

```bash
asc review details-create --version-id 4b36da2c-8b65-4331-92db-22165befc675 \
  --contact-first-name Ralph --contact-last-name "von der Heyden" \
  --contact-email YOUR@email --contact-phone "+49..." \
  --notes "$(cat docs/appstore/review-notes.txt)"
```

The phone has to carry a `+` and a country code, and `details-create` fails on
an existing record — pass `--if-exists update` to change one.

## What's New

**It still cannot be set, and that is still correct.** Apple returns
`Attribute 'whatsNew' cannot be edited at this time`. The field exists to tell
people what changed since the version they already have, and this app has
never been released — 0.1.2 was withdrawn from review and became 0.2.0, so
0.2.0 is the first release, not an update. The guess that the *next* version
would unlock the field was wrong for the same reason: what unlocks it is a
release, not a version number.

The copy is written and waiting for the version after this one. English:

```
A new icon: a Danish pastry shaped like a clipboard, with a pair of scissors on the icing.

Merge All is gone. It joined your whole history into one clipping. It came over from Flycut rather than being wanted, and went unused.

The number keys are gone from the bezel too. They jumped to one of the first ten clippings, but you hold the hotkey's modifiers while you walk the bezel — so tapping 3, 4 or 5 asked macOS for a screenshot instead. The arrows, j and k, Home, End and the page keys reach every clipping.

Two ways a clipping could go missing are fixed. Anything you copied in the moment before Pastry wrote to the clipboard was lost instead of kept. And pasting the oldest clipping from a full history dropped it from the list instead of moving it to the top.
```

German is in [metadata-de.md](metadata-de.md). The version is `0.2.0`, cut in
`CHANGELOG.md`.

## What `asc validate` still reports

**No blocking errors**, down from thirty.

| Check | Severity | Standing |
| --- | --- | --- |
| `metadata.required.whats_new` | warning | Cannot be cleared on a first release. See above. |
| `custom_product_pages.keywords.unverified` | info | iOS-only check, skipped on macOS. |
| `privacy.publish_state.unverified` | info | The public API cannot read the publish state. It is published. |

The build is `12.1`, uploaded on 2026-11-12 from tag `v0.1.1` and processed to
`VALID`. Attaching it took renaming this record from `0.1.0` first: a build
belongs to the train named by its own `CFBundleShortVersionString`, and a
record can only take a build from its own train. Build numbers come from the
workflow as `GITHUB_RUN_NUMBER.GITHUB_RUN_ATTEMPT`, and Apple refuses any
upload whose number it has already seen.

### Release type

`AFTER_APPROVAL`: the version goes live on the store by itself the moment
review passes, with no second button to press. This document said "Manual"
for a while, which was never true of the record — the record is what counts,
and automatic is the intended behaviour.

To change it, if a later version wants a chosen launch moment:

```bash
asc versions update --version-id 4b36da2c-8b65-4331-92db-22165befc675 \
  --release-type MANUAL
```

Screenshots and App Privacy are done. The `privacy.publish_state.unverified`
line `asc validate` prints alongside these is an info note about the public
API's blind spot, not an outstanding task.

## For 1.2.0, not on the record yet

A paragraph for the description, before QUIET BY DESIGN:

```
IN THE TERMINAL AND IN SHORTCUTS

The command pastry finds and prints what you copied, for you and for assistants such as Claude. It never changes your history, and it is off until you turn it on in Settings › Command Line Tool. In the Shortcuts app, Pastry finds clippings by text, app or date, and deletes them.
```

The German one is in [metadata-de.md](metadata-de.md). The review notes need
two sentences: where the switch for the command is, and that installing the
command uses the user-selected folder, so the entitlement now has a second
use.
