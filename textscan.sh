#!/usr/bin/env bash
#
# textscan.sh - Select a screen region, extract text via OCR, copy result to clipboard.
#
# Requires (install what's relevant to your setup):
#   GNOME (Wayland or X11): python3-gi (usually preinstalled) tesseract-ocr imagemagick wl-clipboard (or xclip) libnotify-bin
#   Sway/other wlroots compositor: grim slurp tesseract-ocr imagemagick wl-clipboard libnotify-bin
#   Other X11 (non-GNOME): maim slop tesseract-ocr imagemagick xclip libnotify-bin
#
# Language: set TESSERACT_LANG to change the OCR language (default "eng"),
# e.g. TESSERACT_LANG=eng+fra textscan for combined English+French.
#
# Debian/Ubuntu install commands:
#   GNOME:    sudo apt install python3-gi tesseract-ocr imagemagick wl-clipboard libnotify-bin
#   Sway:     sudo apt install grim slurp tesseract-ocr imagemagick wl-clipboard libnotify-bin
#   Other:    sudo apt install maim slop tesseract-ocr imagemagick xclip libnotify-bin

set -euo pipefail

TMP_IMG="$(mktemp --suffix=.png)"
TMP_PRE="$(mktemp --suffix=.png)"
cleanup() { rm -f "$TMP_IMG" "$TMP_PRE"; }
trap cleanup EXIT

notify() {
    if command -v notify-send &>/dev/null; then
        notify-send "Text Scanner" "$1"
    else
        echo "$1"
    fi
}

# --- 1. Capture the selected region ---
SESSION_TYPE="${XDG_SESSION_TYPE:-}"
DESKTOP="${XDG_CURRENT_DESKTOP:-}"

if echo "$DESKTOP" | grep -qi "gnome"; then
    # GNOME's Mutter compositor doesn't support the wlr protocols that
    # grim/slurp depend on, and since GNOME 41 the shell's private
    # org.gnome.Shell.Screenshot D-Bus API rejects non-allowlisted callers
    # with AccessDenied. The sanctioned route is the XDG desktop portal,
    # whose async Response signal must arrive on the same bus connection
    # that made the request - impossible with one-shot gdbus calls, hence
    # the python3/Gio helper. Prefer /usr/bin/python3: the distro python
    # ships python3-gi, while a python3 earlier in PATH may not.
    PYTHON=""
    for cand in /usr/bin/python3 python3; do
        if command -v "$cand" &>/dev/null && "$cand" -c 'import gi' 2>/dev/null; then
            PYTHON="$cand"
            break
        fi
    done
    [ -n "$PYTHON" ] || {
        notify "Missing python3-gi. Install: sudo apt install python3-gi"
        exit 1
    }

    PORTAL_FILE="$("$PYTHON" - <<'PYEOF'
import sys
import gi
from gi.repository import Gio, GLib

bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
sender = bus.get_unique_name()[1:].replace(".", "_")
token = "textscan%u" % GLib.random_int_range(1, 2**31 - 1)
req_path = "/org/freedesktop/portal/desktop/request/%s/%s" % (sender, token)

loop = GLib.MainLoop()
out = {}

def on_response(_bus, _sender, _path, _iface, _signal, params):
    out["code"] = params[0]
    out["results"] = params[1]
    loop.quit()

def subscribe(path):
    bus.signal_subscribe(
        "org.freedesktop.portal.Desktop",
        "org.freedesktop.portal.Request",
        "Response",
        path,
        None,
        Gio.DBusSignalFlags.NONE,
        on_response,
    )

subscribe(req_path)

reply = bus.call_sync(
    "org.freedesktop.portal.Desktop",
    "/org/freedesktop/portal/desktop",
    "org.freedesktop.portal.Screenshot",
    "Screenshot",
    GLib.Variant("(sa{sv})", ("", {
        "handle_token": GLib.Variant("s", token),
        "interactive": GLib.Variant("b", True),
    })),
    GLib.VariantType("(o)"),
    Gio.DBusCallFlags.NONE,
    -1,
    None,
)

# Older portals may return a handle that differs from the predicted path.
if reply[0] != req_path:
    subscribe(reply[0])

GLib.timeout_add_seconds(120, loop.quit)
loop.run()

if out.get("code") != 0 or "uri" not in out.get("results", {}):
    sys.exit(1)

path = Gio.File.new_for_uri(out["results"]["uri"]).get_path()
if not path:
    sys.exit(1)
print(path)
PYEOF
)" || { notify "Selection cancelled."; exit 1; }

    mv -f "$PORTAL_FILE" "$TMP_IMG"
    [ -s "$TMP_IMG" ] || { notify "Screenshot capture failed."; exit 1; }
elif [ "$SESSION_TYPE" = "wayland" ]; then
    command -v grim &>/dev/null && command -v slurp &>/dev/null || {
        notify "Missing grim/slurp. Install: sudo apt install grim slurp"
        exit 1
    }
    grim -g "$(slurp)" "$TMP_IMG" || { notify "Selection cancelled."; exit 1; }
else
    command -v maim &>/dev/null && command -v slop &>/dev/null || {
        notify "Missing maim/slop. Install: sudo apt install maim slop"
        exit 1
    }
    maim -s "$TMP_IMG" || { notify "Selection cancelled."; exit 1; }
fi

# --- 2. Preprocess the image (ImageMagick) ---
MAGICK=""
if command -v magick &>/dev/null; then
    MAGICK="magick"
elif command -v convert &>/dev/null; then
    MAGICK="convert"
fi

if [ -n "$MAGICK" ]; then
    "$MAGICK" "$TMP_IMG" -colorspace Gray -filter Lanczos -resize 300% \
        -normalize -sharpen 0x1 "$TMP_PRE"
else
    cp "$TMP_IMG" "$TMP_PRE"
fi

# --- 3. OCR the image (Tesseract) ---
command -v tesseract &>/dev/null || {
    notify "Missing tesseract. Install: sudo apt install tesseract-ocr"
    exit 1
}

TESS_LANG="${TESSERACT_LANG:-eng}"
RAW_TEXT=""
for psm in 6 11 3; do
    RAW_TEXT="$(tesseract "$TMP_PRE" stdout -l "$TESS_LANG" --psm "$psm" 2>/dev/null || true)"
    [ -n "$(printf '%s' "$RAW_TEXT" | tr -d '[:space:]')" ] && break
done

# Trim leading/trailing blank lines and whitespace without touching
# internal line breaks.
RESULT="$(printf '%s\n' "$RAW_TEXT" | awk '
    { lines[NR] = $0 }
    END {
        first = 1
        last = NR
        while (first <= last && lines[first] ~ /^[[:space:]]*$/) first++
        while (last >= first && lines[last] ~ /^[[:space:]]*$/) last--
        for (i = first; i <= last; i++) print lines[i]
    }
')"

if [ -z "$RESULT" ]; then
    notify "No text found in the selected area."
    exit 1
fi

# --- 4. Copy to clipboard ---
if [ "$SESSION_TYPE" = "wayland" ] && command -v wl-copy &>/dev/null; then
    printf '%s' "$RESULT" | wl-copy
elif command -v xclip &>/dev/null; then
    printf '%s' "$RESULT" | xclip -selection clipboard
else
    notify "Clipboard tool not found (wl-copy/xclip)."
fi

# --- 5. Notify with a preview, echo full result to stdout ---
CHAR_COUNT=${#RESULT}
if [ "$CHAR_COUNT" -gt 200 ]; then
    PREVIEW="${RESULT:0:200}… ($CHAR_COUNT characters copied)"
else
    PREVIEW="Copied to clipboard: $RESULT"
fi
notify "$PREVIEW"

echo "$RESULT"
