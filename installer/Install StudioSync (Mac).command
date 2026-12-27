#!/bin/bash
HERE="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$HERE/install_mac.sh" ]; then bash "$HERE/install_mac.sh"
else curl -fsSL https://github.com/FmsJay/studiosync/raw/v0.74.1/installer/install_mac.sh | bash; fi
echo
read -r -p "Press Return to close this window. " _
