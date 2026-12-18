#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output="$root/build"
name="Agent 额度.app"
architectures=("$(uname -m)")
case "${1:-}" in
    "") ;;
    --universal) architectures=(arm64 x86_64) ;;
    *) printf 'Usage: %s [--universal]\n' "$0" >&2; exit 2 ;;
esac

mkdir -p "$output"
stage="$(mktemp -d "$output/.stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/$name"
extension="$app/Contents/PlugIns/AgentQuotaWidget.appex"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" \
    "$extension/Contents/MacOS" "$extension/Contents/Resources"
cp "$root/Config/App.plist" "$app/Contents/Info.plist"
cp "$root/Config/Widget.plist" "$extension/Contents/Info.plist"
cp "$root/Sources/quota.py" "$app/Contents/Resources/"
cp "$root/Resources/Marks/"*.png "$extension/Contents/Resources/"

app_slices=()
widget_slices=()
for architecture in "${architectures[@]}"; do
    flags=(-target "$architecture-apple-macos15.0" -parse-as-library
        -module-cache-path "$output/module-cache")
    xcrun swiftc "${flags[@]}" "$root/Sources/App.swift" "$root/Sources/WidgetStore.swift" \
        -o "$stage/QuotaCard-$architecture"
    xcrun swiftc "${flags[@]}" -application-extension \
        -Xlinker -e -Xlinker _NSExtensionMain -framework Foundation \
        "$root/Sources/Widget.swift" "$root/Sources/WidgetStore.swift" \
        -o "$stage/AgentQuotaWidget-$architecture"
    app_slices+=("$stage/QuotaCard-$architecture")
    widget_slices+=("$stage/AgentQuotaWidget-$architecture")
done

lipo -create "${app_slices[@]}" -output "$app/Contents/MacOS/QuotaCard"
lipo -create "${widget_slices[@]}" -output "$extension/Contents/MacOS/AgentQuotaWidget"
chmod +x "$app/Contents/MacOS/QuotaCard" "$extension/Contents/MacOS/AgentQuotaWidget"
codesign --force --sign - --timestamp=none --entitlements "$root/Config/Widget.entitlements" "$extension"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
if [[ -e "$output/$name" ]]; then
    backup="$(mktemp -d "$output/previous.XXXXXX")"
    mv "$output/$name" "$backup/"
fi
mv "$app" "$output/$name"
printf '%s\n' "$output/$name"
