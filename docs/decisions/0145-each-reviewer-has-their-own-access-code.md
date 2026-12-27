# Give each reviewer their own access code

- **Date:** 2026-12-27, Bobby, issue 1314
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1314)

## Decision

- Option 1, per-reviewer codes, proposed on 2026-12-27: no extra typing for the player, works across phone and laptop, and one reviewer can be revoked without changing anyone else's code.
- A named reviewer reuses one stable owner, so their games group across devices. The shared code keeps random owners, so strangers who share it stay separate.
- Named owners use the `"reviewer:label:"` prefix so they can never equal a random owner, and the spend cap and access checks that match `"reviewer:"` keep working.
- The admin games list shows the player, because today it shows no owner and Fredrik could not otherwise see which reviewer played which game.

## Why

- Issue [#1314](https://github.com/whyse-ab/ex-tales-forge/issues/1314): today every reviewer uses the same shared code, and each login gets a new random owner, so we cannot tell which games belong to which reviewer.

## Link to issue/PR

- Issue #1314
