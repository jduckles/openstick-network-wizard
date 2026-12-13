# Plan examples (generated)

These are the exact plans the wizard builds for some typical changes, produced by running the real API in preview mode against a simulated stick (`scripts/plan-examples.sh`). The simulated stick runs the hotspot, has a saved client network "Cafe Free WiFi", mobile data and USB Ethernet.

Lines starting `# →` are the steps inside a helper script (`onw-wifi`, or the firewall settings file). Passwords show as `"${WIFI_PASSWORD:?}"`: the preview never reveals secrets, and a copied script won't run until you set them.

How to read a plan: [how-it-works.md](how-it-works.md#plans). What each command means: [command-templates.md](command-templates.md).

## Change the hotspot (channel 6) while it runs

Hotspot area → Apply. The old profile is renamed `onw-ap.prev`, not deleted, until you keep the change.

**Runs now**

```sh
nmcli connection delete id onw-ap.prev    # failure ignored
nmcli connection modify id onw-ap connection.id onw-ap.prev connection.autoconnect no
nmcli connection add con-name onw-ap type wifi ifname wlan0 connection.autoconnect yes connection.autoconnect-priority 0 802-11-wireless.ssid Openstick 802-11-wireless.mode ap 802-11-wireless.band bg 802-11-wireless.channel 6 ipv4.method shared ipv4.addresses 192.168.4.1/24 ipv6.method ignore 802-11-wireless-security.key-mgmt wpa-psk 802-11-wireless-security.proto rsn 802-11-wireless-security.pairwise ccmp 802-11-wireless-security.group ccmp 802-11-wireless-security.pmf disable 802-11-wireless-security.psk "${WIFI_PASSWORD:?}"
nmcli --wait 30 connection up id onw-ap
```

**Undo (only if it fails, or you don’t press Keep)**

```sh
nmcli connection delete id onw-ap
nmcli connection modify id onw-ap.prev connection.id onw-ap connection.autoconnect yes
nmcli connection modify uuid 5555 connection.autoconnect yes connection.autoconnect-priority 0
nmcli connection modify uuid 2222 connection.autoconnect no connection.autoconnect-priority 20
nmcli connection modify uuid 1111 connection.autoconnect yes connection.autoconnect-priority 0
nmcli radio wifi on
nmcli --wait 45 connection up id onw-ap
```

**Cleanup (once kept)**

```sh
nmcli connection delete id onw-ap.prev
```

## Join a saved network from hotspot mode

Wi-Fi switch → Join Wi-Fi → Join “Cafe Free WiFi”, with *bring the hotspot back* ticked.

**Runs now**

```sh
nmcli connection delete id onw-client.prev    # failure ignored
nmcli connection modify id onw-client connection.id onw-client.prev connection.autoconnect no
nmcli connection add con-name onw-client type wifi ifname wlan0 connection.autoconnect no connection.autoconnect-priority 20 802-11-wireless.ssid 'Cafe Free WiFi' 802-11-wireless.mode infrastructure ipv4.method auto ipv6.method auto 802-11-wireless-security.key-mgmt wpa-psk 802-11-wireless-security.psk "${WIFI_PASSWORD:?}"
onw-wifi client
    # → nmcli radio wifi on
    # → nmcli connection modify uuid 5555 connection.autoconnect no   # Openstick
    # → nmcli connection modify onw-client connection.autoconnect yes connection.autoconnect-priority 20
    # → nmcli connection modify onw-ap connection.autoconnect no
    # → nmcli connection down onw-ap
    # → # rescan every 2 s, up to 20 s, until "Cafe Free WiFi" shows up
    # → nmcli --wait 45 connection up onw-client
    # → # if joining fails: nmcli --wait 45 connection up onw-ap
    # → nmcli connection modify onw-ap connection.autoconnect yes connection.autoconnect-priority 0
```

**Undo (only if it fails, or you don’t press Keep)**

```sh
nmcli connection delete id onw-client
nmcli connection modify id onw-client.prev connection.id onw-client connection.autoconnect no
nmcli connection modify uuid 5555 connection.autoconnect yes connection.autoconnect-priority 0
nmcli connection modify uuid 2222 connection.autoconnect no connection.autoconnect-priority 20
nmcli connection modify uuid 1111 connection.autoconnect yes connection.autoconnect-priority 0
nmcli radio wifi on
nmcli --wait 45 connection up id onw-ap
```

**Cleanup (once kept)**

```sh
nmcli connection delete id onw-client.prev
```

## Switch Wi-Fi to hotspot

Wi-Fi switch → Hotspot.

**Runs now**

```sh
onw-wifi ap
    # → nmcli radio wifi on
    # → nmcli connection modify uuid 5555 connection.autoconnect no   # Openstick
    # → nmcli connection modify onw-client connection.autoconnect no
    # → nmcli connection modify onw-ap connection.autoconnect yes connection.autoconnect-priority 0
    # → nmcli --wait 45 connection up onw-ap
```

**Undo (only if it fails, or you don’t press Keep)**

```sh
nmcli connection modify uuid 5555 connection.autoconnect yes connection.autoconnect-priority 0
nmcli connection modify uuid 2222 connection.autoconnect no connection.autoconnect-priority 20
nmcli connection modify uuid 1111 connection.autoconnect yes connection.autoconnect-priority 0
nmcli radio wifi on
nmcli --wait 45 connection up id onw-ap
```

## Turn Wi-Fi off

Wi-Fi switch → Off.

**Runs now**

```sh
onw-wifi off
    # → nmcli radio wifi off
```

**Undo (only if it fails, or you don’t press Keep)**

```sh
nmcli connection modify uuid 5555 connection.autoconnect yes connection.autoconnect-priority 0
nmcli connection modify uuid 2222 connection.autoconnect no connection.autoconnect-priority 20
nmcli connection modify uuid 1111 connection.autoconnect yes connection.autoconnect-priority 0
nmcli radio wifi on
nmcli --wait 45 connection up id onw-ap
```

## Mobile data: set an APN, prefer mobile data

Mobile data area → Apply.

**Runs now**

```sh
nmcli radio wwan on
nmcli connection delete id onw-lte.prev    # failure ignored
nmcli connection modify id onw-lte connection.id onw-lte.prev connection.autoconnect no
nmcli connection add con-name onw-lte type gsm ifname '*' connection.autoconnect yes connection.autoconnect-retries 0 gsm.apn internet gsm.home-only yes ipv6.method ignore ipv4.route-metric 50 ipv6.route-metric 50
nmcli --wait 90 connection up id onw-lte
```

**Undo (only if it fails, or you don’t press Keep)**

```sh
nmcli connection delete id onw-lte
nmcli connection modify id onw-lte.prev connection.id onw-lte connection.autoconnect yes
nmcli radio wwan on
nmcli --wait 45 connection up id onw-lte
```

**Cleanup (once kept)**

```sh
nmcli connection delete id onw-lte.prev
```

## Turn mobile data off

Mobile data switch → Off.

**Runs now**

```sh
nmcli connection down id onw-lte    # failure ignored
nmcli radio wwan off
```

**Undo (only if it fails, or you don’t press Keep)**

```sh
nmcli radio wwan on
nmcli --wait 45 connection up id onw-lte
```

## USB Ethernet: share internet with the computer

USB area → Apply.

**Runs now**

```sh
nmcli connection delete id onw-eth.prev    # failure ignored
nmcli connection modify id onw-eth connection.id onw-eth.prev connection.autoconnect no
nmcli connection add con-name onw-eth type ethernet ifname usb0 connection.autoconnect yes ipv4.method shared ipv4.addresses 192.168.5.1/24 ipv6.method ignore
nmcli --wait 30 connection up id onw-eth
```

**Undo (only if it fails, or you don’t press Keep)**

```sh
nmcli connection delete id onw-eth
nmcli connection modify id onw-eth.prev connection.id onw-eth connection.autoconnect yes
nmcli --wait 45 connection up id onw-eth
```

**Cleanup (once kept)**

```sh
nmcli connection delete id onw-eth.prev
```

## Tailscale: use an exit node

Tailscale area → pick a node → Apply.

**Runs now**

```sh
tailscale set --exit-node=100.64.0.7 --exit-node-allow-lan-access=true --advertise-exit-node=false
```

**Undo (only if it fails, or you don’t press Keep)**

```sh
tailscale set --exit-node= --exit-node-allow-lan-access=false --advertise-exit-node=false
```

## Firewall: Guest hotspot, forward a camera

Firewall area → Guest hotspot, one forward → Apply. The root firewall service then loads the nftables table shown by `onw-firewall show`.

**Runs now**

```sh
onw-fwreq /run/onw/fw.new
    # → /etc/onw/firewall.conf: MODE=guest
    # → /etc/onw/firewall.conf: FORWARDS=tcp:8080>192.168.4.50:80
    # → /etc/onw/firewall.conf: FWD_FROM=both
    # → /etc/onw/firewall.conf: DMZ_HOST=
    # → /etc/onw/firewall.conf: ENABLED=yes
    # → /etc/onw/firewall.conf: WAN_SSH=no
    # → /etc/onw/firewall.conf: WAN_PING=yes
    # → /etc/onw/firewall.conf: TAILSCALE_UDP=yes
    # → /etc/onw/firewall.conf: HOTSPOT_ADMIN=no
    # → /etc/onw/firewall.conf: WIFI_CLIENT_IS_WAN=yes
    # → /etc/onw/firewall.conf: OPEN_PORTS=
```

**Undo (only if it fails, or you don’t press Keep)**

```sh
onw-fwreq /run/onw/fw.prev
```
