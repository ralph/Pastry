# App Store metadata — German (de-DE)

The German half of the store listing. `metadata.md` holds the record as a
whole and the English (U.S.) copy; this holds every field that App Store
Connect localizes, and the reasoning behind the wording.

Not on the record yet. Pastry 0.1.2 is localized in the app but English-only
on the store, which is one of the things the next submission fixes.

## Where the wording comes from

The app already speaks German, so the store copy is not translated freely —
it uses the words the app itself uses, taken from
`Pastry/Localizable.xcstrings`:

| English | German, as the app says it |
| --- | --- |
| clipping | **Eintrag** / **Einträge**, never "Clip" |
| history | **Verlauf** |
| hotkey | **Tastaturkürzel** |
| the bezel | **Übersicht** (`settings.hotkeys.recorder.label` is "Übersicht aufrufen") |
| modifiers | **Sondertasten** |
| to paste | **einfügen** |
| Accessibility | **Bedienungshilfen**, which is Apple's own term |

**The app addresses the user as `du`, not `Sie`** — see
`settings.hotkeys.hint.footer` ("Halte die Sondertasten gedrückt…") and
`settings.hotkeys.unavailable.footer` ("Probiere eine andere."). The store copy
does the same. A listing that switches to `Sie` would read as though it were
describing a different app.

## Identity

| Field | Value | Length |
| --- | --- | --- |
| Name (30) | `Pastry: Zwischenablage` | 22 |
| Subtitle (30) | `Verlauf, sofort zur Hand` | 24 |

The English name is `Pastry: Clipboard Manager`, and it is long because
`Pastry`, `Pastry Clipboard` and `Pastry Clipboard Manager` are all reserved
by other accounts — see `metadata.md`. **A localized name is a separate
uniqueness check**, so this one can be refused the same way and nobody can
tell in advance. If
`ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE.DIFFERENT_ACCOUNT` comes back, the
next candidates in order are:

```
Pastry: Zwischenablage            ← chosen
Pastry: Ablage mit Verlauf
Pastry: Verlauf zum Einfügen
```

The subtitle mirrors the English `Clipboard history, instantly` rather than
repeating the name.

## Keywords (100 characters)

```
einfügen,kopieren,zwischenspeicher,textbaustein,menüleiste,tastenkürzel,tastatur,produktiv,text
```

95 characters. German needs a different list, not a translation of the English
one:

- **`zwischenablage`** is in the name, so Apple indexes it already — the same
  reason the English list leaves out `clipboard`. `zwischenspeicher` is the
  near-synonym that is *not* in the name, and is what people actually type.
- **`verlauf`** is in the subtitle, so it is left out for the same reason.
- **`textbaustein`** is the established German term for a snippet. `schnipsel`
  is the colloquial one and was dropped for length; it is the first thing to
  add back if a character budget appears.
- **`umlauts count as one character`** — `einfügen` is 8, not 9.
- No `Flycut` or `Jumpcut`, for the reason given in `metadata.md`: naming a
  competitor or predecessor risks App Store Review 2.3.7.

## Promotional text (170)

```
Pastry merkt sich alles, was du kopierst. Umschalt-Befehl-V halten, durch den Verlauf blättern, loslassen zum Einfügen. Keine Cloud, keine Telemetrie, kein Konto.
```

162 characters. **The modifier symbols are spelled out here on purpose.**
Apple rejects `⇧` and `⌘` in this field with `An attribute value has invalid
characters`, which the English copy ran into first. German spells them
`Umschalt` and `Befehl`, which is what macOS itself calls them. The
description field accepts the symbols, and uses them.

## Description (4000)

```
Pastry merkt sich, was du kopierst. So fügst du etwas von vor fünf Minuten wieder ein, ohne es noch einmal suchen zu müssen.

Es lebt in der Menüleiste. Sonst steht es dir nirgends im Weg.

ZWEI WEGE ZURÜCK

Halte ⇧⌘V und tippe V, um in einer Übersicht auf dem Bildschirm durch deinen Verlauf zu blättern. Lass die Sondertasten los, und der Eintrag, bei dem du stehen geblieben bist, wird dort eingefügt, wo du gerade geschrieben hast. Eine Handbewegung, und deine Hände bleiben auf der Tastatur.

Oder klicke auf die Schere in der Menüleiste: eine Liste der letzten Einträge, mit einem Suchfeld zum Filtern.

FÜR MENSCHEN, DIE DEN GANZEN TAG KOPIEREN

- Blättere mit den Pfeiltasten, mit j und k, oder springe mit den Zifferntasten direkt an eine Position.
- Durchsuche deinen Verlauf, während du tippst.
- Lösche einen Eintrag, den du nicht behalten wolltest, ohne die Übersicht zu verlassen.
- Wähle dein eigenes Tastaturkürzel. Es gilt sofort.
- Entscheide, wie viele Einträge behalten und wie viele angezeigt werden.

LEISE VON ANFANG AN

Pastry hat keinen Netzwerkzugriff. Es sendet nichts irgendwohin, hat kein Konto, keine Synchronisierung und keine Analyse. Deine Zwischenablage verlässt deinen Mac nicht, und ihr Inhalt landet nie im Systemprotokoll.

Einträge, die eine App als vertraulich kennzeichnet — meist Passwortfelder —, werden übersprungen und nie gespeichert.

Dein Verlauf liegt in einem Ordner, den nur du lesen kannst, und übersteht einen Neustart. Was du löschst, verschwindet sofort von der Festplatte und nicht erst irgendwann später.

OPEN SOURCE

Pastry ist MIT-lizenziert und vollständig lesbar — samt der Entscheidungen hinter dem Entwurf und der Fehler, die auf dem Weg gemacht wurden. Es ist eine Neuentwicklung von Flycut in Swift, das auf Jumpcut aufbaute.

VORAUSSETZUNGEN

macOS 26 oder neuer. Zum Einfügen in andere Apps nutzt Pastry die Bedienungshilfen von macOS, die du einmal erlaubst, wenn Pastry zum ersten Mal danach fragt. Ohne sie landet ein gewählter Eintrag trotzdem in der Zwischenablage — du drückst dann selbst ⌘V.
```

Deliberately not a sentence-for-sentence translation. Two differences worth
knowing about:

- The English says "It is one gesture, and your hands never leave the
  keyboard". German has no comfortable equivalent of that use of "gesture", so
  it reads "Eine Handbewegung, und deine Hände bleiben auf der Tastatur".
- "Merge All" is absent from both, because it is absent from the app.

## What's New (4000)

For the version that drops Merge All. English is in `metadata.md`.

```
„Alle zusammenführen“ ist weg. Es fügte den ganzen Verlauf zu einem Eintrag zusammen, kam aus Flycut, ohne dass es jemand wollte, und wurde nicht benutzt.

Zwei Wege, auf denen ein Eintrag verloren gehen konnte, sind behoben. Was du kurz vor einem Einfügen kopiert hast, ging bisher verloren, statt behalten zu werden. Und wenn du bei vollem Verlauf den ältesten Eintrag eingefügt hast, verschwand er aus der Liste, statt nach oben zu wandern.
```

The German quotation marks are „…“, not "…". The removed menu item was called
"Alle zusammenführen" in the app, so that is what it is called here.

## URLs

| Field | Value |
| --- | --- |
| Marketing URL | `https://pastry.rvdh.de/` |
| Support URL | `https://pastry.rvdh.de/support/` |
| Privacy Policy URL | `https://pastry.rvdh.de/privacy/` |

The same three as English, because **the site is English-only**. Apple accepts
that — a support page in another language is not a rejection reason — but a
German listing pointing at English pages is a visible seam. Translating
`site/support/` and `site/privacy/` is the obvious follow-up and is not a
blocker for submitting.

## What a second locale needs beyond text

- **Screenshots are per-localization.** A new localization does not inherit
  the English ones, and German screenshots should show the German interface —
  which means running the app under a German system language, as
  `metadata.md` describes for the English set. The existing shots also still
  show the removed Merge All row, so both sets have to be recaptured anyway.
- **The review notes are not localized** and stay in English: they are read by
  App Review, not by users. They did claim the app is English-only, which was
  true when written and is not now; `review-notes.txt` says so correctly.
- **The age rating, categories, price and privacy answers are app-level**, not
  per-locale, so nothing there changes.
