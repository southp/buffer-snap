# BufferSnap dev loop: generate → build → run → test → lint/format, all from the terminal.
# Run `just` to list recipes.

set shell := ["bash", "-euo", "pipefail", "-c"]

# Signing and App Store Connect details for `just deploy`. See .env.example.
set dotenv-load

# Pinned simulator model and runtime, shared by local runs and CI so snapshots stay identical.
# Override via env, e.g. `SIM_DEVICE="iPhone 17" just test`. Each git worktree gets its own device
# of this model ("iPhone 16 (worktree: <dir>)") so parallel agents never share a simulator.
# SIM_OS is the iOS runtime bundled with the pinned Xcode (27.2); bump both together.
# SIM_RUNTIME_BUILD is that runtime's exact build (`xcrun simctl runtime list`): snapshots only match on
# the same build, and it's how to download it (asking for the version can get a device-specific runtime).
SIM_DEVICE := env("SIM_DEVICE", "iPhone 16")
SIM_OS := env("SIM_OS", "27.2")
SIM_RUNTIME_BUILD := env("SIM_RUNTIME_BUILD", "24B8117")

project := "BufferSnap.xcodeproj"
scheme := "BufferSnap"
derived_data := "build/DerivedData"
app_path := derived_data / "Build/Products/Debug-iphonesimulator/BufferSnap.app"
bundle_id := "me.southp.buffersnap"
strings := "Shared/Localizable.xcstrings"
# What every text is translated to, besides English, separated by spaces.
languages := "zh-Hant"
# Has the compiler write down the texts it finds, for the String Catalog. On the command line rather than in project.yml,
# whose settings don't reach the Swift package.
emit_strings := "SWIFT_EMIT_LOC_STRINGS=YES"

# List available recipes.
default:
    @just --list

# One-time setup: check Xcode and npx, install missing CLI tools, create the pinned simulator, enable git hooks.
bootstrap: _bootstrap-tools
    #!/usr/bin/env bash
    set -euo pipefail
    # Assign first: a failing $(...) inside echo's arguments wouldn't stop the script.
    sim_name="$(just _sim-name)"
    udid="$(just _sim-udid)"
    echo "✓ simulator ${sim_name} (iOS {{SIM_OS}}): ${udid}"
    git config core.hooksPath .githooks
    echo "✓ git hooks: .githooks"

# The part of bootstrap that needs no simulator: check Xcode and npx, install missing CLI tools.
# CI's fast path runs only this.
_bootstrap-tools:
    #!/usr/bin/env bash
    set -euo pipefail
    dev_dir="$(xcode-select -p 2>/dev/null || true)"
    if [[ "$dev_dir" != *.app/Contents/Developer ]]; then
        echo "error: Xcode is not selected (xcode-select -p: '${dev_dir}')." >&2
        echo "       Run: sudo xcode-select -s /Applications/Xcode.app  (see #8)" >&2
        exit 1
    fi
    for tool in xcodegen swiftlint xcbeautify xcode-build-server; do
        if command -v "$tool" >/dev/null 2>&1; then
            echo "✓ $tool"
        else
            echo "→ installing $tool"
            brew install "$tool"
        fi
    done
    # XcodeBuildMCP (.mcp.json) runs through npx, which comes with Node.js.
    if command -v npx >/dev/null 2>&1; then
        echo "✓ npx"
    else
        echo "error: npx is missing; Claude Code needs it to start XcodeBuildMCP (.mcp.json)." >&2
        echo "       Install Node.js 18+, e.g. brew install node" >&2
        exit 1
    fi

# Generate BufferSnap.xcodeproj from project.yml. An unset team stays empty; XcodeGen alone would keep the literal variable.
gen:
    DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-}" xcodegen generate --quiet

# Build the app for the iOS Simulator.
build: gen
    xcodebuild build \
        -project {{project}} \
        -scheme {{scheme}} \
        -destination "generic/platform=iOS Simulator" \
        -derivedDataPath {{derived_data}} \
        {{emit_strings}} \
        | xcbeautify

# Run the Core package's unit tests on macOS with `swift test` (no simulator, no Xcode project), for up to 5 minutes.
test-core:
    #!/usr/bin/env bash
    set -euo pipefail
    # Building first keeps it out of the limit.
    swift build --build-tests --package-path Packages/BufferSnapCore
    # They take seconds, so after this long they hang. Swift Testing's own time limit can't stop tests that block every
    # thread it would run on, so this does it from outside, and prints what each thread is waiting for.
    (
        for ((second = 0; second < ${CORE_TEST_LIMIT:-300}; second++)); do
            sleep 1
        done
        echo "error: the Core tests hang. Stopping them. Each thread, and what it's waiting for:" >&2
        for pid in $(pgrep -f 'swiftpm-testing-helper.*{{justfile_directory()}}/Packages/'); do
            sample "$pid" 1 -mayDie >&2 || true
            kill -9 "$pid"
        done
    ) &
    watchdog=$!
    trap 'kill "$watchdog" 2>/dev/null || true' EXIT
    swift test --skip-build --package-path Packages/BufferSnapCore

# The String Catalog check at the end fails if a text in the code isn't in it, or the other way around: run `just strings`.
# Run every test: Core's (test-core), the app's unit and snapshot tests on the pinned simulator, and the String Catalog's.
test: gen test-core
    #!/usr/bin/env bash
    set -euo pipefail
    udid="$(just _sim-udid)"
    TEST_RUNNER_SNAPSHOT_RECORD="${SNAPSHOT_RECORD:-0}" TEST_RUNNER_SNAPSHOT_ARTIFACTS="{{justfile_directory()}}/build/snapshot-failures" xcodebuild test \
        -project {{project}} \
        -scheme {{scheme}} \
        -destination "id=${udid}" \
        -derivedDataPath {{derived_data}} \
        {{emit_strings}} \
        | xcbeautify
    # The copy keeps the name: xcstringstool only syncs the texts of the table a catalog is named after.
    synced="$(mktemp -d)/Localizable.xcstrings"
    cp {{strings}} "$synced"
    just _sync-strings "$synced"
    if ! diff -u {{strings}} "$synced"; then
        echo "error: {{strings}} doesn't match the code's texts. Run: just strings" >&2
        exit 1
    fi

# Update the String Catalog from the texts in the code: adds new ones, and removes or marks stale the ones that are gone.
strings: build
    just _sync-strings {{strings}}

# Sync the catalog `file` with the texts the compiler found in the last build (docs/decisions/100-one-string-catalog.md).
_sync-strings file:
    #!/usr/bin/env bash
    set -euo pipefail
    found=()
    # arm64 only: a test run builds nothing else, so another architecture's files can be from an older build. The tests'
    # own texts aren't the app's.
    while IFS= read -r -d '' f; do
        # A deleted source file leaves its texts behind in DerivedData.
        if [[ -f "$(jq -r .source "$f")" ]]; then
            found+=(--stringsdata "$f")
        fi
    done < <(find {{derived_data}}/Build/Intermediates.noindex -name '*.stringsdata' -path '*/arm64/*' \
        \( -path '*/BufferSnap.build/*' -o -path '*/BufferSnapCore.build/*' \) -not -path '*Tests.build/*' -print0)
    # An empty list would mark every text stale.
    if [[ "${#found[@]}" == 0 ]]; then
        echo "error: the build left no texts in {{derived_data}}" >&2
        exit 1
    fi
    xcrun xcstringstool sync "{{file}}" "${found[@]}"

# Build, then install and launch the app on the pinned simulator.
run: build
    #!/usr/bin/env bash
    set -euo pipefail
    udid="$(just _sim-udid)"
    state="$(xcrun simctl list devices -j | jq -r --arg udid "$udid" \
        '.devices[][] | select(.udid == $udid) | .state')"
    if [[ "$state" != "Booted" ]]; then
        xcrun simctl boot "$udid"
    fi
    # Best effort: show the booted device. Xcode ≤26 ships Simulator.app; Xcode 27
    # replaced it with DeviceHub. The app runs either way.
    open -b com.apple.iphonesimulator --args -CurrentDeviceUDID "$udid" 2>/dev/null \
        || open -b com.apple.dt.Devices 2>/dev/null \
        || echo "note: no simulator UI found; the app is running headless" >&2
    xcrun simctl install "$udid" {{app_path}}
    xcrun simctl launch "$udid" {{bundle_id}}

# The phone must be connected, unlocked, in Developer Mode and registered once: docs/development.md, "Testing on your iPhone".
# Build for the iPhone in DEVICE_ID, install and launch it: a fast loop with development signing, skipping TestFlight.
device:
    #!/usr/bin/env bash
    set -euo pipefail
    missing=()
    for name in DEVICE_ID DEVELOPMENT_TEAM ASC_KEY_ID ASC_ISSUER_ID; do
        if [[ -z "${!name:-}" ]]; then
            missing+=("$name")
        fi
    done
    if [[ "${#missing[@]}" -gt 0 ]]; then
        echo "error: not set: ${missing[*]}. Add to .env (template: .env.example) or the environment." >&2
        echo "       xcrun devicectl list devices shows each phone's identifier." >&2
        exit 1
    fi
    key_path="${ASC_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8}"
    # dotenv files don't expand "~".
    key_path="${key_path/#\~/$HOME}"
    if [[ ! -f "$key_path" ]]; then
        echo "error: no App Store Connect API key at $key_path. Set ASC_KEY_PATH or see #11." >&2
        exit 1
    fi
    just gen
    xcodebuild build \
        -project {{project}} \
        -scheme {{scheme}} \
        -configuration Debug \
        -destination "id=$DEVICE_ID" \
        -derivedDataPath {{derived_data}} \
        -allowProvisioningUpdates \
        -authenticationKeyPath "$key_path" \
        -authenticationKeyID "$ASC_KEY_ID" \
        -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
        | xcbeautify
    xcrun devicectl device install app --device "$DEVICE_ID" "{{derived_data}}/Build/Products/Debug-iphoneos/{{scheme}}.app"
    xcrun devicectl device process launch --device "$DEVICE_ID" {{bundle_id}}

# Archive, sign and upload a build to TestFlight. One-time setup: docs/development.md, "Deploying to TestFlight".
deploy:
    #!/usr/bin/env bash
    set -euo pipefail
    missing=()
    for name in DEVELOPMENT_TEAM ASC_KEY_ID ASC_ISSUER_ID; do
        if [[ -z "${!name:-}" ]]; then
            missing+=("$name")
        fi
    done
    if [[ "${#missing[@]}" -gt 0 ]]; then
        echo "error: not set: ${missing[*]}. Add to .env (template: .env.example) or the environment." >&2
        exit 1
    fi
    key_path="${ASC_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8}"
    # dotenv files don't expand "~".
    key_path="${key_path/#\~/$HOME}"
    if [[ ! -f "$key_path" ]]; then
        echo "error: no App Store Connect API key at $key_path. Set ASC_KEY_PATH or see #11." >&2
        exit 1
    fi
    if [[ -n "$(git status --porcelain)" ]]; then
        echo "error: the git tree is dirty. Commit or remove your changes, so the build matches a commit:" >&2
        git status --short >&2
        exit 1
    fi
    just gen
    # A UTC timestamp always increases, on any machine, so local and CI builds never clash.
    build_number="$(date -u +%Y%m%d%H%M)"
    auth=(
        -allowProvisioningUpdates
        -authenticationKeyPath "$key_path"
        -authenticationKeyID "$ASC_KEY_ID"
        -authenticationKeyIssuerID "$ASC_ISSUER_ID"
    )
    mkdir -p build
    # Archive unsigned: signing here would make each fresh CI machine create another development certificate.
    xcodebuild archive \
        -project {{project}} \
        -scheme {{scheme}} \
        -configuration Release \
        -destination "generic/platform=iOS" \
        -derivedDataPath {{derived_data}} \
        -archivePath build/BufferSnap.xcarchive \
        CURRENT_PROJECT_VERSION="$build_number" \
        CODE_SIGNING_ALLOWED=NO \
        | xcbeautify
    # Export reads each target's entitlements from its signature, so ad hoc signatures carry them to the real signing.
    # The linker already signs every binary, so a target missed here would lose its entitlements without any error.
    app=build/BufferSnap.xcarchive/Products/Applications/BufferSnap.app
    for extension in "$app"/PlugIns/*; do
        case "$(basename "$extension")" in
            BufferSnapWidget.appex)
                entitlements=Widget/BufferSnapWidget.entitlements
                ;;
            BufferSnapShare.appex)
                entitlements=Share/BufferSnapShare.entitlements
                ;;
            *)
                echo "error: add $(basename "$extension") and its entitlements to the deploy recipe." >&2
                exit 1
                ;;
        esac
        codesign --force --sign - --entitlements "$entitlements" "$extension"
    done
    codesign --force --sign - --entitlements App/BufferSnap.entitlements "$app"
    plutil -replace teamID -string "$DEVELOPMENT_TEAM" -o build/ExportOptions.plist ExportOptions.plist
    xcodebuild -exportArchive \
        -archivePath build/BufferSnap.xcarchive \
        -exportPath build/export \
        -exportOptionsPlist build/ExportOptions.plist \
        "${auth[@]}" \
        | xcbeautify
    echo "Uploaded build $build_number. It reaches TestFlight once Apple has processed it (about 5-15 minutes)."

# Run the tests in record mode: rewrite every snapshot PNG under AppTests/__Snapshots__/. Read the PNGs before committing.
snapshots-record:
    SNAPSHOT_RECORD=1 just test

# Give editors project context: write buildServer.json for sourcekit-lsp and compile every target once.
lsp: gen
    #!/usr/bin/env bash
    set -euo pipefail
    # xcode-build-server reads compiler flags from the build logs under build_root, so point it
    # at our custom DerivedData rather than Xcode's default ~/Library/Developer/Xcode/DerivedData.
    xcode-build-server config \
        -project {{project}} \
        -scheme {{scheme}} \
        --build_root "{{justfile_directory()}}/{{derived_data}}"
    # build-for-testing compiles the test target too. `just build` only compiles the app,
    # which would leave AppTests/ without flags (no cross-target go-to-definition).
    udid="$(just _sim-udid)"
    xcodebuild build-for-testing \
        -project {{project}} \
        -scheme {{scheme}} \
        -destination "id=${udid}" \
        -derivedDataPath {{derived_data}} \
        | xcbeautify

# Check formatting (swift-format) and lint rules (SwiftLint) on every Swift file, and that every text and page is translated.
lint: _lint-translations _lint-site
    #!/usr/bin/env bash
    set -euo pipefail
    files=()
    while IFS= read -r -d '' f; do files+=("$f"); done < <(just _swift-files)
    swift format lint --strict "${files[@]}"
    swiftlint lint --strict --quiet "${files[@]}"

# Fail on a text without a finished translation in one of the app's languages, or one that's no longer in the code.
_lint-translations:
    #!/usr/bin/env bash
    set -euo pipefail
    failed=0
    for catalog in {{strings}} App/InfoPlist.xcstrings; do
        # Every unit: a text can have several, such as one per plural.
        problems="$(jq -r --arg languages "{{languages}}" '
            .strings | to_entries[]
            | select(.value.shouldTranslate != false) as $text
            | if $text.value.extractionState == "stale" then "stale: \($text.key)" else empty end,
              ($languages | split(" ")[]) as $language
            | [$text.value.localizations[$language] | .. | objects | .stringUnit? // empty] as $units
            | if ($units | length) == 0 or any($units[]; .state != "translated" or .value == "")
              then "no \($language): \($text.key)" else empty end' "$catalog")"
        if [[ -n "$problems" ]]; then
            echo "error: $catalog" >&2
            echo "$problems" >&2
            failed=1
        fi
    done
    exit "$failed"

# Fail on a page of site/ that's missing in a language, or whose languages have different dates.
_lint-site:
    .github/scripts/check-site.sh

# Fix formatting in place on every Swift file, then auto-correct what SwiftLint can.
format:
    #!/usr/bin/env bash
    set -euo pipefail
    files=()
    while IFS= read -r -d '' f; do files+=("$f"); done < <(just _swift-files)
    swift format -i "${files[@]}"
    swiftlint --fix --quiet "${files[@]}"

# Render the app icon's source, docs/design/app-icon.svg, to its PNGs in the asset catalog: the light icon and iOS 18's
# dark and tinted ones, which the SVG's own style draws. Needs Google Chrome and ffmpeg.
app-icon:
    #!/usr/bin/env bash
    set -euo pipefail
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    icons="App/Assets.xcassets/AppIcon.appiconset"
    # Appearance (the SVG's class for it) and the file the asset catalog names.
    for appearance in "light:AppIcon.png" "dark:AppIcon-Dark.png" "tinted:AppIcon-Tinted.png"; do
        IFS=: read -r class file <<<"$appearance"
        {
            printf '<!doctype html><style>html,body{margin:0}svg{display:block;width:1024px;height:1024px}</style>'
            printf '<div class="%s">' "$class"
            cat docs/design/app-icon.svg
            printf '</div>'
        } > "$tmp/icon.html"
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --hide-scrollbars \
            --force-device-scale-factor=1 --window-size=1024,1024 --user-data-dir="$tmp/profile" \
            --screenshot="$tmp/icon.png" "file://$tmp/icon.html" > /dev/null 2>&1
        # rgb24 drops the alpha channel, which App Store Connect rejects in an app icon.
        ffmpeg -hide_banner -loglevel error -y -i "$tmp/icon.png" -frames:v 1 -update 1 -pix_fmt rgb24 "$icons/$file"
    done

# Copy the Doodle Bulb out of docs/design/app-icon.svg, without its background, for the launch screen and for what covers
# the app off screen: a light and a dark drawing, 140 points wide, in the app's asset catalog.
splash-bulb:
    #!/usr/bin/env bash
    set -euo pipefail
    images="App/Assets.xcassets/DoodleBulb.imageset"
    {
        printf '<svg viewBox="0 0 100 100" width="140" height="140" xmlns="http://www.w3.org/2000/svg">\n'
        printf '  <!-- Generated by `just splash-bulb` from docs/design/app-icon.svg. Edit that one, not this. -->\n'
        grep -E '^  <(path|g) ' docs/design/app-icon.svg
        printf '</svg>\n'
    } > "$images/DoodleBulb.svg"
    # The same change as that file's style makes for the dark icon.
    sed 's/stroke="#1A1A1A"/stroke="#FBF7EE"/g' "$images/DoodleBulb.svg" > "$images/DoodleBulb-Dark.svg"

# Render the controls' symbols from their sources, docs/design/control-symbol.svg (Dictate an Idea, also on the Home
# Screen widget) and docs/design/snap-symbol.svg (Snap an Idea), to custom SF Symbols in Shared/Theme.xcassets: SF Symbols
# templates with nine weights at three scales.
control-symbol:
    swift docs/design/control-symbol.swift docs/design/control-symbol.svg \
        Shared/Theme.xcassets/bufsnap.dictate.symbolset/bufsnap.dictate.svg
    swift docs/design/control-symbol.swift docs/design/snap-symbol.svg \
        Shared/Theme.xcassets/bufsnap.snap.symbolset/bufsnap.snap.svg

# Needs Google Chrome, ffmpeg and AXe. What each screenshot shows and how to upload: docs/app-store/screenshots.md.
# App Store screenshots at both sizes, in English (en) or Traditional Chinese (zh-Hant), in build/store-screenshots/.
store-screenshots language="en": build
    #!/usr/bin/env bash
    set -euo pipefail
    language="{{language}}"
    out="build/store-screenshots/$language"
    # The captions, the sample captures' words and the renders with words in them, in the language asked for.
    case "$language" in
        en)
            app_language="en-US" app_locale="en_US"
            # Caveat, as the app's titles.
            title_style="font-family:Caveat,cursive;font-size:14vw;line-height:1"
            dictate_title="Press. Speak. Done."
            dictate_subtitle="Your idea goes to Buffer, without opening the app."
            widget_title="One press away"
            widget_subtitle="Control Center, the Action button, the Lock Screen or the Home Screen."
            trail_words="Post idea: I tripped on the trail and found this view"
            latte_words="Reel: the perfect latte, start to finish"
            monday_words="Hook for Monday: the best ideas show up when your hands are full"
            listening="DictationActivityViewTests/listeningWithWords.listeningWithWords.png"
            saved="DictationActivityViewTests/saved.saved.png"
            ;;
        zh-Hant)
            app_language="zh-Hant-TW" app_locale="zh_TW"
            # Bold PingFang TC, as the app's Chinese titles (docs/decisions/100-chinese-type.md).
            title_style="font-family:Inter,'PingFang TC',sans-serif;font-size:11vw;line-height:1.2"
            dictate_title="按一下，說出來"
            dictate_subtitle="不必打開 App，靈感就會傳送到 Buffer。"
            widget_title="按一下就好"
            widget_subtitle="放在控制中心、動作按鈕、鎖定畫面或主畫面。"
            trail_words="貼文靈感：在步道上絆了一跤，抬頭就看到這片風景"
            latte_words="短影音：一杯完美的拿鐵是怎麼做的"
            monday_words="週一貼文開頭：最好的靈感，總在兩手都沒空時出現"
            listening="DictationActivityViewTests/traditionalChinese.listeningWithWords-zh-Hant.png"
            saved="DictationActivityViewTests/traditionalChinese.saved-zh-Hant.png"
            ;;
        *)
            echo "error: no screenshots in '$language'. Use en or zh-Hant." >&2
            exit 1
            ;;
    esac
    # A text of the app in that language, by its key in the String Catalog. English is the key itself.
    label() {
        jq -er --arg key "$1" --arg language "$language" \
            '.strings[$key] | if . == null then error("no such text") else . end
                | .localizations[$language].stringUnit.value // $key' Shared/Localizable.xcstrings
    }
    # The account chip's accessibility label: "Account: " and the mocked account's name (BufferAccount.mock).
    chip="$(label "Account: %@")"
    chip="${chip/\%@/Ada Lovelace}"
    guide="$(label "How to Capture")"
    batching="$(label "Batching")"
    done_button="$(label "Done")"
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
    # The AXe that XcodeBuildMCP bundles (App/CLAUDE.md), or one on the PATH.
    axe="$(find ~/.npm/_npx -path '*xcodebuildmcp/bundled/axe' -type f 2>/dev/null | head -n1 || true)"
    axe="${axe:-$(command -v axe || true)}"
    if [[ -z "$axe" ]]; then
        echo "error: no AXe. Start XcodeBuildMCP once (.mcp.json), or: brew install cameroncooke/axe/axe" >&2
        exit 1
    fi
    for tool in "$chrome" ffmpeg; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            echo "error: $tool is missing." >&2
            exit 1
        fi
    done
    rm -rf "$out"

    # App Store Connect rejects an alpha channel, which simulator and Chrome PNGs carry.
    flatten() {
        ffmpeg -hide_banner -loglevel error -y -i "$1" -frames:v 1 -update 1 -pix_fmt rgb24 "$2"
    }

    # A caption over the snapshot tests' renders, for what the simulator can't show: the Live Activity and the widget.
    # Each render is cropped to what differs from its corner, so only the activity or the widget is kept. The frame is
    # Paper & Ink, in the app's own fonts (docs/decisions/84-paper-and-ink.md): a title on paper, and each render
    # with an ink shadow, and an ink outline unless it draws its own (the third value, 1 or 0).
    frame() {
        local width="$1" height="$2" title="$3" subtitle="$4" target="$5"
        shift 5
        local images=""
        while [[ $# -gt 0 ]]; do
            images+="[\"data:image/png;base64,$(base64 < "$1" | tr -d '\n')\",$2,$3],"
            shift 3
        done
        cat > "$tmp/frame.html" <<HTML
    <!doctype html><html lang="${language}"><meta charset="utf-8">
    <style>
    @font-face{font-family:Caveat;src:url("file://{{justfile_directory()}}/Shared/Fonts/Caveat.ttf")}
    @font-face{font-family:Inter;src:url("file://{{justfile_directory()}}/Shared/Fonts/Inter.ttf")}
    html,body{margin:0;width:${width}px;height:${height}px;overflow:hidden}
    body{box-sizing:border-box;padding:12vh 6vw 0;background:#FBF7EE;color:#1A1A1A;
      font-family:Inter,sans-serif;text-align:center;display:flex;flex-direction:column;align-items:center}
    h1{margin:0;${title_style};font-weight:700;text-wrap:balance}
    p{margin:3vw 0 0;font-size:4.4vw;line-height:1.35;color:#57534C;text-wrap:balance;word-break:keep-all}
    div{margin-top:9vh;width:100%;display:flex;flex-direction:column;align-items:center;gap:7vw}
    </style>
    <h1>${title}</h1><p>${subtitle}</p><div id="shots"></div>
    <script>
    const shots = [${images}];
    // The renders' corners and outline, in points: the snapshots are drawn at 3 pixels a point.
    const cornerPoints = 22, outlinePoints = 2, shadowPoints = 3, pixelsPerPoint = 3;
    const load = (src) => new Promise((done) => { const img = new Image(); img.onload = () => done(img); img.src = src; });
    (async () => {
      await document.fonts.ready;
      for (const [src, percent, outlined] of shots) {
        const img = await load(src);
        const full = document.createElement("canvas");
        full.width = img.width; full.height = img.height;
        const ctx = full.getContext("2d"); ctx.drawImage(img, 0, 0);
        const data = ctx.getImageData(0, 0, img.width, img.height), px = data.data;
        // Clear the background from the edges inwards, so what's inside the render stays. Tight, as the Live Activity's
        // paper is close to the snapshot's white.
        const isBackground = (i) => Math.abs(px[i] - px[0]) + Math.abs(px[i + 1] - px[1]) + Math.abs(px[i + 2] - px[2]) < 12;
        const seen = new Uint8Array(img.width * img.height), queue = [];
        for (let x = 0; x < img.width; x++) { queue.push(x, (img.height - 1) * img.width + x); }
        for (let y = 0; y < img.height; y++) { queue.push(y * img.width, y * img.width + img.width - 1); }
        while (queue.length) {
          const p = queue.pop();
          if (seen[p] || !isBackground(p * 4)) { continue; }
          seen[p] = 1; px[p * 4 + 3] = 0;
          const x = p % img.width;
          if (x > 0) { queue.push(p - 1); }
          if (x < img.width - 1) { queue.push(p + 1); }
          if (p >= img.width) { queue.push(p - img.width); }
          if (p < img.width * (img.height - 1)) { queue.push(p + img.width); }
        }
        ctx.putImageData(data, 0, 0);
        let top = img.height, left = img.width, bottom = 0, right = 0;
        for (let p = 0; p < seen.length; p++) {
          if (!seen[p]) {
            const x = p % img.width, y = (p - x) / img.width;
            top = Math.min(top, y); bottom = Math.max(bottom, y); left = Math.min(left, x); right = Math.max(right, x);
          }
        }
        const w = right - left + 1, h = bottom - top + 1;
        const shown = Math.round(${width} * percent / 100);
        const canvas = document.createElement("canvas");
        canvas.width = shown; canvas.height = Math.round(h * shown / w);
        const out = canvas.getContext("2d");
        out.imageSmoothingQuality = "high";
        out.drawImage(full, left, top, w, h, 0, 0, canvas.width, canvas.height);
        const scale = shown / w * pixelsPerPoint;
        canvas.style.borderRadius = (cornerPoints * scale) + "px";
        canvas.style.boxShadow = (shadowPoints * scale) + "px " + (shadowPoints * scale) + "px 0 #1A1A1A";
        if (outlined) {
          canvas.style.border = (outlinePoints * scale) + "px solid #1A1A1A";
        }
        document.getElementById("shots").appendChild(canvas);
      }
    })();
    </script>
    HTML
        "$chrome" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
            --window-size="${width},${height}" --virtual-time-budget=15000 --user-data-dir="$tmp/profile" \
            --screenshot="$tmp/frame.png" "file://$tmp/frame.html" > /dev/null 2>&1
        flatten "$tmp/frame.png" "$target"
    }

    # The sample captures' pictures, drawn for this (docs/app-store/sample-pictures/), as JPEGs the list can show.
    draw_pictures() {
        local drawing name
        for drawing in docs/app-store/sample-pictures/*.svg; do
            name="$(basename "$drawing" .svg)"
            "$chrome" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
                --window-size=640,640 --user-data-dir="$tmp/profile" \
                --screenshot="$tmp/$name.png" "file://{{justfile_directory()}}/$drawing" > /dev/null 2>&1
            ffmpeg -hide_banner -loglevel error -y -i "$tmp/$name.png" -frames:v 1 -update 1 -q:v 2 "$tmp/$name.jpg"
        done
    }

    # Sample captures in the app's store, dated from now: pictures and the words about them as one idea that's still
    # open, so "Send now" shows, then two ideas that were sent, one of them a video with words. The first argument is
    # the App Group's container and the second the app's own, where each picture needs its thumbnail, and one that
    # isn't sent yet the picture itself (docs/decisions/159-media-files.md).
    seed() {
        local container="$1" media="$2/Library/Application Support/CaptureMedia" now name
        now="$(( $(date +%s) - 978307200 ))"  # JSONEncoder's dates count from 2001.
        rm -rf "$media"
        mkdir -p "$media"
        for name in flower trail sunset; do
            cp "$tmp/$name.jpg" "$media/$name.jpg"
            cp "$tmp/$name.jpg" "$media/$name.jpg.thumbnail"
        done
        cp "$tmp/latte.jpg" "$media/latte.mov.thumbnail"
        cat > "$container/captures-v2.json" <<JSON
    [
      {"id":"6F1C2A10-0000-4000-8000-000000000001","kind":"text","status":"pending","createdAt":$((now - 40)),
       "text":"$trail_words"},
      {"id":"6F1C2A10-0000-4000-8000-000000000002","kind":"photo","status":"pending","createdAt":$((now - 130)),
       "media":[{"fileName":"flower.jpg","kind":"picture","byteCount":2400000},
        {"fileName":"trail.jpg","kind":"picture","byteCount":3100000},
        {"fileName":"sunset.jpg","kind":"picture","byteCount":2700000}]},
      {"id":"6F1C2A10-0000-4000-8000-000000000003","kind":"text","status":"submitted","createdAt":$((now - 3700)),
       "batchID":"6F1C2A10-0000-4000-8000-0000000000B1",
       "text":"$latte_words"},
      {"id":"6F1C2A10-0000-4000-8000-000000000004","kind":"photo","status":"submitted","createdAt":$((now - 3900)),
       "batchID":"6F1C2A10-0000-4000-8000-0000000000B1",
       "media":[{"fileName":"latte.mov","kind":"video","byteCount":48000000,"duration":24}]},
      {"id":"6F1C2A10-0000-4000-8000-000000000005","kind":"text","status":"submitted","createdAt":$((now - 93600)),
       "batchID":"6F1C2A10-0000-4000-8000-0000000000B2",
       "text":"$monday_words"}
    ]
    JSON
    }

    launch() {
        xcrun simctl terminate "$1" {{bundle_id}} 2>/dev/null || true
        # -batchWindow 300 is the standard window, whatever an earlier run chose. The language asked for, not the Mac's.
        # -skipPermissionPrompt keeps the system's prompts off the screenshots.
        xcrun simctl launch "$1" {{bundle_id}} -mockAuth signedIn -batchWindow 300 -skipPermissionPrompt YES \
            -AppleLanguages "($app_language)" -AppleLocale "$app_locale" > /dev/null
        sleep 4
    }

    # A physical tap: SwiftUI's buttons ignore AXe's simulated one (App/CLAUDE.md). Right after a first boot, AXe can time
    # out reaching the simulator, so it tries a few times. The element type is Button unless a third argument says
    # otherwise: the Account menu's chip is a PopUpButton.
    tap() {
        local attempt
        for attempt in 1 2 3 4 5; do
            if "$axe" tap --label "$2" --element-type "${3:-Button}" --tap-style physical --wait-timeout 10 \
                --udid "$1" > /dev/null; then
                return 0
            fi
            echo "  (tapping $2 failed, try $attempt of 5)" >&2
            sleep 5
        done
        return 1
    }

    # The app's first launch on a new simulator can take longer than launch's pause: wait until the list's account chip
    # shows, so the screenshot isn't a blank launch screen. The UI is read whole before matching: with pipefail, grep -q
    # quitting early would fail the pipe.
    wait_for_list() {
        local attempt ui
        for attempt in $(seq 1 60); do
            ui="$("$axe" describe-ui --udid "$1" 2>/dev/null || true)"
            if [[ "$ui" == *"$chip"* ]]; then
                sleep 1
                return 0
            fi
            sleep 1
        done
        echo "error: the capture list didn't show within a minute." >&2
        return 1
    }

    # The simulator leaves a few black pixels in the top-left corner: cover them with the pixels just to their right.
    shoot() {
        xcrun simctl io "$1" screenshot "$tmp/shot.png" > /dev/null 2>&1
        ffmpeg -hide_banner -loglevel error -y -i "$tmp/shot.png" \
            -filter_complex "split[shot][source];[source]crop=6:6:6:0[patch];[shot][patch]overlay=0:0" \
            -frames:v 1 -update 1 -pix_fmt rgb24 "$2"
    }

    snapshots="AppTests/__Snapshots__"
    # The renders the captions frame. A renamed snapshot test must be renamed here too.
    for render in "$listening" "$saved" WidgetViewTests/dictate.dictate.png WidgetViewTests/snap.snap.png; do
        if [[ ! -f "$snapshots/$render" ]]; then
            echo "error: no $snapshots/$render. Point the recipe at the snapshot that replaced it." >&2
            exit 1
        fi
    done
    draw_pictures
    # App Store Connect's iPhone sizes: 6.9" (iPhone with Dynamic Island, large) and 6.3" (medium), the one it requires.
    for size in "6.9:iPhone 17 Pro Max:1320:2868" "6.3:iPhone 17 Pro:1206:2622"; do
        IFS=: read -r inches model width height <<<"$size"
        dir="$out/$inches-inch"
        mkdir -p "$dir"
        echo "→ $inches\" on $model (${width}×${height})"

        frame "$width" "$height" "$dictate_title" "$dictate_subtitle" \
            "$dir/3-dictate.png" \
            "$snapshots/$listening" 88 1 \
            "$snapshots/$saved" 88 1
        frame "$width" "$height" "$widget_title" "$widget_subtitle" \
            "$dir/4-widget.png" \
            "$snapshots/WidgetViewTests/dictate.dictate.png" 40 0 \
            "$snapshots/WidgetViewTests/snap.snap.png" 40 0

        # Its own simulator per model and worktree, as for tests, so nothing else's state shows.
        udid="$(SIM_DEVICE="$model" just _sim-udid)"
        if [[ "$(xcrun simctl list devices -j | jq -r --arg u "$udid" '.devices[][] | select(.udid == $u) | .state')" != "Booted" ]]; then
            xcrun simctl boot "$udid"
        fi
        xcrun simctl bootstatus "$udid" > /dev/null
        xcrun simctl ui "$udid" appearance light
        # The clock's real time, not 9:41, so it agrees with the list's "Sends at".
        xcrun simctl status_bar "$udid" override --time "$(date +%-I:%M)" --batteryState charged --batteryLevel 100 \
            --cellularBars 4 --wifiBars 3
        xcrun simctl terminate "$udid" {{bundle_id}} 2>/dev/null || true
        xcrun simctl install "$udid" {{app_path}}
        seed "$(xcrun simctl get_app_container "$udid" {{bundle_id}} group.me.southp.buffersnap)" \
            "$(xcrun simctl get_app_container "$udid" {{bundle_id}} data)"

        launch "$udid"
        wait_for_list "$udid"
        shoot "$udid" "$dir/1-captures.png"
        tap "$udid" "$chip" PopUpButton
        tap "$udid" "$guide"
        sleep 2
        shoot "$udid" "$dir/2-guide.png"
        tap "$udid" "$done_button"
        sleep 1
        tap "$udid" "$chip" PopUpButton
        tap "$udid" "$batching"
        sleep 2
        shoot "$udid" "$dir/5-batching.png"
        xcrun simctl terminate "$udid" {{bundle_id}} 2>/dev/null || true
    done
    echo "Saved in $out:"
    find "$out" -name '*.png' | sort | while read -r f; do
        echo "  $f ($(sips -g pixelWidth -g pixelHeight "$f" | awk '/pixel/ {printf "%s ", $2}'))"
    done

# Print every decision in docs/decisions/ as a table, oldest first.
decisions:
    #!/usr/bin/env bash
    set -euo pipefail
    {
        printf 'DATE\tISSUE\tSTATUS\tDECISION\tFILE\n'
        for f in docs/decisions/[0-9]*.md; do
            awk -v file="$(basename "$f")" '
                /^---$/ { fences++; next }
                fences == 1 && $1 == "date:" { date = $2 }
                fences == 1 && $1 == "issue:" { issue = $2 }
                fences == 1 && $1 == "status:" { status = $2 }
                fences >= 2 && /^# / { sub(/^# /, ""); title = $0; exit }
                END { printf "%s\t#%s\t%s\t%s\t%s\n", date, issue, status, title, file }
            ' "$f"
        done | sort -t $'\t' -k1,1 -k2.2n
    } | column -t -s $'\t'

# Delete per-worktree simulators whose worktree no longer exists.
sims-prune:
    #!/usr/bin/env bash
    set -euo pipefail
    live="$(git worktree list --porcelain | sed -n 's/^worktree //p' | xargs -I{} basename {})"
    xcrun simctl list devices -j \
        | jq -r '.devices[][] | select(.name | test(" \\(worktree: .+\\)$")) | "\(.udid)\t\(.name)"' \
        | while IFS=$'\t' read -r udid name; do
            dir="${name##*(worktree: }"
            dir="${dir%)}"
            if grep -qxF "$dir" <<<"$live"; then
                echo "keep    $name"
            else
                xcrun simctl shutdown "$udid" 2>/dev/null || true
                xcrun simctl delete "$udid"
                echo "deleted $name"
            fi
        done

# Remove build output and the generated Xcode project.
clean:
    rm -rf build {{project}}

# NUL-separated list of every Swift file git tracks or would track (so new, uncommitted files count).
# Gitignored paths like build/ and DerivedData are skipped, and new folders need no justfile edit.
_swift-files:
    #!/usr/bin/env bash
    set -euo pipefail
    found=0
    while IFS= read -r -d '' f; do
        # --cached still lists tracked files deleted from the working tree.
        if [[ -f "$f" ]]; then
            printf '%s\0' "$f"
            found=1
        fi
    done < <(git ls-files -z --cached --others --exclude-standard --deduplicate -- '*.swift')
    # An empty list would make swift-format read stdin and hang.
    if [[ "$found" == 0 ]]; then
        echo "error: no Swift files found" >&2
        exit 1
    fi

# Print this checkout's simulator name: SIM_DEVICE, plus the worktree's folder name in a linked worktree.
_sim-name:
    #!/usr/bin/env bash
    set -euo pipefail
    if [[ "$(git rev-parse --path-format=absolute --git-dir)" == "$(git rev-parse --path-format=absolute --git-common-dir)" ]]; then
        echo "{{SIM_DEVICE}}"
    else
        echo "{{SIM_DEVICE}} (worktree: $(basename "$(git rev-parse --show-toplevel)"))"
    fi

# Print the UDID of this checkout's simulator, creating it if missing.
_sim-udid:
    #!/usr/bin/env bash
    set -euo pipefail
    sim_name="$(just _sim-name)"
    runtimes="$(xcrun simctl list runtimes -j)"
    device_type="$(xcrun simctl list devicetypes -j | jq -r --arg name "{{SIM_DEVICE}}" \
        '.devicetypes[] | select(.name == $name) | .identifier')"
    if [[ -z "$device_type" ]]; then
        echo "error: Xcode has no simulator device type named '{{SIM_DEVICE}}'." >&2
        exit 1
    fi
    # The pinned runtime build, if it's installed and runs this device type. Device-specific
    # runtimes (e.g. iOS-27-2-iPhone19-4) only list their own device type, and have their own build.
    runtime_ids="$(jq -r --arg os "{{SIM_OS}}" --arg build "{{SIM_RUNTIME_BUILD}}" --arg type "$device_type" \
        '.runtimes[] | select(.isAvailable and .version == $os and .buildversion == $build)
         | select(any(.supportedDeviceTypes[]; .identifier == $type)) | .identifier' <<<"$runtimes")"
    if [[ -z "$runtime_ids" ]]; then
        echo "error: the pinned iOS {{SIM_OS}} runtime (build {{SIM_RUNTIME_BUILD}}) for '{{SIM_DEVICE}}' isn't installed." >&2
        echo "       Run: xcodebuild -downloadPlatform iOS -buildVersion {{SIM_RUNTIME_BUILD}}" >&2
        exit 1
    fi
    udid="$(xcrun simctl list devices available -j | jq -r --arg name "$sim_name" \
        --argjson runtimes "$(jq -R . <<<"$runtime_ids" | jq -s .)" \
        '[.devices | to_entries[] | select(.key as $k | $runtimes | index($k))
          | .value[] | select(.name == $name) | .udid] | first // empty')"
    if [[ -z "$udid" ]]; then
        runtime="$(head -n1 <<<"$runtime_ids")"
        udid="$(xcrun simctl create "$sim_name" "$device_type" "$runtime")"
        echo "created simulator '$sim_name' on $runtime" >&2
    fi
    echo "$udid"
