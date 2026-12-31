# App Store metadata — German (de-DE)

The German half of the store listing. `metadata.md` holds the record as a
whole and the English (U.S.) copy; this holds every field that App Store
Connect localizes, and the reasoning behind the wording.

On the record since 0.2.0, and as it stands here since 1.1.0.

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
| Accessibility | **Bedienungshilfen** — Apple's own term, and the one row *not* taken from the catalog: the app never names the permission in any language |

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
einfügen,kopieren,zwischenspeicher,textbaustein,menüleiste,tastaturkürzel,tastatur,text,schnipsel
```

97 characters. German needs a different list, not a translation of the English
one:

- **`zwischenablage`** is in the name, so Apple indexes it already — the same
  reason the English list leaves out `clipboard`. `zwischenspeicher` is the
  near-synonym that is *not* in the name, and is what people actually type.
- **`verlauf`** is in the subtitle, so it is left out for the same reason.
- **`textbaustein`** is the established German term for a snippet and
  `schnipsel` the colloquial one. Both are here; people type either.
- **`tastaturkürzel`**, not the shorter `tastenkürzel`, because that is the
  word the app uses. Four characters to keep the listing and the interface
  saying the same thing.
- **No equivalent of the English `productivity`.** `produktivität` costs 14
  characters and would not earn them: the app is in the Productivity
  category, which Apple indexes on its own, and bare `produktiv` does not
  match `Produktivität` — Apple does not stem across that pair.
- **Umlauts count as one character** — `einfügen` is 8, not 9.
- No `Flycut` or `Jumpcut`, for the reason given in `metadata.md`: naming a
  competitor or predecessor risks App Store Review 2.3.7.

## Promotional text (170)

```
Pastry merkt sich, was du kopierst. Umschalt-Befehl-V halten, durch den Verlauf blättern, loslassen zum Einfügen. Keine Synchronisierung, keine Analysedaten.
```

157 characters. Not **merkt sich alles**, which an earlier draft said: it is
not true — concealed clippings are skipped, nothing is captured while the
displays sleep, and the history is capped — and the description two fields
later says so itself. The English does not claim it either.

The closing clause matches the description's wording rather than reaching for
"Keine Cloud, keine Telemetrie": the same promise, said the same way in both
places people see side by side. **The modifier symbols are spelled out here on purpose.**
Apple rejects `⇧` and `⌘` in this field with `An attribute value has invalid
characters`, which the English copy ran into first. German spells them
`Umschalt` and `Befehl`, which is what macOS itself calls them. The
description field accepts the symbols, and uses them.

## Description (4000)

```
Pastry merkt sich, was du kopierst. So fügst du etwas von vor fünf Minuten wieder ein, ohne es noch einmal suchen zu müssen.

Pastry sitzt in der Menüleiste und steht dir nicht im Weg.

ZWEI WEGE ZURÜCK

Halte ⇧⌘V und tippe V, um in einer Übersicht auf dem Bildschirm durch deinen Verlauf zu blättern. Lass die Sondertasten los, und der Eintrag, bei dem du stehen geblieben bist, wird dort eingefügt, wo du gerade geschrieben hast. Ein Griff, und deine Hände bleiben auf der Tastatur.

Oder klicke auf die Schere in der Menüleiste: eine Liste der letzten Einträge mit einem Suchfeld zum Filtern.

ALLES AUF EINEN BLICK

Öffne das Fenster und sieh deinen ganzen Verlauf: jeden Eintrag, aus welcher App er kommt, von wann er ist und seinen vollständigen Text. Suche nach Inhalt oder App. Verbessere einen Tippfehler, oder nimm ein Passwort heraus, ohne den Rest zu verlieren. Schließt du das Fenster, ist Pastry wieder nur eine Schere in der Menüleiste.

FÜR MENSCHEN, DIE DEN GANZEN TAG KOPIEREN

- Blättere mit den Pfeiltasten, mit j und k, oder springe mit Pos1 und Ende an den Anfang oder das Ende.
- Oder schalte das Einfügen ganz ab: Ein gewählter Eintrag landet dann nur in der Zwischenablage, und du fügst ihn selbst ein.
- Durchsuche deinen Verlauf, während du tippst.
- Füge deinen ganzen Verlauf auf einmal ein, den ältesten Eintrag zuerst, einen pro Zeile — oder exportiere ihn in eine Textdatei.
- Lösche einen Eintrag, den du nicht behalten wolltest, ohne die Übersicht zu verlassen.
- Wähle dein eigenes Tastaturkürzel. Es gilt sofort.
- Behalte bis zu 1000 Einträge, und entscheide, wie viele das Menü zeigt.

LEISE MIT ABSICHT

Pastry hat keinen Netzwerkzugriff. Es schickt nichts nach draußen, hat kein Konto, keine Synchronisierung und keine Analysedaten. Deine Zwischenablage verlässt deinen Mac nicht, und ihr Inhalt landet nie im Systemprotokoll.

Einträge, die eine App als vertraulich kennzeichnet — meist Passwortfelder —, werden übersprungen und nie gespeichert.

Dein Verlauf liegt in einem Ordner, den nur du lesen kannst, und ist nach dem nächsten Start von Pastry wieder da. Was du löschst, verschwindet sofort von der Festplatte und nicht erst irgendwann später.

OPEN SOURCE

Pastry ist MIT-lizenziert und vollständig lesbar — samt den Entscheidungen hinter dem Entwurf und den Fehlern, die auf dem Weg gemacht wurden. Es ist Flycut, neu in Swift geschrieben; Flycut selbst baute auf Jumpcut auf.

VORAUSSETZUNGEN

macOS 26 oder neuer. Zum Einfügen in andere Apps nutzt Pastry die Bedienungshilfen von macOS. Den Zugriff erlaubst du einmal, wenn Pastry zum ersten Mal danach fragt. Ohne ihn landet der Eintrag, den du wählst, trotzdem in der Zwischenablage — du drückst dann selbst ⌘V.
```

Deliberately not a sentence-for-sentence translation. The differences worth
knowing about:

- "It is one gesture, and your hands never leave the keyboard" became "Ein
  Griff, und deine Hände bleiben auf der Tastatur". An earlier draft had "Eine
  Handbewegung", which cancels itself out: one hand movement, and your hands
  stay put.
- "Quiet by design" is "LEISE MIT ABSICHT". "VON ANFANG AN" would turn
  deliberateness into chronology.
- "a Swift rewrite of Flycut" is "Flycut, neu in Swift geschrieben".
  "Neuentwicklung" is the corporate word and reads like a press release.
- **"walk back through your history" is just "durch deinen Verlauf
  blättern"**, without the "back". `zurückblättern` would be more faithful —
  but the app's own `settings.hotkeys.hint.footer` has exactly the same gap,
  and making the listing more precise than the interface is the drift this
  whole document exists to avoid. Change both or neither. The heading
  "ZWEI WEGE ZURÜCK" carries the direction in the meantime.
- "Merge All" is absent from both, because it is absent from the app.

## What's New (4000)

For the version that drops Merge All. English is in `metadata.md`.

```
Ein neues Symbol: ein Plunder in Form eines Klemmbretts, mit einer Schere auf der Glasur.

„Alle zusammenführen“ ist weg. Es fügte den ganzen Verlauf zu einem Eintrag zusammen, kam aus Flycut, ohne dass es jemand wollte, und wurde nicht benutzt.

Auch die Zifferntasten sind aus der Übersicht verschwunden. Sie sprangen zu einem der ersten zehn Einträge — aber beim Durchblättern hältst du die Sondertasten des Tastaturkürzels gedrückt, und so fragte eine 3, 4 oder 5 macOS nach einem Bildschirmfoto. Die Pfeiltasten, j und k, Pos1, Ende und die Bild-Tasten erreichen jeden Eintrag.

Zwei Fehler, durch die ein Eintrag verloren gehen konnte, sind behoben. Was du kopiert hast, kurz bevor Pastry selbst in die Zwischenablage geschrieben hat, ging bisher verloren, statt behalten zu werden. Und wenn du bei vollem Verlauf den ältesten Eintrag eingefügt hast, verschwand er aus der Liste, statt nach oben zu wandern.
```

The German quotation marks are „…“, not "…". The removed menu item was called
"Alle zusammenführen" in the app, so that is what it is called here.

Not "Zwei Wege … sind behoben", which an earlier draft had: a *Weg* is not
something one fixes, only the fault is. English carries "two ways a clipping
could go missing are fixed"; German does not.

## URLs

| Field | Value |
| --- | --- |
| Marketing URL | `https://pastry.saltybytes.de/` |
| Support URL | `https://pastry.saltybytes.de/support/` |
| Privacy Policy URL | `https://pastry.saltybytes.de/privacy/` |

The same three as English, because **the site is English-only**. Apple accepts
that — a support page in another language is not a rejection reason — but a
German listing pointing at English pages is a visible seam. Translating
the support and privacy pages is the obvious follow-up and is not a
blocker for submitting.

## What a second locale needs beyond text

- **Screenshots are per-localization.** A new localization does not inherit
  the English ones, so German needs its own six. They do *not* need a German
  system language: `-AppleLanguages '(de)'` on the demo instance is enough,
  because every surface in the shots is drawn by Pastry itself and the menu
  bar strip is replaced anyway. `tools/screenshots/README.md` has the rest.

## Screenshot headlines

The English set carries its headline in the picture, so the German set needs
its own — same voice, the app's own words, `du` throughout. `tools/screenshots`
has what they are set in; these are the strings.

| # | Shot | Headline | Subtitle |
| --- | --- | --- | --- |
| 1 | the menu open under the scissors | `Alles Kopierte,` / `einen Klick entfernt.` | `Die Schere in der Menüleiste hält deine letzten Einträge bereit, mit einem Suchfeld zum Filtern. Ein Klick fügt ein.` |
| 2 | the bezel mid-walk, 3 of 10 | `⇧⌘V halten. Zurücktippen. Loslassen.` | — |
| 3 | the menu filtered by a search | `Tippen und finden.` | `Die Suche filtert die Liste beim Tippen. Sie durchsucht den ganzen Eintrag, nicht nur den Teil, den eine Zeile zeigt.` |
| 4 | Settings, General | `Dein Verlauf, deine Grenzen.` | — |
| 5 | the window, a piece of code selected | `Alles auf einen Blick.` | `Dein ganzer Verlauf in einem Fenster: jeder Eintrag in voller Länge und die App, aus der er kommt.` |
| 6 | the window, a password selected in the editor | `Passwort raus. Der Rest bleibt.` | `Bearbeite einen Eintrag, ohne ihn zu verlieren. Steht der alte Text noch in der Zwischenablage, ändert er sich auch dort.` |

"Einträge" rather than "Clips", "Verlauf" rather than "Historie", and the
bezel is not named in shot 2 — the English headline does not name it either,
it describes the gesture.

## The demo history, in German

The English shots are taken of ten invented clippings. The German ones need
their own, not a translation: shot 3 types a query into the search field, and
what makes that shot work is that it leaves about half the list standing.
`tools/screenshots/compose.py` holds both sets.
- **The review notes are not localized** and stay in English: they are read by
  App Review, not by users. They did claim the app is English-only, which was
  true when written and is not now; `review-notes.txt` says so correctly.
- **The age rating, categories, price and privacy answers are app-level**, not
  per-locale, so nothing there changes.

## For 1.2.0, not on the record yet

A paragraph for the description, before the one on privacy:

```
IM TERMINAL UND IN KURZBEFEHLE

Der Befehl pastry findet und zeigt, was du kopiert hast, für dich und für Assistenten wie Claude. Deinen Verlauf ändert er nie, und er ist aus, bis du ihn unter Einstellungen › Kommandozeilentool einschaltest. In der App Kurzbefehle findet Pastry Einträge nach Text, App oder Datum und löscht sie.
```
