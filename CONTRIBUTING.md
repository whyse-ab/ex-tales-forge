# Contributing to ex-tales-forge

Read `AGENTS.md` first: it is a short map of the code areas and the rules for how changes land. This file holds the detail of how changes land, and the writing rules for people and agents.

## How changes land (detail)

`AGENTS.md` has the short version. This section holds the detail.

3. **Fredrik merges.** Bots do not merge, except the security lane (lock-only Hex bumps of existing packages, majors allowed; a PR that adds or removes a package, or uses a git or other non-hex ref, goes to Fredrik's list) and the security-fix lane (a high or critical advisory fix with the label `security-fix`, merged only outside Mon–Fri 08:00–18:00 Europe/Stockholm, through `security-lane.yml`).
4. **Production deploy.** Fredrik's merge is the approval, for a game PR too (Fredrik, 2026-12-02). After green CI, `deploy-lanes.yml` deploys the tip of `main` by itself and rolls back if the production smoke check fails (hobby mode; `playtest.yml` is manual only). A change that adds or removes a package, uses a non-hex ref, or ships only docs, tests or Markdown gets no automatic deploy. For a package or non-hex ref, Fredrik's OK for that sha starts it by hand through the `production` environment and its reviewer gate: `gh workflow run deploy-production.yml -R whyse-ab/ex-tales-forge -f sha=<full 40-character sha>`.
5. **Fly writes** (secrets, scale, stop, delete) need Fredrik's own OK in chat. Deletes are a separate ask. Secret names only, never values (`whyse-ab/team:tales-forge/docs/fly-secrets.md`).

### Hobby mode

Tales Forge is in hobby mode (`whyse-ab/team:tales-forge/docs/hobby-mode.md`): Fredrik builds at his
own pace. Bobby is the only bot that works on this repo, and only when
Fredrik asks or an on-call alert fires.

Hobby mode (Fredrik, 3 Dec 2026): no flag hides work on production; new slices ship visible by default. The old playtest-only flags are on by default and are deleted one PR per flag; one that is still in the code can be set to `off` in the environment.

### Standing rules

- **AI cap and key changes need Fredrik's OK.** Changing a cap (`AI_CAP_SESSION_USD`, `AI_CAP_DAY_USD`, `AI_CAP_PERSONA_RUN_USD`), or adding an AI key, needs Fredrik's OK.
- **Golden prompts** stay byte-identical unless a change is intended. Review the golden diff and say so in the PR.
- **No Fly DNS or cert changes.** `tales-forge.ai` stays on Netlify until the Fly app replaces it. No environment gets Fly certificates or DNS changes; deploys are verified on the `fly.dev` apps.
- **Record decisions in `docs/decisions/`**, one file for each decision.

## Language: positive framing and ASD-STE100

Decision: `docs/decisions.md`, 2026-10-10, "Positive framing and ASD-STE100 language standard" (Fredrik).

**1. Say confidence, not doubt.** In the UI, playtest reports, scores, prompts that show in reports, and docs, write "confidence" or "certainty". Do not write "unsure", "uncertain", "uncertainty" or "unsureness". Give the positive quantity directly. Do not use minimized negatives ("not unlikely", "fewer failures") or double negatives.

| Write | Not |
|---|---|
| `4.21/5 · confident 70%` | `4.21/5 · unsure 30%` |
| `3 low-confidence turns` | `3 unsure turns` |
| `Jev had low confidence here.` | `Jev was very unsure here.` |
| `9 of 10 checks pass.` | `Only 1 check fails.` |
| `The result is likely.` | `The result is not unlikely.` |

**2. Code, comments, moduledocs and docs use ASD-STE100 Simplified Technical English.**

- Short sentences: 20 words or fewer for an instruction, 25 for a description.
- One instruction in one sentence. Start an instruction with the verb.
- Active voice. Name the actor.
- Use approved words with one meaning. Use the same word for the same thing every time.

| Write | Not |
|---|---|
| `Start the poller. Then read the snapshot.` | `The snapshot should be read once the poller has been started.` |
| `The scorer writes one row for each turn.` | `A row is written per turn by the scorer.` |
| `@doc "Returns the confident share (0 to 1)."` | `@doc "Basically gives you roughly how sure-ish Jev was."` |

Old names (for example `unsure_share`, `unsure_pct`) change to the confidence form when you touch them. A separate rename PR does the rest. Do not change the GM, Jev or intent prompts for wording only: a prompt change needs its own decision, and the baseline GM prompt golden test stays byte-identical.

## Dependencies

Only add a dependency (Hex package, npm package, and so on) when it is actively maintained or held in high standing (widely used, stable, trusted maintainers). Decision: `docs/decisions.md`, 2026-10-15, "Only add maintained or well-regarded dependencies" (Fredrik).

In the pull request, name the package and say why it meets the rule.

Checklist line for each pull request:

- New dependency? Actively maintained or high standing (widely used, stable, trusted maintainers); name it and why in the PR.
