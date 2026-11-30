#!/bin/bash
# Installe « QG Sync » dans ~/Applications : le pont entre QG Prépa et Calendrier / Rappels.
set -e
cd "$(dirname "$0")"
APP="$HOME/Applications/QG Sync.app"
PB=/usr/libexec/PlistBuddy
mkdir -p "$HOME/Applications"
[ -d "$APP" ] && mv "$APP" "$HOME/.Trash/QG Sync $(date +%s).app"
osacompile -l JavaScript -o "$APP" qgsync.js
PL="$APP/Contents/Info.plist"
$PB -c "Set :CFBundleIdentifier fr.qgprepa.sync" "$PL" 2>/dev/null || $PB -c "Add :CFBundleIdentifier string fr.qgprepa.sync" "$PL"
$PB -c "Delete :CFBundleURLTypes" "$PL" 2>/dev/null || true
$PB -c "Add :CFBundleURLTypes array" -c "Add :CFBundleURLTypes:0 dict" -c "Add :CFBundleURLTypes:0:CFBundleURLName string QG Sync" \
    -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes array" -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes:0 string qgsync" "$PL"
$PB -c "Add :NSAppleEventsUsageDescription string 'QG Sync synchronise QG Prépa avec Calendrier et Rappels.'" "$PL" 2>/dev/null || true
$PB -c "Add :LSUIElement bool true" "$PL" 2>/dev/null || true
codesign --force --deep -s - "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP"
echo "QG Sync installé. Ouverture pour autoriser Calendrier et Rappels…"
open "$APP"
