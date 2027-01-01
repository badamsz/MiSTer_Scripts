#!/bin/bash
# Installs or updates NetBird. Used by netbird_enable.sh and, with --boot, by the boot
# sequence (user-startup.sh), where it only runs if netbird_update.ini has update_on_boot=true.
NB_DIR="/media/fat/linux/netbird"
START_SCRIPT="/media/fat/Scripts/netbird_start.sh"
CONFIG_FILE="/media/fat/Scripts/netbird_update.ini"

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

echo "Checking local NetBird version..."
if [ -f "$NB_DIR/netbird" ]; then
    LOCAL_VERSION=$("$NB_DIR/netbird" version | head -n1 | tr -d '\r\n')
    echo "Installed version: $LOCAL_VERSION"
else
    LOCAL_VERSION="none"
    echo "NetBird is not currently installed."
fi

echo "Checking latest stable release..."

# -sI fetches headers only; the "latest" release page redirects to .../tag/vX.Y.Z
# tr forcibly strips any hidden newline or carriage return characters
for ((i = 1; i <= ATTEMPTS; i++)); do
    LATEST_VERSION=$(curl "${CURL_OPTS[@]}" --max-time 30 -sSI https://github.com/netbirdio/netbird/releases/latest | grep -i '^location:' | grep -o 'tag/v[0-9]*\.[0-9]*\.[0-9]*' | head -n 1 | cut -d'v' -f2 | tr -d '\r\n')
    [ -n "$LATEST_VERSION" ] && break
    [ "$i" -lt "$ATTEMPTS" ] && sleep 10
done

if [ -z "$LATEST_VERSION" ]; then
    echo "Error: Could not determine the latest version from GitHub."
    exit 1
fi

echo "Latest version:    $LATEST_VERSION"

if [ "$LOCAL_VERSION" == "$LATEST_VERSION" ]; then
    echo "NetBird is already up to date. Exiting."
    exit 0
fi

echo "Update available! Preparing to update..."

WORK_DIR=$(mktemp -d /tmp/netbird_update.XXXXXX) || exit 1
trap 'rm -rf "$WORK_DIR"; rm -f "$NB_DIR/netbird.new"' EXIT

echo "Downloading NetBird v$LATEST_VERSION..."
# The armv6 build runs on the MiSTer's ARMv7 CPU
ARCHIVE="netbird_${LATEST_VERSION}_linux_armv6.tar.gz"
DOWNLOAD_URL="https://github.com/netbirdio/netbird/releases/download/v${LATEST_VERSION}/${ARCHIVE}"

if ! curl "${CURL_OPTS[@]}" -f -L -o "$WORK_DIR/$ARCHIVE" "$DOWNLOAD_URL"; then
    echo "Error: Download failed."
    exit 1
fi

# Everything is unpacked and checked next to the installed version before that is touched,
# so a failed update leaves the working install (and connection) alone
echo "Extracting..."
mkdir -p "$NB_DIR"
if ! tar xzf "$WORK_DIR/$ARCHIVE" -C "$WORK_DIR" \
    || ! cp "$WORK_DIR/netbird" "$NB_DIR/netbird.new" \
    || ! chmod +x "$NB_DIR/netbird.new" \
    || [ "$("$NB_DIR/netbird.new" version | head -n1 | tr -d '\r\n')" != "$LATEST_VERSION" ]; then
    echo "Error: The downloaded update is incomplete or doesn't run. Nothing was changed."
    exit 1
fi
sync

WAS_RUNNING=0
if pidof netbird > /dev/null; then
    WAS_RUNNING=1
    echo "NetBird daemon is currently running. Stopping it..."
    killall netbird 2>/dev/null
    sleep 2
fi

echo "Installing..."
INSTALLED=1
mv -f "$NB_DIR/netbird.new" "$NB_DIR/netbird" || INSTALLED=0
sync

if [ $INSTALLED -eq 1 ]; then
    echo "Update complete (v$LATEST_VERSION installed)."
else
    echo "Error: Could not install the update."
fi

# Restart the daemon if it was running before we started the update
if [ $WAS_RUNNING -eq 1 ]; then
    echo "Restarting NetBird..."
    if "$START_SCRIPT"; then
        echo "NetBird is back online."
        sleep 1
        "$NB_DIR/netbird" status --ipv4
    fi
elif [ $INSTALLED -eq 1 ]; then
    echo "Update finished. Run the Enable script to start NetBird."
fi

[ $INSTALLED -eq 1 ]
