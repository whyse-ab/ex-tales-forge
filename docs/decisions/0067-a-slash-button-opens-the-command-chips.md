# A / button opens the command chips, and a chip tap fills the input

- **Date:** 2026-12-17, Fredrik, issue 1033
- **Status:** accepted (Fredrik, 2026-12-17, in issue 1033)
- **Builds on:** spike #916 (slash autocomplete)

## Decision

- The `.SlashInput` hook mounts by its full name (`TalesForgeWeb.PlayComponents.SlashInput`). A tap on a chip fills the input and puts the focus on it.
- A `/` button shows beside the action input. A tap fills "/" and shows the verb chips.

## Why

- It is hard to type `/` on a phone keyboard.
- A tap on a chip did nothing: the form set the hook as `".SlashInput"` in an expression, and Phoenix changes only a literal `".Name"` to the full name. So the hook did not mount.

## Link to issue/PR

- Issue [#1033](https://github.com/whyse-ab/ex-tales-forge/issues/1033).
