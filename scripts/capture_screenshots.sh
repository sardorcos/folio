#!/usr/bin/env bash
# Run with Xcode 26+ and the matching iOS Simulator runtime installed.
set -euo pipefail

if [[ $# -ne 3 ]]; then
    echo "Usage: $0 <before checkout> <after checkout> <output directory>" >&2
    exit 2
fi
before=$(cd "$1" && pwd)
after=$(cd "$2" && pwd)
mkdir -p "$3"
output=$(cd "$3" && pwd)
scratch=$(mktemp -d)
device=
cleanup() {
    if [[ -n "$device" ]]; then
        xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
        xcrun simctl delete "$device" || true
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT

sdk_version=$(xcrun --sdk iphonesimulator --show-sdk-version)
runtime=$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
for runtime in json.load(sys.stdin)["runtimes"]:
    if (runtime["isAvailable"] and runtime["version"] == sys.argv[1]
            and runtime["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-")):
        print(runtime["identifier"])
        break
else:
    sys.exit(f"Missing iOS Simulator runtime for SDK {sys.argv[1]}")
' "$sdk_version")
revisions=(before after)
if [[ "${FOLIO_SCREENSHOT_CURRENT_ONLY:-0}" == 1 ]]; then
    revisions=(after)
fi
for revision in "${revisions[@]}"; do
    checkout=$before
    if [[ "$revision" == after ]]; then checkout=$after; fi
    git -C "$checkout" rev-parse HEAD > "$output/$revision.commit"
    xcodebuild -project "$checkout/FOLIO.xcodeproj" -scheme FOLIO -configuration Debug \
        -destination 'generic/platform=iOS Simulator' -derivedDataPath "$scratch/$revision" \
        CODE_SIGNING_ALLOWED=NO build > "$output/$revision-build.log" 2>&1 || {
        tail -80 "$output/$revision-build.log" >&2
        exit 1
    }
done

formats=(iphone ipad)
if [[ -n "${FOLIO_SCREENSHOT_FORMAT:-}" ]]; then
    formats=("$FOLIO_SCREENSHOT_FORMAT")
fi
for format in "${formats[@]}"; do
    case "$format" in
        iphone) model="iPhone 17 Pro Max"; expected="1320 2868" ;;
        iphone-medium) model="iPhone 17 Pro"; expected="1206 2622" ;;
        ipad) model="iPad Pro 13-inch (M5)"; expected="2064 2752" ;;
        *) echo "Unsupported screenshot format: $format" >&2; exit 2 ;;
    esac
    device_type=$(xcrun simctl list devicetypes -j | python3 -c '
import json, sys
for device in json.load(sys.stdin)["devicetypes"]:
    if device["name"] == sys.argv[1]:
        print(device["identifier"])
        break
else:
    sys.exit("Device type missing: " + sys.argv[1])
' "$model")
    device=$(xcrun simctl create "FOLIO $format" "$device_type" "$runtime")
    xcrun simctl boot "$device"
    xcrun simctl bootstatus "$device" -b
    open -a "$(xcode-select -p)/Applications/Simulator.app"
    xcrun simctl status_bar "$device" override --time "9:41" --dataNetwork wifi \
        --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 \
        --batteryLevel 100
    for revision in "${revisions[@]}"; do
        app="$scratch/$revision/Build/Products/Debug-iphonesimulator/FOLIO.app"
        bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
        xcrun simctl install "$device" "$app"
        for appearance in light dark; do
            xcrun simctl ui "$device" appearance "$appearance"
            xcrun simctl launch "$device" "$bundle" -AppleLanguages '(ru)' -AppleLocale ru_RU
            sleep 5
            screenshot="$output/$revision-$format-$appearance.jpg"
            xcrun simctl io "$device" screenshot --type=jpeg "$screenshot"
            actual=$(sips -g pixelWidth -g pixelHeight "$screenshot" | awk '/pixel(Width|Height)/ {print $2}' | paste -sd ' ' -)
            if [[ "$actual" != "$expected" ]]; then
                echo "$screenshot: $actual, expected $expected" >&2
                exit 1
            fi
            if [[ "$(sips -g hasAlpha "$screenshot" | awk '/hasAlpha/ {print $2}')" != no ]]; then
                echo "$screenshot: expected an image without an alpha channel" >&2
                exit 1
            fi
            xcrun simctl terminate "$device" "$bundle"
        done
        xcrun simctl uninstall "$device" "$bundle"
    done
    xcrun simctl shutdown "$device"
    xcrun simctl delete "$device"
    device=
done
