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

runtime=$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
runtimes = [r for r in json.load(sys.stdin)["runtimes"]
            if r["isAvailable"] and r["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-")]
if not runtimes:
    sys.exit("No iOS Simulator runtime installed")
print(max(runtimes, key=lambda r: tuple(map(int, r["version"].split("."))))["identifier"])
')
for revision in before after; do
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

for format in iphone ipad; do
    case "$format" in
        iphone) model="iPhone 17 Pro Max"; expected="1320 2868" ;;
        ipad) model="iPad Pro 13-inch (M5)"; expected="2064 2752" ;;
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
    xcrun simctl status_bar "$device" override --time "9:41" --dataNetwork wifi \
        --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 \
        --batteryState unplugged --batteryLevel 100
    for revision in before after; do
        app="$scratch/$revision/Build/Products/Debug-iphonesimulator/FOLIO.app"
        bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
        xcrun simctl install "$device" "$app"
        for appearance in light dark; do
            xcrun simctl ui "$device" appearance "$appearance"
            xcrun simctl launch "$device" "$bundle" -AppleLanguages '(ru)' -AppleLocale ru_RU
            sleep 5
            png="$output/$revision-$format-$appearance.png"
            xcrun simctl io "$device" screenshot "$png"
            actual=$(sips -g pixelWidth -g pixelHeight "$png" | awk '/pixel(Width|Height)/ {print $2}' | paste -sd ' ' -)
            if [[ "$actual" != "$expected" ]]; then
                echo "$png: $actual, expected $expected" >&2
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
