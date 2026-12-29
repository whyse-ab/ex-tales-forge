# Live Brenna channel and 3D serving

- **Date:** 2026-12-29
- **Decision:** Serve the 3D Valley Inn client from the Tales Forge site at `/3d/inn/`. The Docker build downloads a pinned `tales-forge-3d-web.tar.gz` release from `whyse-ab/tales-forge-3d` when `TALES_FORGE_3D_VERSION` is set. The `/3d/socket` authenticates with a 24-hour token for the existing signed-in viewer or with an existing reviewer access code (decision 0145). `inn:valley` resumes the owner's most recent active Swords of Tin Valley game at the start place, or creates one with the default player character, and sends talk through `TalesForge.Game` to `CharacterTalk.say/2`. Non-team owners have 30 turns per hour, counted from the `turns` table, together with the existing AI spend caps.
- **Inn adventure:** The 3D inn opens the adventure id in the `TalesForge.Game.Inn` configuration; when that adventure is missing, the join replies `"unavailable"`.
- **Why:** The production site has the real sign-in, database and spend caps, and same-origin serving keeps the default origin checks. Shared games carry memory and trust between the text game and the 3D client. The database count remains valid across deploys and restarts.
- **Alternatives rejected:** Serving from the playtest app or allowing cross-origin access from GitHub Pages. A separate demo-code mechanism. Committing the web bundle or adding the Blood toolchain to this repo. A separate game or turn path for 3D. A new rate-limit table or in-memory counter.
- **Link to issue/PR:** [Issue #1349](https://github.com/whyse-ab/ex-tales-forge/issues/1349)
