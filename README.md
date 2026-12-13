# OpenStick Network Wizard

A tiny web UI for setting up the network on [OpenStick](https://github.com/Basistiy/openstick-installer) Debian USB sticks: **LTE**, **Wi-Fi hotspot**, **Wi-Fi client** (with one-click hotspot ⇄ client switching), **USB Ethernet** and **Tailscale exit nodes**. Every setting maps to plain `nmcli` / `tailscale` commands, and the wizard shows you each one as it runs.

Static HTML + one POSIX-shell CGI on `busybox httpd`, about 60 KB in total. It runs as an unprivileged `onw` user whose powers come from a single polkit rule (manage NetworkManager and ModemManager, reboot). There's no root web server, no sudo, and no shell `eval` of request data. See [TUTORIAL.md §10](TUTORIAL.md#10-security-notes).

## Install

### Quick install (about 50 KB download, needs only `curl` and `tar`)

On the stick (`ssh user@192.168.5.1`, password `1`), once it has internet:

```sh
curl -fL https://github.com/jduckles/openstick-network-wizard/archive/refs/heads/main.tar.gz | tar xz
sudo sh openstick-network-wizard-main/install.sh
rm -rf openstick-network-wizard-main        # the installer copied what it needs
```

For a fixed version, use its tag. The folder is named after the version without the "v":

```sh
curl -fL https://github.com/jduckles/openstick-network-wizard/archive/refs/tags/v0.1.0.tar.gz | tar xz
sudo sh openstick-network-wizard-0.1.0/install.sh && rm -rf openstick-network-wizard-0.1.0
```

These are GitHub's automatic source archives, so they always exist for every branch and tag. No `git` or `unzip` is needed.

### Release archives (smallest, with checksums)

Releases on the [releases page](https://github.com/jduckles/openstick-network-wizard/releases) can also carry a trimmed archive with only the installed files (about 40 KB), plus `SHA256SUMS`:

```sh
curl -fLO https://github.com/jduckles/openstick-network-wizard/releases/latest/download/openstick-network-wizard.tar.gz
curl -fLO https://github.com/jduckles/openstick-network-wizard/releases/latest/download/SHA256SUMS
sha256sum --ignore-missing -c SHA256SUMS
tar xzf openstick-network-wizard.tar.gz && sudo sh openstick-network-wizard/install.sh
rm -rf openstick-network-wizard openstick-network-wizard.tar.gz SHA256SUMS
```

`.github/workflows/release.yml` builds and attaches these when a `v*` tag is pushed, or when run by hand from the Actions tab. They're reproducible: `scripts/package.sh vX.Y.Z` on a checkout of the tag gives the same `SHA256SUMS`. A `.zip` is attached too, for computers. On the stick, `unzip` usually isn't installed, so use the `.tar.gz`.

### From git (to follow development)

```sh
git clone https://github.com/jduckles/openstick-network-wizard
cd openstick-network-wizard
sudo ./install.sh              # web password prompt
sudo ./install.sh tailscale    # optional: install Tailscale and log in
```

Open **http://192.168.5.1/** and sign in as `admin`.

It starts at boot: `install.sh` enables the `openstick-network-wizard` systemd service. Your network settings also come back by themselves at boot, because they're stored as NetworkManager autoconnect profiles (and `tailscaled` is enabled). Check with `systemctl status openstick-network-wizard`.

No internet on the stick yet? See [TUTORIAL.md §1](TUTORIAL.md#1-install) for bringing LTE up with one `nmcli` command, or for installing from your computer with `scp`.

The installer **adopts your image's existing profiles**: e.g. `hotspot` → `onw-ap`, `lte` → `onw-lte`, a saved Wi-Fi network → `onw-client`. All their settings are kept, and the wizard manages them from then on. USB profiles are left alone. Skip with `ONW_ADOPT=0`.

Update: download the new release and run its `install.sh`, or `git pull && sudo ./install.sh`. Re-running keeps your web password and port. Change the password with `sudo ./install.sh passwd`. Remove: `sudo ./install.sh uninstall`.

**Something not working?** Open **http://192.168.5.1/diag.html** (or run `sudo onw-doctor`), press **Copy all**, and paste the result into an issue. It checks the service, the API, profiles, routes, DNS, internet, forwarding, and Docker's firewall policy.

## What you get

One page that answers "am I online?" and lets you act straight away:

- **Status at a glance:** "Online via mobile data", "Wi-Fi needs a sign-in page" or "Offline". It shows the operator, signal, Wi-Fi mode, devices, Tailscale and live upload/download speed, plus an "updated N s ago" marker that warns when the data goes stale.
- **Aim mode:** while you position the stick, big live readings of signal %, RSRP and SINR, each graded Good/Fair/Poor, with the best reading so far and whether you're doing better or worse than where you started. Updates every 2 s.
- **Mode switches that apply on tap:** Wi-Fi *Hotspot / Join network / Off* and Mobile data *On / Off*.
- **Expandable cards:**
  - Join a Wi-Fi network (scan list)
  - Hotspot (QR share, password generator, least-busy channel)
  - Mobile data (APN, PIN, roaming, Wi-Fi-vs-mobile preference)
  - USB Ethernet
  - Tailscale exit nodes (your own or Mullvad)
  - Connected devices
- **Safe changes:**
  - **Before:** the page knows how you're connected, and warns before a change that would cut you off, with *Try for 60 s* or *Apply and keep*.
  - **After:** a bottom bar shows a live countdown with **Keep** / **Undo now**. Failed changes undo themselves.
- **Firewall:** simple modes: *Standard*, *Guest hotspot* (guests get internet but can't manage the stick), *Locked down*, *Custom* and *Off*.
  - **Port forwarding:** to devices on the hotspot or USB, from the internet side and/or **Tailscale**. The page says where a forward is reachable and warns when the carrier's NAT blocks it.
  - **DMZ:** an optional device that receives all other incoming traffic.
  - **Coexistence:** the rules live in their own nftables table, alongside NetworkManager, Docker and Tailscale. Changes get the 60 s undo.
- **Who can reach it:** by default only USB, your tailnet, and the stick's own hotspot, never mobile data or a Wi-Fi network the stick has joined.
- **System view:** status, last change, diagnostics and reboot.

Command-line helpers:

```sh
sudo onw-wifi ap | client | off | status                 # on the stick
remote/onw-switch openstick client                       # from your laptop, over the tailnet
```

## Docs

[TUTORIAL.md](TUTORIAL.md) walks through every setting, the `nmcli` commands behind it, routing between Wi-Fi and LTE, Tailscale, recovery, and security notes.

## License

[MIT](LICENSE) © 2026 Jonah Duckles
