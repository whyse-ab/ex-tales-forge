# Compare page lines up conversations by line

- **Date:** 2026-12-29
- **Decision:** The admin compare page shows one row for each line number. Row N pairs line N of Left with line N of Right. On a phone, each row stacks Left above Right, and each cell shows its Left or Right label. After the pick, the revealed details appear in one block per side above the rows.
- **Why:** Both conversations start with the first character and alternate, so the same speaker is on both sides of a row. The two conversations diverge from the first line, so Fredrik and Case chose to show the lines without a text diff. The labels Left and Right replace Top and Bottom, which described the previous stacked columns.
- **Alternatives rejected:** Two separate columns for the conversations. A text diff between the two conversations.
- **Link to issue/PR:** [Issue #1343](https://github.com/whyse-ab/ex-tales-forge/issues/1343)
