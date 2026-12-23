#!/usr/bin/env bash
# Fails unless every page users read in site/ is in every language, and the languages say they're from the same day
# (docs/decisions/104-pages-in-two-languages.md). Runs on macOS and Linux with nothing to install. Pass a folder to
# check instead of site/.
set -euo pipefail

site="${1:-"$(cd "$(dirname "$0")/../.." && pwd)/site"}"
base="https://southp.github.io/buffer-snap"
# Every language besides English, whose pages are at the top of site/.
languages=(zh-Hant)
failed=0

fail() {
    echo "error: $1" >&2
    failed=1
}

# The page's one machine-readable date: `<time datetime="2026-12-23">`.
date_of() {
    grep -oE '<time datetime="[0-9]{4}-[0-9]{2}-[0-9]{2}">' "$1" || true
}

require() {
    if ! grep -qF -- "$2" "$1"; then
        fail "${1#"$site"/} has no $2"
    fi
}

# `page` in `language`, whose file is $1, links to every language of itself.
check_page() {
    local file="$1" page="$2" language="$3" other
    require "$file" "<html lang=\"$language\">"
    require "$file" "<link rel=\"alternate\" hreflang=\"en\" href=\"$base/$page/\">"
    require "$file" "<nav class=\"languages\""
    for other in "${languages[@]}"; do
        require "$file" "<link rel=\"alternate\" hreflang=\"$other\" href=\"$base/$other/$page/\">"
    done
    if [[ "$(date_of "$file" | wc -l | tr -d ' ')" != 1 ]]; then
        fail "${file#"$site"/} needs exactly one <time datetime=\"YYYY-MM-DD\">"
    fi
}

pages=0
for file in "$site"/*/index.html; do
    page="$(basename "$(dirname "$file")")"
    # Not pages users read: Buffer's redirect URI and a developer tool (site/CLAUDE.md).
    if [[ "$page" == oauth || "$page" == oauth-scope-check ]]; then
        continue
    fi
    pages=$((pages + 1))
    check_page "$file" "$page" en
    for language in "${languages[@]}"; do
        translation="$site/$language/$page/index.html"
        if [[ ! -f "$translation" ]]; then
            fail "$page/ has no $language page: add $language/$page/index.html"
            continue
        fi
        check_page "$translation" "$page" "$language"
        require "$file" "href=\"../$language/$page/\""
        require "$translation" "href=\"../../$page/\""
        if [[ "$(date_of "$file")" != "$(date_of "$translation")" ]]; then
            fail "$page/ and $language/$page/ have different dates: change both languages together"
        fi
    done
done
for language in "${languages[@]}"; do
    for translation in "$site/$language"/*/index.html; do
        page="$(basename "$(dirname "$translation")")"
        if [[ -f "$translation" && ! -f "$site/$page/index.html" ]]; then
            fail "$language/$page/ has no English page"
        fi
    done
done
if [[ "$pages" == 0 ]]; then
    fail "no pages in $site"
fi
exit "$failed"
