# Fewer files: small modules join their siblings

- **Date:** 2026-12-12, agreed by Fredrik
- **Status:** accepted, first used in issue 861
- **Builds on:** [0012, Code areas](0012-code-areas.md)

## Decision

- An area keeps few files. A small module with one caller goes into the file of that caller, or into the file of a sibling module.
- One file can hold several modules. `prompt/sections.ex` already holds 25.
- A merge moves modules as they are. The module names follow the folder, and the function bodies stay the same.
- A file with several modules puts a module before the modules that use its struct.
- A large module stays in its own file. To split it is a separate issue.

## Why

Fredrik, 2026-12-12: fewer files. A reader opens one file and sees a full part of the area, such as the circuit breaker of Jev. The AI area goes from 34 files to 16.

## Alternatives rejected

- One file per module: many files of 11 to 60 lines, each with one caller.
- One large file per area: big files are hard to read and to review.

## Link to issue/PR

Issue 861.
