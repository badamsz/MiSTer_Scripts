# MiSTer FPGA Scripts

A collection of utility scripts designed to be executed directly from the [MiSTer FPGA](https://github.com/MiSTer-devel/Main_MiSTer/wiki) On-Screen Display (OSD) using a controller, or via the command line over SSH.

## Included Scripts

### Tailscale Management (`tailscale_*.sh`)

This suite of scripts allows you to install, update, and manage a [Tailscale](https://tailscale.com/) node directly on your MiSTer, allowing secure remote access to your devices over your Tailnet.

* `tailscale_update.sh`: Dynamically determines the latest stable ARM release. It checks your local installation and, if a newer version is found, downloads the update and gracefully restarts the daemon without requiring manual intervention.
* `tailscale_enable.sh`: Initializes and brings up the Tailscale daemon in the background. Enables start on boot. Requires registering on first run.
* `tailscale_start.sh`: Starts the Tailscale daemon (auto-detecting TUN support) and connects to your Tailnet for the current session only. Used by the other scripts and at boot.
* `tailscale_disable.sh`: Safely halts the Tailscale daemon and terminates the connection. Disables start on boot.
* **Update on startup:** `tailscale_enable.sh` asks whether to check for updates each time the MiSTer starts. Updates install in the background after Tailscale connects, and the connection drops briefly while one is applied. If a download fails, the installed version is kept. The choice is saved as `update_on_boot=true` or `false` in `/media/fat/Scripts/tailscale_update.ini`; edit that file or run `tailscale_enable.sh` again to change it. The result of the last check is in `/tmp/tailscale_update.log`.

> **⚠️ Important Note on TUN Support**
> The previous stable MiSTer kernel (`5.15.1-MiSTer`) lacks native TUN routing support, meaning Tailscale will default to operating in user-space mode, which dramatically limits its functionality. However, TUN support is now enabled by default in `6.18.38-MiSTer` and newer so Tailscale works well with full native routing.

* If this is a fresh install of Tailscale, run the `tailscale_enable.sh` script via SSH first so you can easily copy and paste the authentication URL into your browser. It will *also* generate a scannable QR code but that is less reliable.
* If you have multiple MiSTers you plan on using with Tailscale, give it a unique tailscale host name in the [Tailscale Console](https://console.tailscale.com/admin/machines)
* You may also want to consider disabling key expiration for this host in the [Tailscale Console](https://console.tailscale.com/admin/machines)

### NetBird Management (`netbird_*.sh`)

These scripts mirror the Tailscale ones for [NetBird](https://netbird.io/), an open source WireGuard-based alternative that can also be self-hosted.

* `netbird_update.sh`: Looks up the latest NetBird release on GitHub. It checks your local installation and, if a newer version is found, downloads the `linux_armv6` build (which runs on the MiSTer's ARMv7 CPU) and restarts the daemon if it was running.
* `netbird_enable.sh`: Installs NetBird if needed, starts the daemon in the background and connects. Enables start on boot. Requires registering on first run.
* `netbird_start.sh`: Starts the NetBird daemon (auto-detecting TUN support, falling back to userspace netstack mode) and connects to your network for the current session only. Used by the other scripts and at boot.
* `netbird_disable.sh`: Disconnects and stops the NetBird daemon. Disables start on boot.
* **Update on startup:** `netbird_enable.sh` asks whether to check for updates each time the MiSTer starts. Updates install in the background after NetBird connects, and the connection drops briefly while one is applied. If a download fails, the installed version is kept. The choice is saved as `update_on_boot=true` or `false` in `/media/fat/Scripts/netbird_update.ini`; edit that file or run `netbird_enable.sh` again to change it. The result of the last check is in `/tmp/netbird_update.log`.

NetBird's binaries and state are kept in `/media/fat/linux/netbird/`. NetBird DNS management is turned off (`--disable-dns`) so it doesn't overwrite the MiSTer's `/etc/resolv.conf`.

* **SSO login:** If this is a fresh install, run `netbird_enable.sh` via SSH first. It prints a login URL that you open in your browser to register the MiSTer.
* **Setup key (no SSH needed):** Alternatively, create a setup key in the [NetBird Dashboard](https://app.netbird.io/setup-keys) and save it as the only contents of `/media/fat/linux/netbird/setup_key`. The scripts will use it to register automatically, so `netbird_enable.sh` can be run straight from the OSD.
* **Self-hosted:** Pass your management server when running the enable or start script over SSH, e.g. `netbird_start.sh --management-url https://netbird.example.com`. NetBird remembers it for later boots.
* As with Tailscale, the TUN note above applies: on older kernels without TUN support, NetBird runs in userspace mode with limited functionality.
* If you have multiple MiSTers you plan on using with NetBird, give it a unique netbird peer name in the [NetBird Peers](https://app.netbird.io/peers) console
* You may also want to consider disabling session expiration for this peer in the [NetBird Peers](https://app.netbird.io/peers) console

### RetroSMB (`retrosmb_*.sh`)

These scripts automate and manage the process of configuring CIFS network mounts to prefer local connections over VPN when connecting to a RetroNAS setup. By mapping these remote shares based selectively your MiSTer can seamlessly load games, BIOS files, and save states directly over local *or* remote networks rather than relying entirely on local SD card storage.

* `retrosmb_dns_helper.sh`: Checks whether the `local_domain` server can be resolved, and falls back to `remote_ip` if not. The lookup is tried up to 5 times, a few seconds apart, as DNS may not be ready right after boot, so falling back takes at least 12 seconds when you're away from home. Sets a local hosts entry with the resolved address, briefly making the root filesystem writable if needed. Can also update `SERVER` in `cifs_mount.ini`, as the MiSTer `cifs_mount.sh` script doesn't currently support hosts resolution. Results are logged to `/var/log/retrosmb_dns_helper.log`.
* `retrosmb_dns_enable.sh`: Enables DNS helper start on boot via `user-startup.sh`. If `retrosmb_dns_helper.ini` doesn't exist yet (or still has the placeholder `remote_ip`), it walks you through creating it from the template.
* `retrosmb_dns_disable.sh`: Disables DNS helper start on boot via `user-startup.sh`

The easiest way to configure the helper is to run `retrosmb_dns_enable.sh` from the OSD. The setup menus work with a controller (D-pad to move, A to select, B to go back):

* **target_host**: Keep the default `retrosmb`, or enter your own name.
* **remote_ip**: Pick your RetroNAS host from a list of your Tailscale or NetBird peers (shown when either is installed and connected), or enter the address manually.
* Values can be entered with an on-screen keypad using just the controller, or typed with a keyboard.

Alternatively, copy or rename the template `_retrosmb_dns_helper.ini` in the `/media/fat/Scripts/` folder and configure it by hand.

```ini
[Network]
target_host=retrosmb
local_domain=retronas
remote_ip=100.x.x.x
network_timeout=60
cifs_ini_file=/media/fat/Scripts/cifs_mount.ini
run_cifs_mount=false
```

* `cifs_ini_file` (optional): The `cifs_mount.ini` whose `SERVER` value is updated with the resolved address.
* `run_cifs_mount` (optional): Set to `true` to have the helper run `cifs_mount.sh` (found next to `cifs_ini_file`) after patching `SERVER`. This guarantees the shares mount with the updated address. If you use this, set `MOUNT_AT_BOOT="false"` in `cifs_mount.ini` so the shares aren't also mounted separately (and possibly earlier, with the old address).

## Installation & Updates

> You do not need to clone this repository to use these scripts.

You can configure the MiSTer Downloader (used by the Update All script) to automatically fetch and keep these scripts up to date alongside your cores and arcade databases.

### Drag and Drop Install

The easiest option is to drag and drop a file onto your SD card.

Download [`downloader_badamsz_MiSTer_Scripts.zip`](https://raw.githubusercontent.com/badamsz/MiSTer_Scripts/db/downloader_badamsz_MiSTer_Scripts.zip)

Then you only need to:

1. Extract `downloader_badamsz_MiSTer_Scripts.ini` from the ZIP.
2. Copy it to the **root of the MiSTer SD card**, next to `downloader.ini`.

That's it.

## Manual INI editing (for Advanced Users)

If you prefer to do it manually instead, you may add the following lines to the bottom of `downloader.ini`:

```ini
[badamsz/MiSTer_Scripts]
db_url = https://raw.githubusercontent.com/badamsz/MiSTer_Scripts/db/db.json.zip
```

This needs to be done just once. After that, whenever you run *downloader* or *update_all* you will install any updated files.

### Installing Only Some Scripts (Filters)

By default every script is installed. To pick which ones you get, add a `filter` line under this repository's section, either in `downloader.ini` or in the drop-in `downloader_badamsz_MiSTer_Scripts.ini`:

```ini
[badamsz/MiSTer_Scripts]
db_url = https://raw.githubusercontent.com/badamsz/MiSTer_Scripts/db/db.json.zip
filter = tailscale retrosmb
```

Available terms: `tailscale`, `retrosmb`, `netbird`.

* Positive terms install **only** what matches: `filter = tailscale` installs just the Tailscale scripts.
* Terms prefixed with `!` exclude: `filter = !netbird` installs everything except the NetBird scripts.
* Keep the filter under `[badamsz/MiSTer_Scripts]`, not `[mister]`, or it will apply to every database.
* Scripts you filter out after installing them are removed on the next run.

See the [Downloader filter docs](https://github.com/MiSTer-devel/Downloader_MiSTer/blob/main/docs/download-filters.md) for the full syntax.
