# Command templates

These are the commands the wizard runs, written as templates you can fill in and run yourself over SSH. Each section shows the wizard's version first, then variations it doesn't offer but NetworkManager does.

For any change, the quickest way to get a template filled in with your own values is the wizard itself: press **Show commands**, then **Copy as script**. [plan-examples.md](plan-examples.md) has complete generated plans, including their undo steps.

- [Before you start](#before-you-start)
- [The safe-change pattern](#the-safe-change-pattern)
- [Wi-Fi hotspot](#wi-fi-hotspot)
- [Joining a Wi-Fi network](#joining-a-wi-fi-network)
- [Switching Wi-Fi modes](#switching-wi-fi-modes)
- [Mobile data (LTE)](#mobile-data-lte)
- [USB Ethernet](#usb-ethernet)
- [Which connection carries the internet](#which-connection-carries-the-internet)
- [Tailscale](#tailscale)
- [Firewall](#firewall)
- [A safety net for remote changes](#a-safety-net-for-remote-changes)

## Before you start

- **Placeholders** look like `<SSID>`. Replace the whole thing, brackets included. Quote values with spaces: `802-11-wireless.ssid 'Cafe Free WiFi'`.
- **Permissions:** run with `sudo`, or join the wizard's group once (`sudo usermod -aG netadmin $USER`, then log in again) and run `nmcli` as yourself.
- **Profiles** are NetworkManager's saved recipes for a connection. The wizard manages four, all named `onw-*`:

  | Profile | Interface | What |
  |---|---|---|
  | `onw-ap` | `wlan0` | The hotspot |
  | `onw-client` | `wlan0` | The Wi-Fi network the stick joins |
  | `onw-lte` | the modem | Mobile data |
  | `onw-eth` | `usb0` | USB Ethernet |

- **Hand edits to `onw-*` profiles last until the next Apply** in that area: the wizard rebuilds the profile from its form. For tweaks you want to keep, either redo them after using the wizard, or put them in a profile with your own name (see [multiple configurations](multiple-configurations.md)).
- **Look before you change:** `nmcli connection show` lists profiles, `nmcli connection show onw-ap` prints every setting of one, and `nmcli device` shows what each interface is doing.

## The safe-change pattern

The wizard never edits a profile in place. It keeps the old one until the new one works:

```sh
P=onw-ap                                             # the profile to replace
nmcli connection delete id "$P.prev" 2>/dev/null     # clear an old leftover
nmcli connection modify id "$P" connection.id "$P.prev" connection.autoconnect no
nmcli connection add con-name "$P" <TYPE AND SETTINGS…>
nmcli --wait 30 connection up id "$P"
# Works?  nmcli connection delete id "$P.prev"
# Not?    nmcli connection delete id "$P"
#         nmcli connection modify id "$P.prev" connection.id "$P" connection.autoconnect yes
#         nmcli connection up id "$P"
```

For a quick one-setting change by hand, `modify` is fine. The change applies the next time the profile starts, hence the `up`:

```sh
nmcli connection modify onw-ap 802-11-wireless.channel 6
nmcli connection up onw-ap
```

## Wi-Fi hotspot

**The wizard's template** (Hotspot → Apply):

```sh
nmcli connection add con-name onw-ap type wifi ifname wlan0 \
  connection.autoconnect yes connection.autoconnect-priority 0 \
  802-11-wireless.ssid '<SSID>' \
  802-11-wireless.mode ap 802-11-wireless.band bg 802-11-wireless.channel <0-13> \
  ipv4.method shared ipv4.addresses <192.168.4.1/24> ipv6.method ignore \
  802-11-wireless-security.key-mgmt wpa-psk \
  802-11-wireless-security.proto rsn \
  802-11-wireless-security.pairwise ccmp 802-11-wireless-security.group ccmp \
  802-11-wireless-security.pmf disable \
  802-11-wireless-security.psk '<PASSWORD, 8-63 characters>'
```

| Setting | Meaning |
|---|---|
| `802-11-wireless.mode ap` | Be an access point, not a client |
| `802-11-wireless.band bg` | 2.4 GHz: the OpenStick radio has no 5 GHz |
| `802-11-wireless.channel` | 1, 6 or 11 don't overlap; 0 lets the driver choose |
| `ipv4.method shared` | NetworkManager runs DHCP and DNS for guests and NATs them to whatever has the internet |
| `ipv4.addresses` | The stick's address on the hotspot; guests get addresses in the same /24 |
| `key-mgmt wpa-psk` + `proto rsn` + `ccmp` | WPA2-Personal with AES only |
| `pmf disable` | Protected management frames off, for older devices |

**Variations:**

```sh
# Open hotspot (no password): leave out every 802-11-wireless-security.* setting.
# Hide the network name:
nmcli connection modify onw-ap 802-11-wireless.hidden yes
# A different guest network, e.g. 10.42.0.1/24:
nmcli connection modify onw-ap ipv4.addresses 10.42.0.1/24
# Limit hotspot bandwidth use: mark it metered so apps that honour it hold back
nmcli connection modify onw-ap connection.metered yes
# Extra DHCP/DNS options for guests (static leases, a different range, local names):
#   NetworkManager's shared mode uses dnsmasq and reads /etc/NetworkManager/dnsmasq-shared.d/*.conf
echo 'dhcp-host=aa:bb:cc:dd:ee:ff,192.168.4.50,camera' | sudo tee /etc/NetworkManager/dnsmasq-shared.d/static.conf
nmcli connection up onw-ap
```

## Joining a Wi-Fi network

**The wizard's template** (Join Wi-Fi):

```sh
nmcli connection add con-name onw-client type wifi ifname wlan0 \
  connection.autoconnect no connection.autoconnect-priority 20 \
  802-11-wireless.ssid '<SSID>' 802-11-wireless.mode infrastructure \
  ipv4.method auto ipv6.method auto \
  802-11-wireless-security.key-mgmt wpa-psk \
  802-11-wireless-security.psk '<PASSWORD>'
onw-wifi client            # switch to it, falling back to the hotspot if it fails
```

For an open network, leave out the two security settings. For a hidden one, add `802-11-wireless.hidden yes`.

**Variations:**

```sh
# Fixed address on the joined network instead of DHCP:
nmcli connection modify onw-client ipv4.method manual \
  ipv4.addresses 192.168.1.50/24 ipv4.gateway 192.168.1.1 ipv4.dns 192.168.1.1
# Keep DHCP but use your own DNS servers:
nmcli connection modify onw-client ipv4.ignore-auto-dns yes ipv4.dns '1.1.1.1 9.9.9.9'
# Stick to one access point when several share a name:
nmcli connection modify onw-client 802-11-wireless.bssid <AA:BB:CC:DD:EE:FF>
# Use the stick's real MAC address (some captive portals and routers need a stable one):
nmcli connection modify onw-client 802-11-wireless.cloned-mac-address permanent
# Tell apps the uplink costs money (a phone hotspot):
nmcli connection modify onw-client connection.metered yes
```

See what's around with `nmcli device wifi list --rescan yes`. Scans are thin while the hotspot runs, because the radio is busy being an access point.

## Switching Wi-Fi modes

`onw-wifi` is the wizard's mode switch, and you can use it directly:

```sh
onw-wifi ap                    # hotspot
onw-wifi client                # join onw-client; hotspot comes back if that fails
onw-wifi client --no-fallback  # join, and stay off the hotspot even if it fails
onw-wifi off                   # radio off
onw-wifi status                # current mode, and both profiles' autoconnect/priority
ONW_DRY=1 onw-wifi client      # print the steps without running them
```

The mode survives reboots because it's stored as each profile's `autoconnect` and priority, not in a file of the wizard's:

| Mode | `onw-client` | `onw-ap` |
|---|---|---|
| Hotspot | autoconnect no | autoconnect yes, priority 0 |
| Client, with fallback | autoconnect yes, priority 20 | autoconnect yes, priority 0 (used when the network is out of range at boot) |
| Client, no fallback | autoconnect yes, priority 20 | autoconnect no |

Switching to client mode stops the hotspot first, because NetworkManager only joins a (non-hidden) network after it has shown up in a scan. `onw-wifi` then rescans for up to 20 s before connecting.

From another computer: `remote/onw-switch <host> ap|client|off|status` drives the same switch through the wizard's API, over USB, the hotspot or Tailscale.

## Mobile data (LTE)

**The wizard's template** (Mobile data → Apply):

```sh
nmcli radio wwan on
nmcli connection add con-name onw-lte type gsm ifname '*' \
  connection.autoconnect yes connection.autoconnect-retries 0 \
  gsm.apn <APN> \
  gsm.home-only yes \
  ipv6.method ignore \
  ipv4.route-metric 700 ipv6.route-metric 700
nmcli --wait 90 connection up id onw-lte
```

| Setting | Meaning |
|---|---|
| `ifname '*'` | Whichever modem appears (quoted so the shell doesn't expand it) |
| `gsm.apn` | Your carrier's APN. Use `gsm.auto-config yes` instead to look it up in NetworkManager's carrier database. |
| `gsm.username`, `gsm.password` | Only if your carrier needs them |
| `gsm.pin` | Only if your SIM has a PIN |
| `gsm.home-only yes` | No data while roaming. `no` allows roaming. |
| `connection.autoconnect-retries 0` | Keep retrying forever after a drop |
| `ipv4.route-metric` | 700 = Wi-Fi preferred; 50 = mobile data preferred ([details](#which-connection-carries-the-internet)) |

Turn it off with `nmcli connection down id onw-lte; nmcli radio wwan off`.

**Variations, with ModemManager (`mmcli`):**

```sh
mmcli -m any                                     # modem, SIM, operator, registration, signal
mmcli -m any --signal-setup=5; mmcli -m any --signal-get   # RSRP/SINR, as Aim shows them
mmcli -m any --set-allowed-modes=4g              # LTE only (no fallback to 3G)
mmcli -m any --set-allowed-modes='3g|4g' --set-preferred-mode=4g
mmcli -i <SIM NUMBER> --pin=<PIN> --disable-pin  # remove the SIM PIN (the SIM number is in mmcli -m any)
```

**Two SIMs or carriers:** make one profile per APN and tie each to its SIM, so the right one starts with whichever SIM is in:

```sh
nmcli connection add con-name lte-work type gsm ifname '*' gsm.apn <APN1> gsm.sim-operator-id <MCCMNC1>
nmcli connection add con-name lte-travel type gsm ifname '*' gsm.apn <APN2> gsm.sim-operator-id <MCCMNC2> gsm.home-only no
```

The wizard turns off `autoconnect` on other mobile profiles when you apply its own settings (undo restores it), so use either the wizard's `onw-lte` or your own profiles, not both.

## USB Ethernet

**The wizard's three templates** (USB → Apply). Pick one:

```sh
# Share the stick's internet with the computer (the default): DHCP + NAT on usb0
nmcli connection add con-name onw-eth type ethernet ifname usb0 connection.autoconnect yes \
  ipv4.method shared ipv4.addresses 192.168.5.1/24 ipv6.method ignore

# Fixed address, no DHCP: the computer must be set up by hand
nmcli connection add con-name onw-eth type ethernet ifname usb0 connection.autoconnect yes \
  ipv4.method manual ipv4.addresses 192.168.5.1/24 ipv6.method ignore \
  ipv4.gateway <OPTIONAL GATEWAY> ipv4.dns <OPTIONAL DNS,…>

# Get the internet FROM the computer (the computer shares its connection)
nmcli connection add con-name onw-eth type ethernet ifname usb0 connection.autoconnect yes \
  ipv4.method auto ipv6.method auto

nmcli --wait 30 connection up id onw-eth
```

Changing USB while you're connected over USB drops your session for a few seconds. Over USB the wizard offers *Try for 60 s*; by hand, use the [safety net](#a-safety-net-for-remote-changes).

## Which connection carries the internet

When several connections have a default route, the lowest **route metric** wins. NetworkManager's defaults, and what the wizard sets:

| Connection | Metric | Notes |
|---|---|---|
| Wi-Fi (joined network) | 600 | NetworkManager default for Wi-Fi |
| Mobile data, "Prefer Wi-Fi" | 700 | Wi-Fi wins when both are up; mobile data takes over when Wi-Fi drops |
| Mobile data, "Prefer mobile data" | 50 | Mobile data wins |
| USB, "Get internet from this computer" | 100 | NetworkManager default for Ethernet: wins over both |

See the result with `ip route show default`. Set any profile's metric with `nmcli connection modify <PROFILE> ipv4.route-metric <N>`, then bring it up again.

The status at the top of the wizard ("Online via mobile data") reads exactly this: the interface on the winning default route.

## Tailscale

The wizard drives Tailscale as its operator (`tailscale set --operator=onw`):

```sh
tailscale set --exit-node=<NODE IP OR NAME> --exit-node-allow-lan-access=<true|false> --advertise-exit-node=false
tailscale set --exit-node=                       # stop using an exit node
tailscale set --advertise-exit-node=true         # offer this stick as an exit node
tailscale exit-node list                         # what's available
tailscale exit-node suggest                      # the "Suggest" button
tailscale login --timeout=180s                   # "Log in to Tailscale"
```

## Firewall

The firewall is configured by one file, `/etc/onw/firewall.conf`, and loaded by `onw-firewall` (root):

```sh
MODE=standard            # off | standard | guest | locked | custom
ENABLED=yes              # custom only; "off" mode sets it to no
WAN_PING=yes             # custom only: answer ping from the internet side
TAILSCALE_UDP=yes        # custom only: allow Tailscale direct connections (UDP 41641)
WAN_SSH=no               # custom only: SSH from the internet side
OPEN_PORTS=              # custom only: e.g. "tcp:8080 udp:51820-51830"
HOTSPOT_ADMIN=yes        # custom only: hotspot guests may reach the wizard and SSH
WIFI_CLIENT_IS_WAN=yes   # custom only: treat a joined Wi-Fi network as the internet
FORWARDS=                # any mode: e.g. "tcp:8080>192.168.4.50:80 udp:3074>192.168.4.60"
FWD_FROM=internet        # internet | tailscale | both
DMZ_HOST=                # any mode: one device that gets all other incoming traffic
```

```sh
sudo nano /etc/onw/firewall.conf
sudo onw-firewall show          # print the nftables rules it would load (nothing changes)
sudo onw-firewall apply         # load them
sudo onw-firewall status        # config, mode and the live rules with packet counters
sudo onw-firewall off           # emergency: remove the rules now (config unchanged)
```

The presets only fix the zone settings; `FORWARDS` and `DMZ_HOST` work in every mode. The full mode table is in [TUTORIAL.md §6c](../TUTORIAL.md).

## A safety net for remote changes

The wizard's 60-second undo is the most useful thing to copy when you change networking over the network. With systemd you can schedule the way back *before* you make the change:

```sh
# 1. Schedule a rescue in 2 minutes: bring the hotspot back
sudo systemd-run --on-active=120 --unit=onw-rescue onw-wifi ap

# 2. Make your change
nmcli connection modify onw-client ipv4.method manual ipv4.addresses 192.168.1.50/24 ipv4.gateway 192.168.1.1
onw-wifi client

# 3. Still connected? Cancel the rescue.
sudo systemctl stop onw-rescue.timer
```

The rescue can be anything you'd type by hand, including a whole saved setup: `sudo systemd-run --on-active=120 --unit=onw-rescue onw-scene load home` (see [multiple configurations](multiple-configurations.md), which also has `onw-scene load <name> --try 60` built in).
