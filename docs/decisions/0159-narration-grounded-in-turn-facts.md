# 0159, Narration grounded in the facts of the turn

- **Date:** 2026-12-30
- **Decision:** The CharacterVoice prompt lists the Chronicle facts of the turn in "What happened this turn". On a turn with only speech, NarrationGuard replaces any character reply that tells of coins or items that moved, or of items that a person ate or drank. The server uses its existing fallback line and keeps the `turn.narration_replaced` event. This extends decision 0102 to every character.
- **Why:** The prompt shows the character the recorded facts before the reply. The pure guard stops the remaining replies that tell of other changes. The game needs one LLM call only.
- **Alternatives rejected:** A second LLM call to check the reply. A feature flag or a second guard path.
- **Link to issue/PR:** [Issue #1364](https://github.com/whyse-ab/ex-tales-forge/issues/1364)
