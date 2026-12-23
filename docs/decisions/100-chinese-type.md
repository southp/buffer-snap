---
date: 2026-12-23
issue: 100
status: accepted
---

# Chinese titles are in bold PingFang TC

**Decision:** In Chinese, titles use Inter Bold at Inter's size, and iOS draws the characters Inter doesn't have, so all
the Chinese, in PingFang TC. `View.caveat(_:)` decides from the environment's locale. Every other text stays in Inter, with the
same fallback, and no font is bundled for Chinese.

**Why:** Caveat has no Chinese. Left to it, a title would be PingFang at Caveat's size, which is 1.25 times too large for
characters that fill their square, with "BufSnap" handwritten in the middle. The owner chose bold PingFang TC
(2026-12-23) over a bundled handwritten Chinese font, which could add megabytes to each of three bundles.
