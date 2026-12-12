# OpenStick Network Wizard

A tiny web UI for setting up the network on [OpenStick](https://github.com/Basistiy/openstick-installer) Debian USB sticks: **LTE**, **Wi-Fi hotspot**, **Wi-Fi client** (with one-click hotspot ⇄ client switching), **USB Ethernet** and **Tailscale exit nodes**. Every setting maps to plain `nmcli` / `tailscale` commands, and the wizard shows you each one as it runs.

Static HTML + one POSIX-shell CGI on `busybox httpd`, about 60 KB in total. It runs as an unprivileged `onw` user whose powers come from a single polkit rule (manage NetworkManager and ModemManager, reboot). There's no root web server, no sudo, and no shell `eval` of request data. See [TUTORIAL.md §10](TUTORIAL.md#10-security-notes).

## Install

On the stick (`ssh user@192.168.5.1`, password `1`), once it has internet:

```sh
git clone https://github.com/jduckles/openstick-network-wizard
cd openstick-network-wizard
sudo ./install.sh              # web UI password prompt
sudo ./install.sh tailscale    # optional: install Tailscale and log in
```

Open **http://192.168.5.1/** and sign in as `admin`.

It starts at boot: `install.sh` enables the `openstick-network-wizard` systemd service. Your network settings also come back by themselves at boot, because they're stored as NetworkManager autoconnect profiles (and `tailscaled` is enabled). Check with `systemctl status openstick-network-wizard`.

No internet on the stick yet? See [TUTORIAL.md §1](TUTORIAL.md#1-install) for bringing LTE up with one `nmcli` command, or for installing from your computer with `scp`.

The installer **adopts your image's existing profiles**: e.g. `hotspot` → `onw-ap`, `lte` → `onw-lte`, a saved Wi-Fi network → `onw-client`. All their settings are kept, and the wizard manages them from then on. USB profiles are left alone. Skip with `ONW_ADOPT=0`.

Update: `git pull && sudo ./install.sh`. Re-running keeps your web password and port. Change the password with `sudo ./install.sh passwd`. Remove: `sudo ./install.sh uninstall`.

**Something not working?** Open **http://192.168.5.1/diag.html** (or run `sudo onw-doctor`), press **Copy all**, and paste the result into an issue. It checks the service, the API, profiles, routes, DNS, internet, forwarding, and Docker's firewall policy.

## What you get

One page that answers "am I online?" and lets you act straight away:

- **Status at a glance:** "Online via mobile data", "Wi-Fi needs a sign-in page" or "Offline". It shows the operator, signal, Wi-Fi mode, devices, Tailscale and live throughput, plus an "updated N s ago" marker that warns when the data goes stale.
- **Signal graphs:**
  - mobile signal (% or RSRP in dBm) and Wi-Fi link quality or hotspot devices, for the last 15 min or 1 h
  - quality bands, gaps where data is missing, and markers where the mode or uplink changed
  - an **Aim** mode with 2-second updates while you position the stick
  - history recorded on the stick by a small sampler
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
