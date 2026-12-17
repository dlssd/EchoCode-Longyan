#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
dest="$HOME/Library/Application Support/EchoCode"
label=io.github.dlssd.T3Longyan
domain="gui/$(id -u)"
plist="$HOME/Library/LaunchAgents/$label.plist"
mkdir -p "$dest" "$HOME/Library/LaunchAgents"
test -f "$dest/pair"
codesign --verify --strict .build/T3Longyan
if launchctl print "$domain/$label" >/dev/null 2>&1; then launchctl bootout "$domain/$label"; fi
install -m 700 .build/T3Longyan "$dest/T3Longyan"
python3 - "$plist" "$label" "$dest/T3Longyan" <<'PY'
import plistlib,sys
_,path,label,binary=sys.argv
with open(path,'wb') as f:
    plistlib.dump(dict(Label=label,ProgramArguments=[binary],ThrottleInterval=1,
        Sockets=dict(Voice=dict(SockFamily='IPv4',SockType='stream',SockNodeName='127.0.0.1',SockServiceName='49873'))),f)
PY
plutil -lint "$plist"
launchctl bootstrap "$domain" "$plist"
