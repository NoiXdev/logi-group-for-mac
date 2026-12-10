#!/bin/zsh
# Baut GroupLab.app (Debug-Spike) und signiert ad hoc.
set -e
cd "$(dirname "$0")"
swift build -c release
APP=build/GroupLab.app
rm -rf $APP && mkdir -p $APP/Contents/MacOS
cp .build/release/GroupLab $APP/Contents/MacOS/
cp Resources/Info.plist $APP/Contents/
codesign --force --sign - $APP
echo "Fertig: $(pwd)/$APP"
