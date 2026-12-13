# OpenStick Network Wizard

A tiny web UI for setting up the network on [OpenStick](https://github.com/Basistiy/openstick-installer) Debian USB sticks: **LTE**, **Wi-Fi hotspot**, **Wi-Fi client** (with one-click hotspot ⇄ client switching), **USB Ethernet** and **Tailscale exit nodes**. Every setting maps to plain `nmcli` / `tailscale` commands, and the wizard shows you each one as it runs.

Static HTML + one POSIX-shell CGI on `busybox httpd`: a 63 KB release download, about 190 KB installed. It runs as an unprivileged `onw` user whose powers come from a single polkit rule (manage NetworkManager and ModemManager, reboot). There's no root web server, no sudo, and no shell `eval` of request data. See [TUTORIAL.md §10](TUTORIAL.md#10-security-notes).

## Install

### Quick install (about 85 KB download, needs only `curl` and `tar`)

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

![The wizard on a desktop: status, switches and areas on the left, hotspot settings on the right](docs/img/console-desktop.png)

## What you get

One page that answers "am I online?" and lets you act straight away:

- **Status at a glance:** "Online via mobile data", "Wi-Fi needs a sign-in page" or "Offline". It shows the operator, signal, Wi-Fi mode, devices, Tailscale and live upload/download speed, plus an "updated N s ago" marker that warns when the data goes stale.
- **Aim mode:** one huge live number while you position the stick (RSRP in dBm, or signal %), graded Poor/Fair/Good, with "+4 dB better than where you started" and the best reading so far. Full screen on a phone, with a buzz on each new best.
- **Mode switches:** Wi-Fi *Hotspot / Join Wi-Fi / Off* and Mobile data *On / Off*. Hotspot and Off apply on tap; *Join Wi-Fi* opens a scan list and password right under the switch, and the button names the network ("Join “Cafe”").
- **Fits the screen:**
  - **Desktop:** a console. Status, switches and a list of areas stay in a left rail, and one area's settings fill the right.
  - **Phone:** a slim status strip that stays on top, a grid of tiles with live state, and settings in a bottom sheet with Apply always in reach.
  - **Areas:** Hotspot (QR share, password generator, least-busy channel), Mobile data, Tailscale exit nodes (your own or Mullvad), Firewall, Devices, USB Ethernet, System.
  - **Deep links:** `#hotspot`, `#mobile`, `#tailscale`, `#firewall`, `#devices`, `#usb`, `#system` and `#join`. Press **/** or **Ctrl-K** to jump to any setting by keyword ("apn", "forward").
- **Safe changes:**
  - **Before:** the page knows how you're connected, and warns before a change that would cut you off, with *Try for 60 s* or *Apply and keep*.
  - **After:** a bottom bar shows a live countdown with **Keep** / **Undo now**. Failed changes undo themselves.
- **Firewall:** simple modes: *Standard*, *Guest hotspot* (guests get internet but can't manage the stick), *Locked down*, *Custom* and *Off*.
  - **Port forwarding:** to devices on the hotspot or USB, from the internet side and/or **Tailscale**. The page says where a forward is reachable and warns when the carrier's NAT blocks it.
  - **DMZ:** an optional device that receives all other incoming traffic.
  - **Coexistence:** the rules live in their own nftables table, alongside NetworkManager, Docker and Tailscale. Changes get the 60 s undo.
- **Who can reach it:** by default only USB, your tailnet, and the stick's own hotspot, never mobile data or a Wi-Fi network the stick has joined.
- **System:** version, addresses, last change, raw status, diagnostics and reboot.
- **Command Preview:** see, understand and copy the exact commands before anything runs ([below](#see-every-command-before-it-runs)).
- **No dependencies:** one HTML file of about 78 KB, plus a QR encoder and the Command Preview, each loaded only when you use it. No build step, no web fonts.

Command-line helpers:

```sh
sudo onw-wifi ap | client | off | status                 # on the stick
remote/onw-switch openstick client                       # from your laptop, over the tailnet
sudo onw-scene save home; sudo onw-scene load cafe --try 60   # whole setups (examples/onw-scene)
```

## See every command before it runs

The wizard doesn't do anything you couldn't do yourself. Every change is a short list of ordinary `nmcli`, `onw-wifi`, `tailscale` or firewall commands, and the **Command Preview** shows you that list before it runs: each command, what it does in plain words, what every setting means, and how the change would be undone. Press **Show commands** next to any Apply, or tick **Show the commands before every change** to see it every time, including when you tap the mode switches.

So nothing happens to your stick behind your back. And every preview is a small lesson in configuring Linux networking, using your own settings as the example.

<p>
<img src="docs/img/preview-wifi-join.png" width="49%" alt="Command Preview for joining a Wi-Fi network: the new profile, then each step of the onw-wifi helper with an explanation">
<img src="docs/img/preview-lte.png" width="49%" alt="Command Preview for mobile data settings: the onw-lte profile and a table explaining each setting, including the route metric">
</p>

### Learning as you go: from clicking to configuring

The previews are designed to take you from "I pressed a button" to "I can write this myself", one interface at a time:

1. **Use the wizard, and watch.** Make a change you understand, such as renaming the hotspot, and open its preview. Each step says what it does: "Create the profile onw-ap…", "Start onw-ap, waiting up to 30 s…".
2. **Read the settings.** Under each `nmcli connection add`, *What these settings mean* explains every property NetworkManager is given. That's the vocabulary for everything else.
3. **Copy it.** **Copy as script** or **Download .sh** gives you the same steps as a commented shell script. Passwords stay hidden: the script asks you to set `WIFI_PASSWORD` before it runs.
4. **Change one thing and run it yourself** over SSH. The [command templates](docs/command-templates.md) list variations the wizard doesn't offer, with a [safety net](docs/command-templates.md#a-safety-net-for-remote-changes) for changes made over the network.
5. **Keep several setups** and switch between them with scenes, timers or dispatcher scripts: [multiple configurations](docs/multiple-configurations.md).

What each interface teaches:

| Interface | The preview shows you… | Next steps in the templates |
|---|---|---|
| **Wi-Fi** | How a hotspot is a profile with `802-11-wireless.mode ap` and `ipv4.method shared` (DHCP, DNS and NAT for guests). Joining a network is a second profile with a higher `autoconnect-priority`. The *mode* is just which profile may start by itself, which is why it survives reboots. Joining shows each step of `onw-wifi`, including why the hotspot has to stop before the stick can scan. | A fixed address or your own DNS on a joined network, pinning one access point, static DHCP leases for hotspot guests, several known networks that NetworkManager picks between by itself |
| **Mobile data** | The `gsm` profile: APN, roaming (`gsm.home-only`), retry forever (`autoconnect-retries 0`). *Prefer Wi-Fi / Prefer mobile data* is nothing more than a **route metric**: 700 or 50 against Wi-Fi's 600. Lowest wins. | Locking the modem to LTE with `mmcli`, reading RSRP/SINR yourself, one profile per SIM with `gsm.sim-operator-id`, reading `ip route show default` |
| **USB Ethernet** | The three ways a USB link can work, all as `ipv4.method`: `shared` (the stick serves the computer), `manual` (fixed addresses), `auto` (the computer serves the stick). Also why the page warns you: changing the link you're connected through drops you. | Routing a laptop's internet through the stick and back, and scheduling a timed rescue before changing the link you're on |
| **Firewall** | The settings file it saves, and the complete nftables table it will load, line by line. | Editing `/etc/onw/firewall.conf` directly, `onw-firewall show` / `status` / `off` |

<p>
<img src="docs/img/preview-usb-phone.png" width="32%" alt="Command Preview on a phone: USB Ethernet profile settings explained one by one">
<img src="docs/img/phone-home.png" width="32%" alt="The wizard on a phone: status strip, Wi-Fi and mobile data switches, and tiles for each area">
</p>

For a plan without running it, set `DRYRUN=1` in `/etc/onw.conf`: every Apply then shows its preview and stops.

## Docs

- [**How it works**](docs/how-it-works.md): the pieces, what happens when you press Apply, plans and undo, permissions, and where every file lives.
- [**Command templates**](docs/command-templates.md): every wizard setting as a fill-in-the-blanks command, plus advanced variations for Wi-Fi, mobile data, USB, routing, Tailscale and the firewall.
- [**Plan examples**](docs/plan-examples.md): complete real plans, generated from the code.
- [**Multiple configurations**](docs/multiple-configurations.md): scenes (`onw-scene`), several known Wi-Fi networks, scheduled and event-driven switching, backups and fleets.
- [**TUTORIAL.md**](TUTORIAL.md): set up a stick step by step, routing between Wi-Fi and LTE, Tailscale, recovery, and security notes.

## License

[MIT](LICENSE) © 2026 Jonah Duckles
