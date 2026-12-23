---
date: 2026-12-23
issue: 104
status: accepted
---

# The support and privacy pages have a hand-written page per language

**Decision:** The Traditional Chinese pages are `site/zh-Hant/support/` and `site/zh-Hant/privacy/`, next to the English
ones, whose addresses don't change. Each page links to its other language. `.github/scripts/check-site.sh` fails when a
page is missing in a language or the languages' dates differ. The privacy policy says the English one prevails.

**How people get to their language:** each language of the App Store listing has its own URLs, and the app's link is a
text in the String Catalog, so an iPhone in Chinese opens the Chinese page.

**Why the check runs where it does:** a change to `site/` alone skips `ci`, the required check. So `ci.yml`'s `changes`
job runs it, and when it fails, `ci` runs too and fails on it in `just lint`. `pages.yml` runs it before publishing.
The Chinese page's words are compared with the app's by `ChineseSupportPageTests`, which a site-only change does skip,
as `SupportPageTests` always was: the next change to the app finds it.

Rejected:

- **Redirecting by the browser's language:** GitHub Pages can't, a script breaks the pages' no-JavaScript rule, and it
  overrides people who want the other language.
- **Generating the pages from templates:** two pages in two languages don't justify a build step. Think again at a third.
