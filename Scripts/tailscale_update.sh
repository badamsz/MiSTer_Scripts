#!/bin/bash
# Installs or updates Tailscale. Used by tailscale_enable.sh and, with --boot, by the boot
# sequence (user-startup.sh), where it only runs if tailscale_update.ini has update_on_boot=true.
TS_DIR="/media/fat/linux/tailscale"
START_SCRIPT="/media/fat/Scripts/tailscale_start.sh"
CONFIG_FILE="/media/fat/Scripts/tailscale_update.ini"

# -k ignores cert errors
CURL_OPTS=(-k)
ATTEMPTS=1
if [ "$1" = "--boot" ]; then
    if ! grep -qi '^[[:space:]]*update_on_boot[[:space:]]*=[[:space:]]*true[[:space:]]*$' "$CONFIG_FILE" 2>/dev/null; then
        echo "Update on startup is off ($CONFIG_FILE)."
        exit 0
    fi

    # Nobody is watching at boot, so only accept downloads with a valid certificate.
    # Retry for a while, as the network and clock may not be ready yet.
    CURL_OPTS=(--connect-timeout 10)
    # Certificates installed by the MiSTer Downloader / Update All
    for ca in /media/fat/Scripts/.config/downloader/cacert.pem /etc/ssl/certs/cacert.pem; do
        if [ -s "$ca" ]; then
            CURL_OPTS+=(--cacert "$ca")
            break
        fi
    done
    ATTEMPTS=12
fi

echo "Checking local Tailscale version..."
if [ -f "$TS_DIR/tailscale" ]; then
    LOCAL_VERSION=$($TS_DIR/tailscale version | head -n1)
    echo "Installed version: $LOCAL_VERSION"
else
    LOCAL_VERSION="none"
    echo "Tailscale is not currently installed."
fi

echo "Checking latest stable release..."

# -sL runs silently and follows redirects
# head -n 1 forces ONLY the first match to be kept, avoiding double-matches
# tr forcibly strips any hidden newline or carriage return characters
for ((i = 1; i <= ATTEMPTS; i++)); do
    LATEST_VERSION=$(curl "${CURL_OPTS[@]}" --max-time 30 -sSL https://pkgs.tailscale.com/stable/ | grep -o 'tailscale_[0-9]*\.[0-9]*\.[0-9]*_arm\.tgz' | head -n 1 | cut -d'_' -f2 | tr -d '\r\n')
    [ -n "$LATEST_VERSION" ] && break
    [ "$i" -lt "$ATTEMPTS" ] && sleep 10
done

if [ -z "$LATEST_VERSION" ]; then
    echo "Error: Could not determine the latest version from Tailscale servers."
    exit 1
fi

echo "Latest version:    $LATEST_VERSION"

if [ "$LOCAL_VERSION" == "$LATEST_VERSION" ]; then
    echo "Tailscale is already up to date. Exiting."
    exit 0
fi

echo "Update available! Preparing to update..."

WORK_DIR=$(mktemp -d /tmp/tailscale_update.XXXXXX) || exit 1
trap 'rm -rf "$WORK_DIR"; rm -f "$TS_DIR/tailscale.new" "$TS_DIR/tailscaled.new"' EXIT

echo "Downloading Tailscale v$LATEST_VERSION..."
ARCHIVE="tailscale_${LATEST_VERSION}_arm.tgz"
DOWNLOAD_URL="https://pkgs.tailscale.com/stable/${ARCHIVE}"

if ! curl "${CURL_OPTS[@]}" -f -L -o "$WORK_DIR/$ARCHIVE" "$DOWNLOAD_URL"; then
    echo "Error: Download failed."
    exit 1
fi

# Everything is unpacked and checked next to the installed version before that is touched,
# so a failed update leaves the working install (and connection) alone
echo "Extracting..."
mkdir -p "$TS_DIR"
if ! tar xzf "$WORK_DIR/$ARCHIVE" -C "$WORK_DIR" \
    || ! cp "$WORK_DIR/tailscale_${LATEST_VERSION}_arm/tailscale" "$TS_DIR/tailscale.new" \
    || ! cp "$WORK_DIR/tailscale_${LATEST_VERSION}_arm/tailscaled" "$TS_DIR/tailscaled.new" \
    || ! chmod +x "$TS_DIR/tailscale.new" "$TS_DIR/tailscaled.new" \
    || [ "$("$TS_DIR/tailscale.new" version | head -n1 | tr -d '\r\n')" != "$LATEST_VERSION" ] \
    || [ "$("$TS_DIR/tailscaled.new" --version | head -n1 | tr -d '\r\n')" != "$LATEST_VERSION" ]; then
    echo "Error: The downloaded update is incomplete or doesn't run. Nothing was changed."
    exit 1
fi
sync

WAS_RUNNING=0
if pidof tailscaled > /dev/null; then
    WAS_RUNNING=1
    echo "Tailscale daemon is currently running. Stopping it..."
    killall tailscaled 2>/dev/null
    sleep 2
fi

echo "Installing..."
INSTALLED=1
mv -f "$TS_DIR/tailscale.new" "$TS_DIR/tailscale" && mv -f "$TS_DIR/tailscaled.new" "$TS_DIR/tailscaled" || INSTALLED=0
sync

if [ $INSTALLED -eq 1 ]; then
    echo "Update complete (v$LATEST_VERSION installed)."
else
    echo "Error: Could not install the update."
fi

# Restart the daemon if it was running before we started the update
if [ $WAS_RUNNING -eq 1 ]; then
    echo "Restarting Tailscale..."
    if "$START_SCRIPT"; then
        echo "Tailscale is back online."
        sleep 1
        "$TS_DIR/tailscale" ip
    fi
elif [ $INSTALLED -eq 1 ]; then
    echo "Update finished. Run the Enable script to start Tailscale."
fi

[ $INSTALLED -eq 1 ]
