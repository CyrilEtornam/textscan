#!/usr/bin/env bash
set -euo pipefail
mkdir -p ~/.local/bin
cp textscan.sh ~/.local/bin/textscan
chmod +x ~/.local/bin/textscan
echo "Installed to ~/.local/bin/textscan"
