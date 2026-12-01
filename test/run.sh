#!/usr/bin/env bash
# Run the dial timer in KOReader's desktop build at Kindle Paperwhite 5 proportions.
#   test/run.sh          window you can click, half size (618x824 at 150 dpi), opens the timer
#   test/run.sh auto     headless: a 3-minute timer, refresh log + screenshots in ko-home/shots
#   test/run.sh kindle   headless: pretends to be a Kindle, checks keep-awake and sleep handling
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
H=$ROOT/ko-home
mkdir -p "$H/plugins" "$H/patches" "$H/shots"
ln -sfn "$ROOT" "$H/plugins/dialtimer.koplugin"
[ -f "$H/settings.reader.lua" ] || cat > "$H/settings.reader.lua" <<SET
return { ["extra_plugin_paths"] = { "$H/plugins" }, ["quickstart_shown_version"] = 999999999, ["color_rendering"] = false, ["home_dir"] = "$H" }
SET
export KO_HOME=$H EMULATE_READER_W=618 EMULATE_READER_H=824 EMULATE_READER_DPI=150
rm -f "$H/patches/"2-dialtimer-*.lua
if [ "${1:-}" = auto ] || [ "${1:-}" = kindle ]; then
    [ "$1" = auto ] && cp "$ROOT/test/2-dialtimer-autotest.lua" "$H/patches/"
    [ "$1" = kindle ] && cp "$ROOT/test/2-dialtimer-kindletest.lua" "$H/patches/"
    export SDL_VIDEO_DRIVER=offscreen SDL_VIDEODRIVER=offscreen
else
    cp "$ROOT/test/2-dialtimer-open.lua" "$H/patches/"
fi
cd "$ROOT/koreader-desktop/lib/koreader" && exec ./luajit reader.lua "$H"
