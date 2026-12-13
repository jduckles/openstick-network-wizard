# Managing several configurations

A stick that travels needs different setups: hotspot at a café, join the home network, mobile data only when there's no Wi-Fi, a camera forwarded at the bach. This page covers the ways to keep several configurations and switch between them, from built in to fully scripted.

| Approach | Good for | Needs |
|---|---|---|
| [1. The built-in hotspot/client pair](#1-the-built-in-hotspotclient-pair) | One network you join, hotspot otherwise | Nothing |
| [2. Scenes with `onw-scene`](#2-scenes-with-onw-scene) | Whole setups you switch between by name | `examples/onw-scene` |
| [3. Several known Wi-Fi networks](#3-several-known-wi-fi-networks) | Joining whichever known network is in range | Hand-made profiles |
| [4. Switching automatically](#4-switching-automatically) | Time-of-day, or "when USB is plugged in" | systemd or a dispatcher script |
| [5. Keeping configurations safe](#5-keeping-configurations-safe) | History, backups, many sticks | git or etckeeper, scp, Ansible |

First, what a "configuration" is here. Everything the wizard sets lives in:

- four NetworkManager profiles: `onw-ap`, `onw-client`, `onw-lte`, `onw-eth`, stored as keyfiles in `/etc/NetworkManager/system-connections/`
- the firewall file, `/etc/onw/firewall.conf`
- which Wi-Fi mode is active, and whether mobile data is on: stored as each profile's `autoconnect` and priority

Copy those and you've copied the setup. That's all the approaches below do.

## 1. The built-in hotspot/client pair

The wizard always keeps two Wi-Fi configurations: the hotspot (`onw-ap`) and one network to join (`onw-client`). Switching between them doesn't touch their settings:

- in the UI: the Wi-Fi switch, **Hotspot / Join Wi-Fi / Off**
- over SSH: `onw-wifi ap`, `onw-wifi client`, `onw-wifi off`
- from another machine: `remote/onw-switch <host> client` (over USB, the hotspot or Tailscale)

With *bring the hotspot back* ticked, the hotspot is also the boot-time fallback when the joined network is out of range. For one regular network, that's often all you need.

## 2. Scenes with `onw-scene`

`examples/onw-scene` is a small script (about 130 lines of shell, in this repository) that saves the whole setup under a name and loads it again later:

```sh
sudo install -m 755 examples/onw-scene /usr/local/sbin/

# set the stick up for home in the wizard, then:
sudo onw-scene save home
# set it up for the café (join their Wi-Fi, Guest hotspot firewall…), then:
sudo onw-scene save cafe

sudo onw-scene list
sudo onw-scene show cafe              # what's in it; passwords hidden
sudo onw-scene diff home              # what would change if you loaded it
sudo onw-scene load home              # switch
sudo onw-scene load cafe --try 60     # switch, and switch back in 60 s…
sudo onw-scene keep                   # …unless you say so
```

**What it saves**, in `/etc/onw/scenes/<name>/` (root-only, because the keyfiles hold Wi-Fi passwords):

| File | From |
|---|---|
| `onw-ap.nmconnection` … `onw-eth.nmconnection` | The keyfiles behind the wizard's profiles |
| `firewall.conf` | `/etc/onw/firewall.conf` |
| `state` | `WIFI_MODE=ap\|client\|off` and `MOBILE_DATA=on\|off` |

**What loading does.** It prints every command as it runs, all of them ones you've met in the [command templates](command-templates.md):

```
+ nmcli connection delete id onw-client
+ install -m 600 /etc/onw/scenes/cafe/onw-client.nmconnection /etc/NetworkManager/system-connections/onw-client.nmconnection
+ nmcli connection load /etc/NetworkManager/system-connections/onw-client.nmconnection
+ install -m 644 /etc/onw/scenes/cafe/firewall.conf /etc/onw/firewall.conf
+ onw-firewall apply
+ nmcli radio wwan on
+ nmcli --wait 90 connection up id onw-lte
+ onw-wifi client
```

`--try` first saves the current setup as the scene `_before`, then starts a timer that loads `_before` unless you run `onw-scene keep`. It's the wizard's *Try for 60 s*, for whole setups. `onw-scene` also refuses to run while the wizard is applying a change, by taking the same lock.

The wizard keeps working normally after a scene loads: it just sees the profiles it already knows, with different settings. Edit a scene by loading it, changing things in the wizard, and saving it again under the same name.

## 3. Several known Wi-Fi networks

NetworkManager can remember many networks and join the best one in range by itself. The wizard keeps one (`onw-client`), but you can add more by hand:

```sh
nmcli connection add con-name onw-net-home type wifi ifname wlan0 \
  802-11-wireless.ssid '<HOME SSID>' 802-11-wireless-security.key-mgmt wpa-psk \
  802-11-wireless-security.psk '<PASSWORD>' \
  connection.autoconnect yes connection.autoconnect-priority 10
nmcli connection add con-name onw-net-office … connection.autoconnect-priority 5
```

How this behaves:

- **The `onw-` prefix matters.** When you switch modes, `onw-wifi` turns off `autoconnect` on Wi-Fi profiles that aren't named `onw-*`, so they don't fight the hotspot. Profiles named `onw-net-*` are left alone.
- **At boot and when the Wi-Fi drops,** NetworkManager picks the highest-priority profile whose network is in range: `onw-client` (20), then your networks (10, 5), then the hotspot (0) as the fallback.
- **They also apply in hotspot mode.** `onw-wifi ap` turns off only `onw-client`, so after a reboot near home the stick joins home rather than running the hotspot. To pause one: `nmcli connection modify onw-net-home connection.autoconnect no`.
- **The wizard shows the mode as "other (onw-net-home)"** while one of these is active, and leaves it alone. The Wi-Fi switch still works.

If that's more automatic than you want, use scenes instead: one `onw-client` per scene, and you decide when to switch.

## 4. Switching automatically

**On a schedule** (a systemd timer, here: the home scene every evening):

```ini
# /etc/systemd/system/onw-scene-home.service
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/onw-scene load home

# /etc/systemd/system/onw-scene-home.timer
[Timer]
OnCalendar=*-*-* 18:00
[Install]
WantedBy=timers.target
```

```sh
sudo systemctl daemon-reload && sudo systemctl enable --now onw-scene-home.timer
```

**When something happens,** with a NetworkManager dispatcher script, which runs on every interface change. For example, load the `desk` scene when the USB cable comes up:

```sh
#!/bin/sh
# /etc/NetworkManager/dispatcher.d/80-onw-desk  (root-owned, mode 755)
[ "$1" = usb0 ] && [ "$2" = up ] && exec /usr/local/sbin/onw-scene load desk
```

Be careful with dispatcher scripts that change networking: loading a scene raises more interface events. Keep the condition narrow, as above.

**Once, later** (try a change, with a way back if it locks you out):

```sh
sudo systemd-run --on-active=300 --unit=onw-rescue onw-scene load home
# …experiment…
sudo systemctl stop onw-rescue.timer     # happy: cancel the rescue
```

## 5. Keeping configurations safe

- **History:** keep `/etc/onw` under version control so every scene and firewall change is recorded. `etckeeper` does this for all of `/etc` (`sudo apt install etckeeper`). Or by hand: `sudo git -C /etc/onw init`, then commit after `onw-scene save`. Keyfiles contain Wi-Fi passwords: keep such a repository on the stick or somewhere private, never public.
- **Backups:** `sudo tar czf onw-backup.tgz -C / etc/onw etc/NetworkManager/system-connections`, then copy it off the stick.
- **Several sticks:** a scene is just a folder. Copy it to another stick (`scp -r` into `/etc/onw/scenes/`, owned by root, mode 700), then `onw-scene load` it there. Interface names are the same on every OpenStick. For a fleet, the same steps fit in an Ansible playbook or a short shell loop over SSH.
- **Remote switching across a fleet:** over Tailscale, `ssh <stick> sudo onw-scene load cafe --try 60`, or the wizard's API with `remote/onw-switch`.

## Writing your own

Everything here is built from the same few moves:

1. **Read** the current state: `nmcli connection show <profile>`, `onw-wifi status`, `nmcli radio`.
2. **Write** profiles as keyfiles, or with `nmcli connection add/modify`.
3. **Activate** them: `nmcli connection up`, `onw-wifi <mode>`, `onw-firewall apply`.
4. **Plan the way back** before you change anything you're connected through.

The wizard's own plans are worked examples of all four: open **Show commands** on any change and read the undo list.
