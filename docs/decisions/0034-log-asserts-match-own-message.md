# A log assertion matches its own message, never an empty log

- **Date:** 2026-12-15, Bobby, issue 940
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 940)

## Decision

- A test that checks that code does not log a line refutes that line's own text, for example `refute capture_log(fun) =~ "gm gesture repeated"`.
- A test never asserts that `capture_log/1` returns `""`.

## Why

`capture_log/1` also catches the log lines of other tests that run at the same time. An async test that expects an empty log fails when a neighbour logs. Main went red once for this reason (issue 940).
