# Frozen team presentation

This folder is the founders' presentation deck (`WhyseFlowWeb.TeamPresentationLive`),
frozen as static HTML and served at `/admin/team/presentation` (team members only).
It is not on the public static path.

How it was made, on 2 Dec 2026:

- Source: `whyse-ab/workflow` at `42d2897` (a shallow clone; nothing on Fly was started).
- Client: the default Tales Forge config, `priv/clients/tales-forge/client.json`, whose
  `game_data` is `game.json` (numbers as of 10 Oct 2026).
- Render: `Phoenix.LiveViewTest.rendered_to_string(WhyseFlowWeb.TeamPresentationLive.render/1)`
  with `d: WhyseFlow.TeamPage.data()`, `team: WhyseFlow.Team.Source.team()`, and the
  usual sections assign. No Repo, no GitHub, no board dump. Only Phoenix.PubSub and
  the Endpoint (`server: false`) were started, so verified routes could resolve.
- CSS was built with `mix assets.build` in that checkout. `app.js` is not shipped:
  Present mode and the animations need LiveView hooks, and are a separate follow-up
  if Fredrik asks. The Present button was stripped from the HTML; the long page,
  charts and images work with JS off.
- Section 7 (the shared board) is the fallback: column counts read "not measured yet".

After rendering, run `python3 script/scrub_team_presentation.py` on
`index.html` (it is idempotent). That pass is what makes the page presentable:
it drops LiveView debug comments and location attributes, the environment
badge, the reconnect flash, links into the stopped board (the deck title stays
on `/admin/team/presentation`), and the public-presentation header label.

Do not regenerate this folder from the Workflow app on Fly. To refresh the numbers,
render again from a Workflow checkout the same way and replace these files.
