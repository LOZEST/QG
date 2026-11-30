#!/bin/bash
# Installe QG Sync : l'agent qui synchronise QG Prépa avec Calendrier et Rappels, en fond.
set -e
cd "$(dirname "$0")"
SUP="$HOME/Library/Application Support/QG Sync"
REPO="$(cd .. && pwd)"
AGENT="$HOME/Library/LaunchAgents/fr.qgprepa.agent.plist"
APP="$HOME/Applications/QG Sync.app"
PB=/usr/libexec/PlistBuddy
LSR=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

echo "1/4  Copie des fichiers…"
mkdir -p "$SUP" "$HOME/Library/LaunchAgents" "$HOME/Applications"
cp qgsync.js qgsync-agent.py qg_notes.py "$SUP/"
cp ../index.html "$SUP/index.html"

echo "2/4  App de secours (lien qgsync://)…"
if [ -d "$APP" ]; then mv "$APP" "$HOME/.Trash/QG Sync $(date +%s).app"; fi
osacompile -o "$APP" "QG Sync.applescript"
cp qgsync.js "$APP/Contents/Resources/qgsync.js"
PL="$APP/Contents/Info.plist"
$PB -c "Set :CFBundleIdentifier fr.qgprepa.sync" "$PL" 2>/dev/null || $PB -c "Add :CFBundleIdentifier string fr.qgprepa.sync" "$PL"
$PB -c "Delete :CFBundleURLTypes" "$PL" 2>/dev/null || true
$PB -c "Add :CFBundleURLTypes array" -c "Add :CFBundleURLTypes:0 dict" -c "Add :CFBundleURLTypes:0:CFBundleURLName string QG Sync" \
    -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes array" -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes:0 string qgsync" "$PL"
codesign --force --deep -s - "$APP" 2>/dev/null
"$LSR" -f "$APP"

echo "3/4  Agent en fond…"
if ! /usr/bin/python3 -c 'import http.server' 2>/dev/null; then
  echo "Python 3 manque. Lance : xcode-select --install  puis relance cet installateur."; exit 1
fi
cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>fr.qgprepa.agent</string>
  <key>ProgramArguments</key><array><string>/usr/bin/python3</string><string>$SUP/qgsync-agent.py</string></array>
  <key>EnvironmentVariables</key><dict><key>QG_REPO</key><string>$REPO</string></dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardErrorPath</key><string>$SUP/agent.log</string>
</dict></plist>
PLIST
launchctl bootout "gui/$(id -u)" "$AGENT" 2>/dev/null || true
sleep 1
launchctl bootstrap "gui/$(id -u)" "$AGENT"
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s http://127.0.0.1:47800/ping >/dev/null && break; sleep 1; done
curl -s http://127.0.0.1:47800/ping >/dev/null || { echo "L'agent ne répond pas. Détails : $SUP/agent.log"; exit 1; }

echo "4/4  Création des calendriers et listes (accepte les accès à Calendrier et Rappels)…"
curl -s -X POST -H 'Content-Type: application/json' \
  -d '{"apple":{"rems":[],"events":[]}}' http://127.0.0.1:47800/sync
echo
echo
echo "QG Sync est installé et tourne en fond."
echo "Ouvre ton site : la synchro se fait toute seule tant qu'il est ouvert."
