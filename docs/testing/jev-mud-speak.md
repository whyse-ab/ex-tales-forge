# Tester brief: Jev and MUD-speak lines

For Gentry on playtest. Type lines as a MUD player does. Report each line
that Jev reads wrong. Each miss becomes a row of the eval set
(`test/fixtures/intent_eval/mud_speak/`), so every later change is checked
against it.

## Shapes to try (2–3 lines each)

- Plain speech: `Good evening, mam`, `Hello`, `Is there a room free?`
- Quote speech: `'evening`, `"Hello there"`, `'Is the stew hot?`
- Directed speech: `Brenna: any bread?`, `Brenna, any bread?`, `` `Brenna hi ``
- Emote: `:nods`, `:grins at Brenna`, `:shrugs`
- Bare reaction: `nods`, `hmm`, `ok`, `?`
- Greeting and goodbye: `hello`, `bye`, `waves`
- Third-person action: `takes the loaf`, `goes to the market square`
- Bare command: `give 2 rations to brenna`, `buy ale`, `look`
- Typo: `helo`, `gvie 2 rations to brenna`, `by ale`

## Scenes and NPCs

- Valley Inn with Brenna alone.
- Valley Inn with Brenna and other people (Rusk, Cobb, or a drover).
- Market Square with Osric.
- A scene with an open offer: ask Brenna for ale, then answer `ok`, `yes`,
  `no thanks`.

## What is a miss

- A wrong command (`/buy` when you only spoke).
- Wrong arguments (the wrong person or the wrong item).
- None (only narration) when a command fits.
- An error toast.

A gesture (`:nods`, `waves`) gives no command until `/emote` exists. That is
not a miss.

## How to report

Post each miss as a comment on issue
[#975 "Jev misses from playtest"](https://github.com/whyse-ab/ex-tales-forge/issues/975).
Write it in the eval-row format, so it is copy-paste:

```json
{"id": "ms-<shape><nn>", "source": "playtest", "subsource": "mud_speak", "category": "<shape>", "split": "mud_speak", "context": {"location_id": "valley_inn", "present_npcs": [{"id": "innkeep", "name": "Brenna Holt", "role": "innkeep"}], "inventory": [], "coins": {}, "recent_turns": [], "last_narration": "<the text before your line>"}, "text": "<your line>", "gold": {"command": "<the command you expected, or none>"}, "note": "<date>. Got: <what happened>.", "labeller": "gentry", "reviewed": false}
```
