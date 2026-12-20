# 0087, The prologue shows one beat at a time, steps in the browser and renders safe inline Markdown

- **Date:** 2026-12-20, Fredrik, issue 1113
- **Status:** accepted (Fredrik 2026-12-20)
- **Decision:**
  - The creation prologue shows one beat (one paragraph) at a time, as a card. A small "1 / N" mark shows the place. The illuminated initial is on beat 1 only. "Skip" goes to character creation at once.
  - The `PrologueInk` hook steps through the beats in the browser. A first tap finishes the ink. The next tap, or "Next", shows the next beat. On the last beat, "Turn the page" sends `turn_page` to the server.
  - Each sentence has a steady reading pace (about 190 words a minute, 0.9 s to 2.5 s for each sentence) and a 0.75 s fade.
  - Elixir renders inline `**bold**` as `<strong>` and `*italic*` as `<em>`. It escapes all text first. A lone marker is removed.
- **Why:** One scrolling page with a 4 s total reveal was too fast for a long prologue. Small cards at reading speed are easier to read on a phone. Steps in the browser need no server round trip. Escaping first keeps the text safe.
- **Alternatives rejected:**
  - Keep one scrolling page.
  - Step the beats with LiveView events.
  - Use a full Markdown library for the prologue (it also gives headings, lists and links).
- **Link to issue/PR:** #1113
