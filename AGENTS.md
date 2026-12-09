# ex-tales-forge — Agent Rules

Read `docs/principles.md` first; the north star is ETC, Easy To Change. These
rules are for anyone, human or bot, who changes this repo. Details live in
`docs/` (`docs/decisions.md`, newest first, and `docs/coding-standards.md`).
The product vision is `docs/vision.md`, and new decisions go one file each in `docs/decisions/`.

Tales Forge is in hobby mode (`whyse-ab/team:tales-forge/docs/hobby-mode.md`): Fredrik builds at his
own pace. Bobby is the only bot that works on this repo, and only when
Fredrik asks or an on-call alert fires.

## How changes land

1. **Branch + pull request.** Never commit to `main` directly. Never force-push and never push to `main`.
2. **CI must be green.** The required checks on `main` are **Test** and **Dialyzer**.
3. **Fredrik merges.** Bots do not merge, except the security lane (lock-only Hex bumps of existing packages, majors allowed; a PR that adds or removes a package, or uses a git or other non-hex ref, goes to Fredrik's list) and the security-fix lane (a high or critical advisory fix with the label `security-fix`, merged only outside Mon–Fri 08:00–18:00 Europe/Stockholm, through `security-lane.yml`).
4. **Production deploy.** Fredrik's merge is the approval, for a game PR too (Fredrik, 2026-12-02). After green CI, `deploy-lanes.yml` deploys the tip of `main` by itself and rolls back if the production smoke check fails (hobby mode; `playtest.yml` is manual only). A change that adds or removes a package, uses a non-hex ref, or ships only docs, tests or Markdown gets no automatic deploy. For a package or non-hex ref, Fredrik's OK for that sha starts it by hand through the `production` environment and its reviewer gate: `gh workflow run deploy-production.yml -R whyse-ab/ex-tales-forge -f sha=<full 40-character sha>`.
5. **Fly writes** (secrets, scale, stop, delete) need Fredrik's own OK in chat. Deletes are a separate ask. Secret names only, never values (`whyse-ab/team:tales-forge/docs/fly-secrets.md`).

## Non-negotiables

1. **Plain Ecto + Repo everywhere.** Don't add a second data layer without a decision.
2. **Call-type rule** (`docs/call-types.md`): structured in + structured out = Elixir; unstructured in + structured out = Jev; prose = LLM. Use the LLM last, with the smallest input possible.
3. **One Character type** for player characters and NPCs. Don't add a separate PC or NPC model.
4. **Intent before the GM.** One Jev call (`INTENT_JEV=on`), Elixir heuristic as fallback. The GM gets a typed `PlayerAction` plus a short quote. The raw message never goes to the GM.
5. **The server owns mechanics.** It rolls dice and applies LP, inventory, coins, prices and time. The LLM narrates and never invents mechanics.
6. Important authored state stays human-readable in `priv/`.
7. LLM replies use structured JSON with a strict schema.
8. Turn history is auditable: every turn is a `Turn` row.
9. **Secret names only, never values**, in code, docs, commits, PRs, logs and chat.

Hobby mode (Fredrik, 3 Dec 2026): no flag hides work on production; new slices ship visible by default. The old playtest-only flags are on by default and are deleted one PR per flag; one that is still in the code can be set to `off` in the environment.

## Standing rules

- **AI cap and key changes need Fredrik's OK.** Changing a cap (`AI_CAP_SESSION_USD`, `AI_CAP_DAY_USD`, `AI_CAP_PERSONA_RUN_USD`), or adding an AI key, needs Fredrik's OK.
- **Golden prompts** stay byte-identical unless a change is intended. Review the golden diff and say so in the PR.
- **No Fly DNS or cert changes.** `tales-forge.ai` stays on Netlify until the Fly app replaces it. No environment gets Fly certificates or DNS changes; deploys are verified on the `fly.dev` apps.
- **Record decisions in `docs/decisions.md`**, newest at the top.

## Quality

Before you finish a code change, run `mix precommit`: it runs every check CI runs. UI copy and reports use "confidence", not "unsure" (decision 2026-10-10; `CONTRIBUTING.md`).
