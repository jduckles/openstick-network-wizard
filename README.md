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

- **Overview:** active uplink, LTE signal and operator, Wi-Fi mode, connected devices.
- **Wi-Fi:**
  - pick a network from a scan list (signal bars, security, channel)
  - hotspot with a QR code to share, a password generator and a least-busy channel picker
  - hotspot ⇄ client switching, with automatic fallback to the hotspot
- **LTE:** APN, PIN, roaming, and *prefer Wi-Fi* vs *prefer LTE* when both are up.
- **Ethernet:** share internet with the host, static address, or get internet from the host.
- **Tailscale:** pick an exit node (your own or Mullvad), suggest the best one, allow LAN access, or offer the stick as an exit node.
- **Auto-revert (as in OpenWrt LuCI):** a change that cuts you off undoes itself after 60 s unless you confirm it. Failed changes always undo themselves.
- **Who can reach it:** only USB, your tailnet, and the stick's own hotspot by default, never LTE or a Wi-Fi network the stick has joined.

Command-line helpers:

```sh
sudo onw-wifi ap | client | off | status                 # on the stick
remote/onw-switch openstick client                       # from your laptop, over the tailnet
```

## Docs

[TUTORIAL.md](TUTORIAL.md) walks through every setting, the `nmcli` commands behind it, routing between Wi-Fi and LTE, Tailscale, recovery, and security notes.

## License

[MIT](LICENSE) © 2026 Jonah Duckles
