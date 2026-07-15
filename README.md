# textscan

Select a region of the screen, extract any text in it via OCR, and get the
result on your clipboard with a desktop notification. No screenshot app, no
phone camera — useful for copying text out of an error dialog, a video frame,
a PDF viewer, or any other app that doesn't let you select text directly.

## How it works

```
drag-select region -> capture screenshot -> preprocess (ImageMagick)
    -> OCR (Tesseract) -> copy to clipboard -> desktop notification
```

1. **Capture** — you drag-select a region of the screen.
2. **Preprocess** — the captured image is grayscaled, upscaled ~300%,
   contrast-normalized, and lightly sharpened with ImageMagick to improve OCR
   accuracy.
3. **OCR** — Tesseract reads the preprocessed image, trying a few page
   segmentation modes until one finds text.
4. **Copy** — the recognized text is copied to your clipboard, trimmed of
   leading/trailing blank lines.
5. **Notify** — a notification shows a preview of the recognized text (the
   full text is always echoed to stdout too, so the tool is pipeable).

## Requirements

| Environment | Packages |
|---|---|
| GNOME (Wayland or X11) | `python3-gi`, `tesseract-ocr`, `imagemagick`, `wl-clipboard` (or `xclip`), `libnotify-bin` |
| Sway / other wlroots compositor | `grim`, `slurp`, `tesseract-ocr`, `imagemagick`, `wl-clipboard`, `libnotify-bin` |
| Other X11 (non-GNOME) | `maim`, `slop`, `tesseract-ocr`, `imagemagick`, `xclip`, `libnotify-bin` |

Debian/Ubuntu install commands:

```bash
# GNOME
sudo apt install python3-gi tesseract-ocr imagemagick wl-clipboard libnotify-bin

# Sway
sudo apt install grim slurp tesseract-ocr imagemagick wl-clipboard libnotify-bin

# Other X11
sudo apt install maim slop tesseract-ocr imagemagick xclip libnotify-bin
```

## Install

```bash
git clone <this-repo-url> textscan
cd textscan
./install.sh
```

This copies `textscan.sh` to `~/.local/bin/textscan` and makes it executable.
Make sure `~/.local/bin` is on your `PATH`.

## Usage

Run `textscan`, then drag-select a region containing text. The recognized
text is copied to your clipboard and echoed to stdout.

For non-English text, set `TESSERACT_LANG`:

```bash
TESSERACT_LANG=eng+fra textscan
```

### Bind it to a keyboard shortcut

**GNOME:**

```bash
gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybindings \
  "['/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/textscan/']"

gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/textscan/ \
  name 'Text Scanner'

gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/textscan/ \
  command 'textscan'

gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/textscan/ \
  binding '<Super><Shift>T'
```

**Sway**, add to your config:

```
bindsym $mod+Shift+t exec textscan
```

## License

TBD
