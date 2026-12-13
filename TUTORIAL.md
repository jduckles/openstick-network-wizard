# OpenStick Network Wizard: setup tutorial

OpenStick Network Wizard is a tiny web configurator for OpenStick (MSM8916 Debian) USB sticks. It covers LTE, the Wi-Fi hotspot, Wi-Fi client mode, switching between them, and the USB Ethernet link. Every setting maps to plain `nmcli` commands, and the configurator shows you each command as it runs.

```
browser ──HTTP+basic auth──▶ busybox httpd ──CGI──▶ api (POSIX sh) ──▶ nmcli / onw-wifi ──▶ NetworkManager
           (USB, hotspot,        ~0.3 MB RAM          checks input,
            or tailnet)                               writes a script,
                                                      runs it in background
```

| File | Size | Goes to |
|---|---|---|
| `www/index.html` | 35 KB (12 KB gzipped) | `/opt/openstick-network-wizard/www/` |
| `www/qr.js` | 4 KB, loaded only when you share the hotspot | `/opt/openstick-network-wizard/www/` |
| `www/cgi-bin/api` | 15 KB | `/opt/openstick-network-wizard/www/cgi-bin/` |
| `sbin/onw-wifi` | 3 KB | `/usr/local/sbin/` (hotspot ⇄ client switcher) |
| `sbin/onw-apply` | 2 KB | `/usr/local/sbin/` (runs changes, auto-revert) |
| `sbin/onw-gate` | 2 KB | `/usr/local/sbin/` (who may talk to the web UI) |
| `sbin/onw-firewall`, `sbin/onw-fwreq` | 8 KB | `/usr/local/sbin/` (firewall: root side, and the web user's request helper) |
| `sbin/onw-doctor`, `www/diag.html`, `www/cgi-bin/diag` | 12 KB | diagnostics report and page |
| `remote/onw-switch` | 2 KB | your laptop (switch over the tailnet without SSH) |
| `LICENSE` | MIT | |
| `install.sh` | 2 KB | run once on the stick |

The only dependency beyond the stock image is `busybox`, which provides the web server.

---

## 1. Install

Plug the stick in. It appears as a USB network adapter, and the stick sits at `192.168.5.1` (on some images `192.168.68.1`). Log in the way the OpenStick docs describe:

```sh
ssh user@192.168.5.1          # password: 1   (root: sudo su, no password)
```

### 1a. Get the stick online (LTE)

The install pulls from GitHub and apt, so bring mobile data up first. Use your carrier's APN, or leave `gsm.apn` out to try automatic lookup:

```sh
sudo nmcli connection add type gsm ifname '*' con-name onw-lte gsm.apn internet
sudo nmcli connection up onw-lte
ping -c 2 github.com
```

(The wizard takes over this `onw-lte` profile later; its Mobile data settings rewrite it with whatever you choose.)

### 1b. Install the wizard

Quickest: download GitHub's source archive, about 50 KB. It needs only `curl` and `tar`, no `git` or `unzip`:

```sh
curl -fL https://github.com/jduckles/openstick-network-wizard/archive/refs/heads/main.tar.gz | tar xz
sudo sh openstick-network-wizard-main/install.sh
rm -rf openstick-network-wizard-main
```

The README also covers installing a fixed version, and checksummed release archives.

Or clone the repository to follow development:

```sh
sudo apt-get install -y git           # if git isn't on the image yet (the release above avoids this)
git clone https://github.com/jduckles/openstick-network-wizard
cd openstick-network-wizard
sudo ./install.sh                     # asks for a web UI password
```

The installer adopts the image's own profiles by renaming them, keeping every setting. A Wi-Fi AP profile (e.g. `hotspot`) becomes `onw-ap`, a Wi-Fi client profile becomes `onw-client`, and a mobile profile (e.g. `lte`) becomes `onw-lte`. That way the wizard shows and controls what's already running instead of starting empty. USB profiles are not touched. Run it again any time with `sudo ./install.sh adopt`, or skip it with `ONW_ADOPT=0`. To undo a rename: `nmcli connection modify onw-ap connection.id hotspot`.

Options: `sudo PORT=8080 ONW_USER=admin ONW_PASS='…' ./install.sh`. Update later with `git pull && sudo ./install.sh`. A re-run keeps the existing web password and port (it says so); pass `ONW_PASS=…` or `PORT=…` to change them, or run `sudo ./install.sh passwd` to be prompted for a new password. Remove with `sudo ./install.sh uninstall`.

**No internet on the stick?** Clone on your computer, then `scp -r openstick-network-wizard user@192.168.5.1:` and run `sudo ./install.sh` on the stick. busybox (the web server) must already be there, or copy its arm64 `.deb` over and `sudo dpkg -i busybox_*.deb`.

### 1c. Install Tailscale (recommended)

```sh
sudo ./install.sh tailscale
```

This runs Tailscale's official installer (`curl -fsSL https://tailscale.com/install.sh | sh`, which adds their apt repository for the stick's Debian release). It turns on IP forwarding so the stick can later act as an exit node, enables `tailscaled`, and runs `tailscale up --hostname openstick --ssh`. It prints a **login URL**: open it on any device and approve the stick. With Tailscale SSH on, `ssh user@openstick` works from anywhere on your tailnet, over LTE.

Unattended (no URL to click): generate an auth key in the Tailscale admin console and run `TS_AUTHKEY=tskey-… sudo ./install.sh tailscale`. `TS_HOSTNAME=…` changes the name. You can also install Tailscale later and log in from the wizard's **Tailscale** area.

Tailscale's own manual steps, if you'd rather not use the helper:

```sh
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up --hostname openstick --ssh
```

### 1d. Open the wizard

Open **http://192.168.5.1/** and sign in as `admin` with your password.

Settings live in `/etc/onw.conf`:

```sh
WIFI_IF=wlan0               # Wi-Fi interface
ETH_IF=usb0                 # default Ethernet interface
TRUST='lo usb* tailscale0'  # interfaces whose clients may use the UI (+ Wi-Fi while it's the hotspot)
TRUST_WIFI_CLIENT=0         # 1 = also trust a Wi-Fi network the stick joined as a client
ALLOW_HOSTS=                # extra host names the UI may be reached by
DRYRUN=0                    # 1 = only show the planned commands, run nothing (good for a first look)
```

## 2. How it manages connections

The configurator owns four NetworkManager profiles and leaves everything else alone, apart from turning off autoconnect on competing profiles:

Existing image profiles are adopted into these names at install (see §1b).

| Profile | What it is |
|---|---|
| `onw-lte` | mobile data (gsm) |
| `onw-ap` | Wi-Fi hotspot |
| `onw-client` | Wi-Fi client (joins another network) |
| `onw-eth` | USB Ethernet (`usb0`) |

Saving a section deletes its profile and recreates it from the form, so the profile always matches what you see. The commands go into a small script in `/run/onw/` that runs in the background. Because of that, a change that cuts your own link (switching Wi-Fi mode, re-addressing `usb0`) still finishes. The page shows each command as it runs, with passwords replaced by `********`.

Leaving a password field blank keeps the saved password.

### Auto-revert (borrowed from OpenWrt's LuCI)

Every section has **Auto-revert in 60 s unless I confirm**, on by default. With it ticked:

1. The API writes the change as three plain command lists: **do**, **undo** (how to put back exactly what it touches: autoconnect flags, radio state, the previously active connection) and **commit** (cleanup once you keep it). A profile being replaced is renamed `onw-ap.prev` rather than deleted, so undo just renames it back.
2. `onw-apply` runs *do*. If any step fails, *undo* runs at once, whether or not auto-revert is ticked, so a change is never left half-applied.
3. If it succeeds, a banner asks **Keep settings?** with a countdown. Press **Keep** (or, if the change moved you, open the new address and press it there). Otherwise the stick puts everything back and reconnects what was up before.

So a typo in the USB address or a wrong APN can't lock you out for good. The Wi-Fi forms untick it for you when you're connected *over that Wi-Fi*, because you couldn't confirm a change that intentionally disconnects you. The page tells you so.

### The page

Everything is one page. It adapts to the screen:

- **Desktop (1000 px and wider):** a console. The left rail holds the status, the mode switches and a list of areas; the right side shows one area's settings at a time.
- **Phone and tablet:** the status shrinks to a strip that stays at the top while you scroll. Areas are tiles showing their live state (e.g. "Standard · 1 forward"). Tapping one opens its settings in a bottom sheet.

Every area has an address you can bookmark or share: `#hotspot`, `#mobile`, `#tailscale`, `#firewall`, `#devices`, `#usb`, `#system`, and `#join`, which opens the Wi-Fi picker. On a keyboard, press **/** or **Ctrl-K** and type a word ("apn", "forward", "password") to jump straight there.

1. **Status:** "Online via mobile data", "Wi-Fi needs a sign-in page", "Connected, no internet", or "Offline". It uses NetworkManager's connectivity check, so it reports real internet access rather than just the presence of a route.
   - **Details:** on desktop it lists mobile operator and signal, Wi-Fi mode and SSID, hotspot devices, your Tailscale IP and live upload/download speed; on a phone the same facts fit on one line. The speed comes from the uplink's byte counters between two status polls.
   - **How you're connected:** a chip says "You're connected via USB", or warns "You're on the hotspot: Wi-Fi changes disconnect you".
   - **Freshness:** the dot at the top says **live** or **N s ago**, turns amber after 12 s without data, and red after 30 s.
2. **Aim** (button beside the status): for finding the best spot for the stick. It polls the modem every 2 s for up to 5 minutes.
   - **The big number:** RSRP in dBm when the modem reports it (closer to zero is stronger), otherwise signal %. It's graded Poor/Fair/Good/Excellent in words.
   - **Trend:** "4 dB better than where you started", plus the best reading so far, bars and SINR.
   - **On a phone:** it fills the screen so you can read it at arm's length, and buzzes on each new best (where the phone supports vibration). Browsers only keep the screen awake on https pages, so over plain http the page tells you to keep it on yourself.
3. **Mode switches:**
   - **Hotspot** and **Off** apply straight away. Hotspot with nothing set up opens the Hotspot settings instead.
   - **Join Wi-Fi** opens a scan list, name and password right under the switch. Pick a network and the button becomes **Join “that network”**. *If it can't be joined, bring the hotspot back* is ticked by default. **Save only** stores it without switching; **Cancel** closes the picker.
   - **Disconnect warning:** if the change would cut the link you're using (e.g. you're on the hotspot), a dialog says so and offers **Try for 60 s** (undone unless someone presses Keep), with *Apply without undo* as a small link.
4. **Settings areas:** each tile shows a summary and a status pill. Each area has its own **Apply**.
   - **Unsaved edits:** the pill turns to *unsaved* and Apply sticks to the bottom of the sheet. Leaving an area with unsaved edits says so in the bottom bar.
   - **Hotspot:** **Apply** while the hotspot is on; **Apply and turn on hotspot** or **Save only** while it's off.
5. **Bottom bar:** says what's being applied (plain text, no animation), then **"New settings are on: … Keep them? Undoing in 42 s"** with **Keep** and **Undo now**. It always ends by saying how the change ended: done, undone (and why), or failed (with advice).
   - **If the page loses contact:** it says whether that was expected, and where to reconnect (hotspot name, USB address, Tailscale).
   - **Opening the page from another device mid-change** shows "A change is waiting for you", so you can Keep it from there.

6. **Show commands** (next to every Apply): the Command Preview lists the exact commands the change will run, explains each one and every setting, shows how it would be undone, and can copy them as a shell script. Tick *Show the commands before every change* to see it every time. More in [docs/how-it-works.md](docs/how-it-works.md) and [docs/command-templates.md](docs/command-templates.md).

Accessibility:
- The mode switches are real radio groups, so they work with a keyboard and screen reader.
- Every field has a linked label, and scan results are buttons with spoken descriptions.
- The status and bottom bar are live regions. The undo countdown is announced at 30 s and 10 s, not every second.
- Signal never relies on colour alone, and animations stop under *reduce motion*.

## 3. LTE

**In the UI:** open **Mobile data** and enter your carrier's APN. Leaving the APN blank asks NetworkManager to look it up from its mobile-broadband database. Add a username, password or SIM PIN only if your carrier or SIM needs them. Then press **Apply**. The *Mobile data* switch turns it on or off.

**The commands it runs:**

```sh
nmcli radio wwan on
nmcli connection add type gsm ifname '*' con-name onw-lte \
  connection.autoconnect yes connection.autoconnect-retries 0 \
  gsm.apn internet gsm.home-only yes ipv6.method ignore
nmcli --wait 90 connection up id onw-lte
```

- `ifname '*'` binds the profile to whichever modem ModemManager finds, rather than a fixed device name.
- `autoconnect-retries 0` means retry forever, which suits a stick that should always come back online.
- `gsm.home-only yes` blocks roaming. *Allow roaming* sets it to `no`.
- With the APN blank, it uses `gsm.auto-config yes` in place of `gsm.apn`.

**Check it:** the status banner shows operator, technology and signal; **Aim** gives detailed live readings. **System** shows the raw status, or use `mmcli -m any` (signal, operator, registration) and `nmcli device`.

**Turn it off:** untick *Mobile data on* and apply (runs `nmcli radio wwan off`).

> Keep LTE on if you manage the stick over your tailnet. It's the link that survives Wi-Fi changes.

## 4. Wi-Fi hotspot

**In the UI:** under *Hotspot*, fill in SSID, a WPA2 password (8–63 characters; **Generate** makes a readable 12-character one like `k7Pq-x3Ma-9tRe`), channel, and the hotspot address (default `192.168.4.1/24`). Then press **Apply and turn on hotspot**, or **Save only** to keep your current Wi-Fi mode.

- **Least busy** picks between channels 1, 6 and 11 (the only ones that don't overlap) using the last scan. It weights nearby access points by signal strength and tells you how many overlap the pick. It needs a scan first (choose **Join Wi-Fi** to run one); scans are thin while the hotspot runs.
- **Share (QR)** shows a standard Wi-Fi QR code (`WIFI:T:WPA;S:…;P:…;;`). Phone cameras join the hotspot straight from it. 

```sh
nmcli connection add type wifi ifname wlan0 con-name onw-ap \
  connection.autoconnect no 802-11-wireless.ssid 'My Stick' \
  802-11-wireless.mode ap 802-11-wireless.band bg 802-11-wireless.channel 6 \
  ipv4.method shared ipv4.addresses 192.168.4.1/24 ipv6.method ignore \
  802-11-wireless-security.key-mgmt wpa-psk 802-11-wireless-security.proto rsn \
  802-11-wireless-security.pairwise ccmp 802-11-wireless-security.group ccmp \
  802-11-wireless-security.pmf disable 802-11-wireless-security.psk 'secret123'
onw-wifi ap
```

- `ipv4.method shared` makes NetworkManager run DHCP and DNS (via dnsmasq) on the hotspot and NAT clients out through whatever uplink is active, normally LTE.
- `band bg`: the stick's Wi-Fi chip (wcn36xx) is 2.4 GHz only, so channels are 1–13.
- WPA2-only AES (`rsn` + `ccmp`), with PMF off, gives the widest client compatibility on this chip.
- *Open* security drops the `802-11-wireless-security.*` options. *Hide network name* adds `802-11-wireless.hidden yes`.

## 5. Wi-Fi client

**In the UI:** choosing **Join Wi-Fi** scans straight away (or press **Scan again**). It lists nearby networks strongest first, with signal bars, security, channel, and "· 3 APs" where several access points share a name. It also marks the network you're **connected** to and the one that's **saved**. Click a network: the name and security fill in and the cursor jumps to the password. For a hidden network, click the *hidden network* row (or just type the name) and tick *Hidden network*. Then press **Join “…”**.

WPA3-only networks are shown greyed out. The client profile uses WPA2/WPA-Personal (`wpa-psk`), which WPA2/WPA3 "transition" networks also accept.

```sh
nmcli connection add type wifi ifname wlan0 con-name onw-client \
  connection.autoconnect no 802-11-wireless.ssid HomeNet \
  802-11-wireless.mode infrastructure ipv4.method auto ipv6.method auto \
  802-11-wireless-security.key-mgmt wpa-psk 802-11-wireless-security.psk 'their-pass'
onw-wifi client
```

Scanning runs `nmcli -t -f SIGNAL,CHAN,SECURITY,SSID device wifi list --rescan yes`. While the hotspot is running the scan can come back empty. Type the SSID yourself in that case.

With both Wi-Fi client and LTE up, which one carries traffic is set by route metrics. See section 6a.

## 6. Switching between hotspot and client

The chip runs one Wi-Fi role at a time, so the stick is either a hotspot **or** a client. Both profiles stay saved, and switching just changes which one is active and which one comes up at boot.

### From the web UI

*Wi-Fi mode* → pick **Hotspot**, **Client** or **Off** → **Switch mode**. The chip next to the title shows the current mode.

### From a shell on the stick (SSH over USB or the tailnet)

```sh
sudo onw-wifi status              # mode, radio, autoconnect flags, wlan0 address
sudo onw-wifi ap                  # hotspot
sudo onw-wifi client              # client, with fallback to hotspot
sudo onw-wifi client --no-fallback
sudo onw-wifi off                 # radio off (stays off after reboot)
```

### What a switch does

`onw-wifi client`:

```sh
nmcli radio wifi on
nmcli connection modify uuid <stock-profile> connection.autoconnect no   # e.g. the image's "Openstick" AP
nmcli connection modify onw-client connection.autoconnect yes connection.autoconnect-priority 20
nmcli connection modify onw-ap     connection.autoconnect yes connection.autoconnect-priority 0   # fallback
nmcli --wait 45 connection up onw-client  ||  nmcli connection up onw-ap
```

`onw-wifi ap`:

```sh
nmcli connection modify onw-client connection.autoconnect no
nmcli connection modify onw-ap connection.autoconnect yes connection.autoconnect-priority 0
nmcli --wait 45 connection up onw-ap
```

The chosen mode survives reboots because it's stored in the profiles' autoconnect flags.

**How the fallback works:** in client mode both profiles autoconnect, and the client has the higher priority. If the client network can't be joined (now, or at boot because it's out of range), the hotspot comes up, so you can still reach the stick over Wi-Fi. NetworkManager won't drop a running hotspot to retry the client on its own. Once the network is back in range, switch to client again or reboot. Use `--no-fallback` (or untick the box) if a stray hotspot would be unwelcome.

### Over the tailnet

This is the "switch Wi-Fi while managing the stick over LTE" setup.

1. Put Tailscale on the stick once: `sudo ./install.sh tailscale` (section 1c).
2. From any machine on your tailnet, open **http://openstick/** (MagicDNS) or `http://100.x.y.z/`. The API accepts requests that arrive on `tailscale0`, USB or Wi-Fi, and refuses requests that come straight in on the LTE interface (`wwan*`/`rmnet*`).
3. Switch from a script on your laptop with `remote/onw-switch`:
   ```sh
   export ONW_PASS='your-web-password'       # or it will ask
   ./onw-switch openstick status
   ./onw-switch openstick client             # join the saved client network (fallback on)
   ./onw-switch openstick ap                 # back to hotspot
   ./onw-switch openstick client-nofallback
   ./onw-switch openstick off
   ```
   Or over Tailscale SSH / plain SSH: `ssh user@openstick sudo onw-wifi client`.

Why this works: the tailnet rides on LTE (or on Wi-Fi client when that's the default route; Tailscale moves over within seconds). So flipping Wi-Fi never cuts your session, as long as LTE is up. If you've turned LTE off and the stick's only uplink is Wi-Fi client, switching to hotspot *will* drop the tailnet. Do it over USB in that case.

Example wrappers if you switch often:

```sh
# ~/bin/stick-home  — at home: join home Wi-Fi to save LTE data
ONW_PASS=$(pass show openstick) onw-switch openstick client
# ~/bin/stick-away  — on the road: share LTE as a hotspot
ONW_PASS=$(pass show openstick) onw-switch openstick ap
```

## 6a. Routing when Wi-Fi client and LTE are both up

Both links stay connected at once. NetworkManager installs a default route for each, and the kernel uses the one with the **lowest metric**:

```
$ ip route
default via 192.168.1.1 dev wlan0 proto dhcp metric 600      ← used
default via 10.44.3.10 dev wwan0 proto static metric 700     ← standby
```

| LTE setting *"When Wi-Fi client and LTE are both connected"* | LTE metric | Effect |
|---|---|---|
| **Prefer Wi-Fi, keep LTE as backup** (default) | 700 (Wi-Fi stays 600) | Internet goes over Wi-Fi; LTE sits connected and idle, saving mobile data |
| **Prefer LTE** | 50 | Internet goes over LTE; Wi-Fi client is only the backup |

```sh
nmcli connection modify onw-lte ipv4.route-metric 700 ipv6.route-metric 700   # prefer Wi-Fi
nmcli connection modify onw-lte ipv4.route-metric 50  ipv6.route-metric 50    # prefer LTE
nmcli connection up onw-lte                                                    # apply
```

What follows from that:

- **Failover is automatic** when a link *goes away*. Walk out of Wi-Fi range and the `wlan0` route disappears, so traffic moves to LTE within seconds. Back in range, NetworkManager rejoins (if client mode is selected) and Wi-Fi takes over again.
- **Wi-Fi joined but no internet** (captive portal, dead upstream) doesn't remove the route, so on its own traffic would black-hole. The installer turns on NetworkManager's **connectivity check** (`/etc/NetworkManager/conf.d/90-onw-connectivity.conf`, a tiny HTTP probe every 2 minutes; skip with `ONW_CONNCHECK=0`). A link that fails the probe has 20000 added to its metric, which pushes it behind LTE until it recovers. `nmcli general connectivity` shows the result.
- **Hotspot and USB clients** are NATed out through whichever default route is winning, so they follow the same preference.
- **Tailscale** follows the winning route too. When the uplink flips, its WireGuard path re-establishes in a few seconds, and your session survives. This is why managing over the tailnet works while you switch Wi-Fi modes.
- **Inbound to the LTE address** (rare on carrier CGNAT) would get replies over Wi-Fi when Wi-Fi is preferred, so it won't work. Use the tailnet for inbound access, not the raw LTE IP.
- The **USB link in "Get internet from this computer" mode** has metric 100, so it beats both when present.
- To see what's actually used for a destination: `ip route get 1.1.1.1`.

## 6b. Tailscale exit nodes

The **Tailscale** area shows whether the stick is connected to your tailnet, its tailnet name, and the exit node in use. Your Tailscale IP is also in the status banner.

**Choosing an exit node:** the list shows every peer that offers itself as an exit node. Your own machines come first, then Mullvad locations with country flags and city if your tailnet has the Mullvad add-on. Offline nodes are greyed out, and there's a filter box. **Suggest best** asks Tailscale (`tailscale exit-node suggest`) and selects its pick. Choose **None** to go straight out the local uplink again. Then **Apply**:

```sh
tailscale set --exit-node=100.90.1.1 --exit-node-allow-lan-access=true --advertise-exit-node=false
tailscale set --exit-node=                       # back to "None"
```

- **Allow LAN access** keeps devices on the hotspot, USB and the Wi-Fi client's LAN reachable directly while all internet traffic goes through the exit node.
- **Auto-revert** works here too. If you don't press *Keep* within 60 s, the previous exit node and settings come back (`tailscale set` with the old values). This protects against picking a node that black-holes traffic.
- **What goes through the exit node:** the stick's own traffic, and (because Tailscale's policy routing also catches forwarded packets) traffic from hotspot and USB clients. Check from a client with a "what is my IP" page. The tailnet itself stays reachable either way.

**Offering the stick as an exit node:** tick *Offer this stick as an exit node* (`tailscale set --advertise-exit-node=true`), then approve it under *Edit route settings* in the Tailscale admin console. Your other devices can then send their internet traffic out through the stick's LTE or Wi-Fi uplink. `install.sh tailscale` already enabled the IP forwarding this needs. A node can't use an exit node and offer one at the same time, so the page untangles the two options for you.

**Not logged in?** It offers **Log in to Tailscale**, which runs `tailscale login`. The approval link appears in the bottom bar's command output; open it on any device.

## 6c. Firewall, port forwarding and DMZ

The **Firewall** area controls what may reach the stick, and what gets passed through to devices behind it.

### Modes

| Mode | From the internet (mobile data, joined Wi-Fi) | Hotspot guests |
|---|---|---|
| **Standard** (default) | blocked, except Tailscale direct connections and ping | internet, plus the wizard and SSH |
| **Guest hotspot** | as Standard | internet only: manage the stick over USB or Tailscale |
| **Locked down** | everything blocked, even ping. Tailscale still works, through its relays | internet only |
| **Custom** | your choice: Tailscale UDP 41641, ping, SSH, extra open ports | your choice |
| **Off** | nothing blocked | everything |

USB and Tailscale can always manage the stick. Replies to the stick's own connections, DHCP and essential ICMP always get through. The page shows Standard, Guest hotspot and Locked down as a switch; Custom and Off are under *More modes*. If you pick a mode that blocks hotspot guests while you're on the hotspot, the page warns you'll be locked out and offers *Try for 60 s*.

| Zone | Interfaces |
|---|---|
| Internet | mobile data (`wwan*`, `rmnet*`, `ppp*`); Wi-Fi while the stick has *joined* a network |
| Hotspot | Wi-Fi while the stick *is* the hotspot |
| Trusted | USB, Tailscale, loopback, Docker |

### Port forwarding

Each forward passes a port on the stick through to a device on the hotspot or USB, and reads as a sentence: **Stick tcp port 8080 to 192.168.4.50 port 80**. The stick port can be a range (6000-6010). Connected devices are offered as targets, and leaving the device port blank keeps the same port. Choose where connections may come from:
- **The internet side:** mobile data, and a Wi-Fi network the stick has joined.
- **Tailscale:** e.g. reach a camera on the hotspot from anywhere on your tailnet, at the stick's Tailscale address. Forwards from Tailscale can't take over the stick's own SSH, wizard or Tailscale ports; the stick refuses such rules.
- **Both.**

Under the list, the page says where each forward can actually be reached. **Most mobile carriers use carrier-grade NAT** (an address in 100.64.0.0/10), and then nothing from the open internet can reach the stick over mobile data. The page says so, and forwards still work from a joined Wi-Fi network and over Tailscale.

### DMZ

**DMZ** sends all *other* incoming traffic from the internet side (TCP and UDP) to one device. Typical uses are a game console or a second router. That device is fully exposed, so use it only for something with its own firewall. The stick keeps the ports it needs itself: DHCP, plus Tailscale, SSH and open ports if allowed. Ping still goes to the stick. The DMZ never applies to Tailscale traffic.

### How it works

- **Own table:** rules live in the nftables table `inet onw`, replaced atomically on each change. Other tables are never touched. (On this image `iptables` is itself the nftables backend: `iptables -L` won't show the wizard's table, but `nft list table inet onw` will.) Debian's `nftables.service` stays disabled, because its default config flushes *all* rules.
- **Forwards and DMZ** are DNAT rules in that table's `prerouting` chain. NetworkManager's hotspot/USB sharing rejects new inbound connections into its subnet, and Docker sets the `FORWARD` policy to `DROP`. So while any forward or DMZ exists, the stick adds one narrow rule to each of those: `ct status dnat accept`, tagged `onw-dnat`, which lets through *only* connections the wizard forwarded. It removes the rule when the last forward goes. The NetworkManager hook re-adds it when sharing restarts.
- **Following the Wi-Fi mode:** a NetworkManager dispatcher hook (`/etc/NetworkManager/dispatcher.d/90-onw-firewall`) re-applies everything when Wi-Fi switches between hotspot and client.
- **Root does the applying:** the web UI runs as `onw`. It writes the request to `/run/onw/fw.req`, and a root-only systemd path unit runs `onw-firewall request`. That parses the request strictly:
  - only known keys are accepted
  - forward targets must be private IPv4 addresses
  - ports and ranges are checked
  - nothing is ever `source`d

  Then it saves `/etc/onw/firewall.conf`, checks the ruleset with `nft -c`, loads it, and reports back. Undo re-requests the previous settings, so the 60 s auto-revert covers the firewall too.

### Over SSH

```sh
sudo onw-firewall status   # mode, settings, live rules with counters (forwards and drops)
sudo onw-firewall show     # the ruleset that would be loaded
sudo onw-firewall off      # emergency: remove all wizard rules now (re-enable: sudo onw-firewall apply)
sudo nano /etc/onw/firewall.conf && sudo onw-firewall apply
```

Config keys: `MODE=off|standard|guest|locked|custom`, the Custom yes/no keys, `OPEN_PORTS="tcp:8080 udp:51820-51830"`, `FORWARDS="tcp:8080>192.168.4.50:80 udp:6000-6010>192.168.4.51"`, `FWD_FROM=internet|tailscale|both` and `DMZ_HOST=192.168.4.50`.

## 7. USB Ethernet (`usb0`)

| Mode | Use it when | Commands |
|---|---|---|
| **Shared** (default) | the stick feeds internet to the computer it's plugged into | `ipv4.method shared ipv4.addresses 192.168.5.1/24` |
| **Static** | a fixed address, no DHCP server (the host must be set statically too) | `ipv4.method manual ipv4.addresses … [ipv4.gateway …] [ipv4.dns …]` |
| **DHCP client** | the stick gets internet from the host computer | `ipv4.method auto` |

```sh
nmcli connection add type ethernet ifname usb0 con-name onw-eth connection.autoconnect yes \
  ipv4.method shared ipv4.addresses 192.168.5.1/24 ipv6.method ignore
nmcli --wait 30 connection up id onw-eth
```

The form only shows the fields that matter for the chosen mode. Applying turns off autoconnect on the image's own profile for that interface, so the two don't fight. If you're connected over USB, the page drops while the link restarts. Reconnect at the new address (the page tells you which). The *Interface* field also accepts other names, e.g. `eth0` for a USB-OTG Ethernet adapter.

## 8. `nmcli` cheat sheet

```sh
nmcli device                                   # what's up
nmcli connection show [--active]               # profiles
nmcli -s -g 802-11-wireless-security.psk connection show onw-ap   # reveal saved Wi-Fi password
nmcli connection up|down id onw-lte
nmcli connection modify onw-ap 802-11-wireless.channel 11 && nmcli connection up onw-ap
nmcli device wifi list --rescan yes
nmcli radio wifi|wwan on|off
mmcli -m any                                   # modem detail; mmcli -m any --signal-get
journalctl -u NetworkManager -f                # live NM log
```

## 9. Recovery

- **Lost the Wi-Fi?** USB still works: `ssh user@192.168.5.1`, then `sudo onw-wifi ap`.
- **Lost USB after an Ethernet change?** Use the hotspot (`192.168.4.1`) or the tailnet, and set Ethernet back to *Shared, 192.168.5.1/24*.
- **Restore the image's stock profiles:** `nmcli connection show` to find their names, then `nmcli connection modify <name> connection.autoconnect yes`, and delete the `onw-*` profiles you don't want (`nmcli connection delete id onw-ap`).
- **Locked out by the firewall?** Over USB or Tailscale (always allowed), or with local SSH: `sudo onw-firewall off`.
- **Nothing works / page empty?** Open **`/diag.html`** (also linked from *System → Diagnostics* and from the "can't reach the API" banner), or run `sudo onw-doctor` over SSH. The page tests every API call from your browser, then runs the stick-side checks through its own small CGI script, so it still works if the main API is broken. Checks are marked PASS/WARN/FAIL with problems listed at the top. **Copy all** / **Download .txt** grab the whole report; MAC addresses and public IPs are masked unless you untick the box. It covers the service and port, an API self-test, profiles, devices, routes, DNS, internet reachability, IP forwarding, and Docker's firewall policy.
- **Forms empty, mode shows "other (hotspot)"?** The image's profiles weren't adopted. Run `sudo ./install.sh adopt`.
- **Hotspot/USB clients get no internet, but the stick does?** If Docker is installed, it sets the firewall's `FORWARD` policy to `DROP`, which blocks NetworkManager's sharing. Allow the shared interfaces through Docker's `DOCKER-USER` chain (`doctor` prints the exact commands).
- **Carrier address starts with 100.64–100.127?** That's carrier-grade NAT space, the same range Tailscale uses. It normally coexists fine. If DNS fails only with Tailscale up, check `doctor`'s DNS section and the carrier's nameservers.
- **A change locked you out?** If auto-revert was on, wait 60 s; the old settings come back on their own.
- **See what happened:** **System** shows the last change's output (also `/run/onw/log`). Web server log: `journalctl -u openstick-network-wizard`.
- **Try changes safely:** set `DRYRUN=1` in `/etc/onw.conf`. The UI then shows exactly which `nmcli` commands it *would* run.

## 10. Security notes

**Privilege model.** The installer creates a system user **`onw`** (no shell, no home) in a group **`netadmin`**. The web server and both CGI scripts run as `onw`, under a locked-down systemd unit: it can bind its port and nothing else, can never gain privileges (`NoNewPrivileges`), and sees the filesystem read-only except its own `/run/onw`. What `netadmin` may do is set by one polkit rule (`/etc/polkit-1/rules.d/50-openstick-network-wizard.rules`): manage NetworkManager and ModemManager, and reboot. Tailscale is told `--operator=onw`, so exit-node changes work without root. There's no sudo and nothing setuid; a bug in the web code can, at worst, change network settings, which the logged-in user could do anyway.

Add yourself to the group to use `nmcli` and `onw-wifi` without sudo: `sudo usermod -aG netadmin $USER` (log in again).

**Who can reach it.**
- **Interface allowlist:** requests are answered only if they arrive on an interface in `TRUST` (default `lo usb* tailscale0`), or on Wi-Fi *while the stick runs the hotspot*.
- **Refused by default:** the LTE uplink, Docker bridges, and any Wi-Fi network the stick has joined as a client. A café's network would otherwise see the login page and could sniff the basic-auth password, since it's plain HTTP. Set `TRUST_WIFI_CLIENT=1` in `/etc/onw.conf` if you trust your home network.
- **DNS-rebinding guard:** the `Host` header must be an IP address, the stick's hostname, `*.ts.net`, `*.local`, or a name in `ALLOW_HOSTS`.

**Login and CSRF.**
- **Login:** HTTP basic auth covers the whole site. The password hash file is readable only by root and `onw`.
- **CSRF:** a per-boot token, which other websites can't read, is required for every change.

**Encryption.** The traffic is plain HTTP, so the network carrying it has to provide the protection. USB is a cable, the tailnet is WireGuard-encrypted, and the hotspot is WPA2. That's why the other networks are refused by default.

**No shell on request data.**
- **Validation:** every value is checked (SSID length, PSK charset, APN, CIDR…).
- **No shell:** changes are stored as tab-separated argument lists, which `onw-apply` runs directly, with no `eval` and no generated scripts. Request fields containing control characters are dropped, so a value can't break that format.
- **Locking:** one change at a time, enforced with `flock`.

**Config.** `/etc/onw.conf` is shell syntax, so every script ignores it unless it's owned by root and not group- or world-writable.

**Secrets.** Passwords never come back in API responses, except the hotspot password for the QR code. They're masked as `********` in logs, and they don't stay on disk outside NetworkManager. `remote/onw-switch` passes your password to curl on stdin, so it never appears in `ps`.

**Firewall.** Inbound traffic from mobile data and joined Wi-Fi is dropped except what you allow (§6c). Root applies firewall changes after validating the web user's request; the web user can't load rules itself.

**Diagnostics.** `/diag.html` runs as `onw`, so it skips firewall checks. Run `sudo onw-doctor` over SSH for the full report.
