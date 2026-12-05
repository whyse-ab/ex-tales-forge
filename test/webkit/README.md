# WebKit check of the creation page

A real WebKit (Playwright) run of `/new/tin_valley` on a phone (iPhone 13
descriptor at 390x844) and a laptop (1280x800), against a local server with a
scripted GM. No model, no network, no Jev key. It is not part of `mix test`.
CI runs it as the **WebKit** job (`.github/workflows/ci.yml`, not a required
check) and uploads the screenshots as the `webkit-shots` artifact. Still run
it by hand when the creation page's layout or socket handling changes, and
put the screenshots in the PR.

## Run

```sh
# 1. The server, on a throwaway test database (never the dev database).
export MIX_ENV=test MIX_TEST_PARTITION=webkit1
mix ecto.create && mix ecto.migrate && mix assets.build
WEBKIT_GM_DELAY_MS=1500 mix run --no-start test/webkit/serve.exs 4791 /tmp/webkit-cookie

# 2. The check (Python Playwright with WebKit installed).
python3 test/webkit/creation_check.py http://localhost:4791 /tmp/webkit-cookie shots after --strict
```

`serve.exs` starts the endpoint on 127.0.0.1 with a normal pool, the scripted
GM (`TalesForge.Webkit.ScriptedGm`) and a signed-in session for the test team
member `tf-tester`. The check prints a JSON report and saves screenshots as
`<shots>/<prefix>-<step>.png`; `--strict` exits 1 when a check fails.

## What it checks

- `elementFromPoint` at the centre of Write, Begin and the line box hits that
  control (nothing covers it), and no two controls in the dock overlap. Begin
  is absent until a name, sex, people, calling and past are set.
- The room is dark (`rgb(12, 15, 20)`) whatever the browser prefers, and the
  line box is at least 16px (no iOS zoom on focus).
- The latest GM line is shown once; one scroller.
- Keyboard open: the viewport shrinks to 390x508 and a fake `visualViewport`
  reports a 336px keyboard. The dock's bottom edge must meet the viewport
  (`foot_bottom` within 2px of `viewport_h`), including once Begin is showing.
  Playwright cannot open the iOS soft keyboard, so a live check on an iPhone
  stays the final proof.
- Disconnect (`liveSocket.disconnect()`): "Reconnecting…", the foot inert,
  the typed words kept; after `connect()` the words are still there.
- A line sent while the GM thinks waits and is answered; a line pending when
  the socket drops survives the reconnect and is answered.
- Sheet PR 1: every OCEAN trait and stat is one slider: a 44px thumb with the
  number, a 44px − and +, `role=slider` with a value text naming the pole, one
  static hint, the points left; ArrowRight/ArrowLeft and a mouse drag of the
  thumb make the same steps (a drag stops at the points left).
- Slice 6, now raise/lower: a stat lowered and another raised while the GM
  thinks is live and kept after the answer;
  after STR is maxed, a line with "strong" (the scripted GM leans STR strong)
  parks the steps that no longer fit. The parked row shows its reason and a
  44px Discard, with no sideways scroll, on the phone (also with the keyboard
  open) and the laptop.
- Slice 7: a second window renames the character, then a rival
  (`TalesForge.RivalWriter`, switched on by the file `<cookie-file>.rival`)
  keeps saving the draft, so the page's line cannot be written even after it
  is made again twice. The typed words stay in the line box, the toast says
  "Not saved: this draft changed in another window … Your words are back in
  the box.", the page shows the other window's name, and the GM is not asked.
  With the rival gone, Write sends the same words and they land. Phone and
  laptop (`<prefix>-phone-unsaved.png`, `<prefix>-laptop-unsaved.png`).

- Reskin PR 1, the pickers: no pill chips; people are 5 words and the calling
  and past 7 and 15 ruled rows (Tin Valley), each at least 44px, with no
  sideways scroll. ArrowRight moves the focus to the next word and Enter picks
  it; a row picked with End and Enter folds the list and the focus stays on
  the folded row. "change" opens it again; picking Miner over the earlier past
  shows the earlier one struck through until the GM's next line
  (`<prefix>-<phone|laptop>-picks.png`, `-picked.png`, `-struck.png`).

- Slice 7c: the first click of Begin fills the blank text parts. The scripted
  fill (`TalesForge.Webkit.ScriptedFill`, delay `WEBKIT_FILL_DELAY_MS`, default
  1500) lets the check see the busy, disabled Begin button, "Writing the
  rest…" (`<prefix>-<phone|laptop>-fill-busy.png`), then the look and story
  shown as "GM's suggestion" with the note
  (`<prefix>-<phone|laptop>-fill-parts.png`). While `<cookie-file>.fillfail`
  exists the fill fails with a 503: the blanks stay "Not yet set", the note
  says the page shows the defaults (`<prefix>-<phone|laptop>-fill-failed.png`),
  and the next click begins the tale.

- Sex: the line "I am Kit Vale, a human thief, once a miner." names no sex, so
  there is no Begin and the checklist at the end of the page links to "a sex".
  The Male and Female words are at least 44px, with no sideways scroll
  (`<prefix>-<phone|laptop>-sex-needed.png`). Tapping Male sets the part, the
  heading reads "How Kit Vale carries himself", Begin appears in the dock and
  the checklist says "Nothing more is needed." (`<prefix>-<phone|laptop>-sex-set.png`).
  On the phone the 390x508 keyboard probe runs again with Begin in the dock
  (`<prefix>-phone-keyboard-ready.png`).

- Sheet PR 2, inline edit: the first line is a quote with no "In your words"
  label; no part has a "your words" or "your change" stamp. After the fill the
  look is the GM's, with a quiet mark (small, italic, muted, the control's
  description) (`<prefix>-<phone|laptop>-edit-gm-look.png`). A tap on the value
  row (44px, with a pencil) opens the field, focused, at least 16px, with a 44px
  cross and no Save, Cancel or Change button (`-edit-look-open.png`,
  `-edit-name-open.png`). A blur with no change keeps the GM's value. Escape and
  the cross restore the saved value (the cross sets a flag on pointerdown so the
  blur it causes does not save), Enter and a blur with a change save, and the
  value becomes the player's with no mark (`-edit-name-saved.png`,
  `-edit-look-saved.png`). The focus returns to the value. On the phone, with
  the 390x508 keyboard probe and the story field open, the dock's bottom edge
  meets the viewport (`foot_bottom` within 2px of `viewport_h`) and the field is
  not under the dock (`phone-edit-keyboard.png`).

## WebKit on a box without root

`playwright install webkit` may need system libraries the box lacks
(libevent, libavif, libwoff2, libyuv, libgav1, libhidapi…). Fetch the .debs
with `apt-get download`, unpack with `dpkg -x` and copy the `.so` files next
to the WebKit bundle's `minibrowser-wpe/lib`.
