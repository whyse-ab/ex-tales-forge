# 0103, Begin the tale is instant: no fill on Begin

- **Date:** 2026-12-21
- **Decision:** One click on "Begin the tale" opens /play at once. We remove the model fill of the blank look, bearing and story on Begin (`FillOnBegin` and `Creation.Fill`). A blank part gets the Elixir default. There is no feature flag and no fallback.
- **Why:** The fill made the player wait about 25 seconds before the tale began, and the first click did not begin the tale. A fast, steady start is more important than generated text for the optional parts. The player can still write these parts, or ask the GM for them in the talk.
- **Alternatives rejected:** A shorter timeout, or a fill in the background after /play opens. Both keep code that gives little value.
- **Link to issue/PR:** https://github.com/whyse-ab/ex-tales-forge/issues/1143
