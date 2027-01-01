#!/bin/bash
TS_DIR="/media/fat/linux/tailscale"
STARTUP="/media/fat/linux/user-startup.sh"
UPDATE_SCRIPT="/media/fat/Scripts/tailscale_update.sh"
START_SCRIPT="/media/fat/Scripts/tailscale_start.sh"
UPDATE_INI="/media/fat/Scripts/tailscale_update.ini"

if [ ! -x "$START_SCRIPT" ]; then
    echo "Error: Could not find tailscale_start.sh next to this script ($START_SCRIPT)."
    exit 1
fi

# Ask whether to check for updates on every boot, starting from the current setting.
# Backing out of the question keeps that setting (off if there isn't one yet).
CURRENT=$(sed -n 's/^[[:space:]]*update_on_boot[[:space:]]*=[[:space:]]*\([A-Za-z]*\).*/\1/p' "$UPDATE_INI" 2>/dev/null | head -n 1)
UPDATE_ON_BOOT="${CURRENT:-false}"
UPDATE_PROMPT="Check for Tailscale updates each time the MiSTer starts?"
if command -v dialog > /dev/null 2>&1; then
    DEFAULT_BUTTON=()
    [ "$CURRENT" = "false" ] && DEFAULT_BUTTON=(--defaultno)
    dialog --backtitle "Tailscale Setup" "${DEFAULT_BUTTON[@]}" --yesno \
        "$UPDATE_PROMPT\n\nUpdates install in the background after Tailscale connects. The connection drops briefly while one is applied.\n\nTo change this later, run this script again or edit tailscale_update.ini." \
        14 60
    case $? in 0) UPDATE_ON_BOOT=true ;; 1) UPDATE_ON_BOOT=false ;; esac
    clear
else
    HINT="Y/n"
    [ "$CURRENT" = "false" ] && HINT="y/N"
    if read -r -p "$UPDATE_PROMPT [$HINT]: " ans; then
        case "$ans" in
            [Yy]*) UPDATE_ON_BOOT=true ;;
            [Nn]*) UPDATE_ON_BOOT=false ;;
            *)     UPDATE_ON_BOOT="${CURRENT:-true}" ;;
        esac
    fi
fi
printf '[Update]\nupdate_on_boot=%s\n' "$UPDATE_ON_BOOT" > "$UPDATE_INI"
echo "Update on startup: $UPDATE_ON_BOOT (saved in $UPDATE_INI)"

# Install Tailscale first if it isn't present yet
if [ ! -x "$TS_DIR/tailscale" ] || [ ! -x "$TS_DIR/tailscaled" ]; then
    echo "Tailscale binaries not found. Installing now..."
    if [ -x "$UPDATE_SCRIPT" ]; then
        "$UPDATE_SCRIPT"
    else
        echo "Error: Could not find tailscale_update.sh next to this script ($UPDATE_SCRIPT)."
        exit 1
    fi
fi

"$START_SCRIPT" --qr || exit 1

echo "Updating boot configuration..."
if [ ! -e "$STARTUP" ]; then
    # Start from MiSTer's own template if it's there
    cp /media/fat/linux/_user-startup.sh "$STARTUP" 2>/dev/null || printf '#!/bin/sh\n\n' > "$STARTUP"
    chmod +x "$STARTUP"
fi
if [ -f "$STARTUP" ]; then
    # Clean out any old Tailscale lines (including ones from older versions of these scripts)
    sed -i -e '/# Tailscale Autostart/d' -e '\|'"$TS_DIR"'/|d' -e '\|tailscale_start.sh|d' "$STARTUP"
fi

# Only add a separating blank line if the file doesn't already end with one
if [ -s "$STARTUP" ] && [ -n "$(tail -n 1 "$STARTUP")" ]; then
    echo "" >> "$STARTUP"
fi
echo "# Tailscale Autostart" >> "$STARTUP"
# Keep this on one line: the cleanup above and tailscale_disable.sh remove it by matching tailscale_start.sh.
# The update script exits right away at boot if update_on_boot is off.
echo "($START_SCRIPT > /dev/null 2>&1; $UPDATE_SCRIPT --boot > /tmp/tailscale_update.log 2>&1) &" >> "$STARTUP"
echo "Added Tailscale to startup process."

echo "Current Tailscale IP:"
"$TS_DIR/tailscale" ip
