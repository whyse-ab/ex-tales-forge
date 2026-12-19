# 0084, The admin has no playtest/production switcher, and old admin URLs are not redirected

- **Date:** 2026-12-19, Fredrik, issue 1101
- **Status:** accepted (Fredrik 2026-12-19: "drop the switcher")
- **Decision:**
  - Every admin page lives on the app you are on. The admin nav and the admin home link only to pages on this app.
  - The environment badge is a label. It is not a link to the other app.
  - The "Same page on <other app>" links go away, also on the telemetry pages.
  - No page sends you to the other app. The `HomeApp` plug goes away.
  - The old admin URLs (before the 2026-10-10 regrouping) and the section roots are not redirected any more. They answer 404.
- **Why:** Tales Forge is a hobby project now. The switcher and its redirects are code that Fredrik does not use.
- **Alternatives rejected:**
  - Keep the switcher.
  - Keep the redirects for the old admin URLs.
- **Link to issue/PR:** #1101
