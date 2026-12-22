# 0102, The narration guard guards traders only

- **Date:** 2026-12-22
- **Decision:** The narration guard checks a turn only when it is a clarify turn, a price question, or a turn where a trader speaks. A character who is not a trader always gets the reply. We fix the scope of the guard. We do not loosen the payment pattern.
- **Why:** Caldern Voss told of a tip paid before. The payment pattern found it, and the guard put "The moment passes. What do you want to do?" in place of the reply. The root cause is the scope of the guard, not the pattern. The pattern still protects real offers.
- **Alternatives rejected:** Loosen the payment pattern. This makes the guard weaker for traders too.
- **Link to issue/PR:** https://github.com/whyse-ab/ex-tales-forge/issues/1170
