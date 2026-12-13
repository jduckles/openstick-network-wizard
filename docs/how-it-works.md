# How the wizard works

OpenStick Network Wizard is a thin, readable layer over tools that are already on your stick: **NetworkManager** (`nmcli`), **ModemManager**, **nftables** and, if you install it, **Tailscale**. It doesn't keep a database of its own or run a daemon. The settings it makes are ordinary NetworkManager profiles and one small firewall file, so you can inspect them, edit them by hand, or take the wizard away and keep them.

This page explains the moving parts so you can audit what the wizard does and do the same things yourself.

- [The pieces](#the-pieces)
- [What happens when you press Apply](#what-happens-when-you-press-apply)
- [Plans](#plans)
- [Undo and Keep](#undo-and-keep)
- [The firewall path](#the-firewall-path)
- [Who may do what](#who-may-do-what)
- [Seeing it for yourself](#seeing-it-for-yourself)
- [Where everything lives](#where-everything-lives)

## The pieces

```
 browser ──HTTP──▶ busybox httpd ──CGI──▶ www/cgi-bin/api        (user onw, group netadmin)
                    (basic auth)              │ checks the request
                                              │ writes a plan: do / undo / commit
                                              ▼
                                         onw-apply ──▶ nmcli, onw-wifi, tailscale   (via polkit)
                                              │
                                              └──▶ onw-fwreq ──▶ /run/onw/fw.req
                                                                     │  systemd path unit
                                                                     ▼
                                                           onw-firewall request      (root)
                                                           └▶ nft: table inet onw
```

| Part | What it is | Size |
|---|---|---|
| `www/index.html`, `www/preview.js` | The page. Plain HTML, CSS and JavaScript, no framework, no build step. `preview.js` loads only when you open a Command Preview. | ~78 KB + ~15 KB |
| `www/cgi-bin/api` | The only thing the page talks to. A POSIX `sh` script that reads settings and builds plans. | ~23 KB |
| `sbin/onw-apply` | Runs a plan, line by line, and handles undo. | ~60 lines |
| `sbin/onw-wifi` | Switches Wi-Fi between hotspot, client and off. Also handy on its own over SSH. | ~110 lines |
| `sbin/onw-gate` | Decides whether a request may be answered at all (which interface, which host name). | ~35 lines |
| `sbin/onw-fwreq`, `sbin/onw-firewall` | The firewall: the web user asks, a root service checks and applies. | ~25 + ~240 lines |
| `sbin/onw-doctor` | Checks that everything is installed and allowed. | ~190 lines |

All of it is shell you can read in an afternoon.

## What happens when you press Apply

Take "Hotspot → channel 6 → Apply":

1. **The page sends a form** to `cgi-bin/api`: `a=wifi_ap&ssid=Openstick&sec=wpa2&ch=6&…&t=<token>`. The token is a random value made at boot, so other web pages can't submit forms to your stick.
2. **`onw-gate` checks where it came from.** Only USB, Tailscale, loopback, and the stick's own hotspot are trusted by default, never mobile data or a Wi-Fi network the stick has joined.
3. **The API validates every field**: an SSID of 1–32 bytes, a password of 8–63 printable characters, a channel of 0–13, an address that looks like `192.168.4.1/24`. Anything else is refused with a plain error. Fields containing control characters are dropped before anything looks at them.
4. **It writes a plan** (below): the commands to run, the commands that undo them, and the cleanup once you're happy.
5. **`onw-apply` runs the plan** in the background and logs each command as it goes. The page polls that log, which is what you see in the bottom bar under *Show commands*.
6. **If the change could cut you off,** it waits up to 60 s for **Keep**. If nobody presses it, or a step fails, the undo list runs.

Nothing is ever passed through a shell. The API never runs `eval` or `sh -c` on anything you typed, and every value travels as a separate argument.

## Plans

A plan is three small text files in `/run/onw/`:

| File | Runs | Purpose |
|---|---|---|
| `do` | now, top to bottom | The change itself. |
| `undo` | bottom to top, only if needed | Puts back how things were before. Recorded *before* anything changes. |
| `commit` | once the change is kept | Cleanup, such as deleting the old copy of a profile. |

Each line is one command: a mode (`run` = stop if it fails, `try` = ignore failure), then the program and its arguments, separated by tabs:

```
run	nmcli	connection	add	con-name	onw-ap	type	wifi	…
try	nmcli	connection	delete	id	onw-ap.prev
```

`onw-apply` splits each line on tabs and executes it directly, so a network name like `Jonah's $HOME; rm -rf /` is just a name.

**Profiles are replaced, not edited.** The wizard renames the current `onw-ap` to `onw-ap.prev`, creates a fresh `onw-ap` from your settings, and deletes `onw-ap.prev` only when the change is kept. Undo deletes the new profile and renames `.prev` back. The new profile is always exactly what the form says, and the old one survives until you're sure.

**Undo remembers the state, not your intent.** Before changing Wi-Fi, the plan records each Wi-Fi profile's `autoconnect` and priority, whether the radio is on, and which profile is active, and queues commands to restore exactly that.

To see real plans, open any **Show commands**, or read [plan-examples.md](plan-examples.md). That page is generated from the real API by `scripts/plan-examples.sh`, so it can't drift from the code.

## Undo and Keep

The page knows how you're connected. When a change would cut the link you're using (changing Wi-Fi while you're on the hotspot, turning off mobile data while you're on Tailscale), it offers **Try for 60 s**:

```
onw-apply 1      # 1 = safe mode
  run do         ─ fails? ─▶ run undo, report "Undone … (it failed)"
  print __CONFIRM__ <deadline>
  wait up to 60 s for /run/onw/confirmed (Keep) or /run/onw/undo-now (Undo now)
  kept?  ─▶ run commit
  not?   ─▶ run undo
```

**Keep** works from any trusted connection: USB, Tailscale, or the network you just joined. If you open the page from another device mid-change, it says "A change is waiting for you" and you can keep it from there.

Only one change runs at a time: the API holds a lock (`flock` on `/run/onw/lock`) from planning to the end of `onw-apply`.

## The firewall path

The web user can't change firewall rules directly (that needs root), so firewall changes take a narrow, checkable route:

1. The API writes your settings to `/run/onw/fw.new` as `KEY=VALUE` lines.
2. `onw-fwreq` copies them to `/run/onw/fw.req` and waits.
3. A systemd path unit notices the file and runs `onw-firewall request` as root, with `CAP_NET_ADMIN` and little else.
4. `onw-firewall` parses the file **strictly**: known keys only, every value checked, never sourced as shell. It saves it to `/etc/onw/firewall.conf` and replaces its own nftables table, `inet onw`, in one atomic step. It reports the result to `/run/onw-fw/status`.

The rules live in their own table, so NetworkManager's sharing rules, Docker and Tailscale keep theirs. To see the exact rules for any settings: `onw-firewall show /etc/onw/firewall.conf`. The Command Preview shows them too.

## Who may do what

The web server runs as a dedicated, unprivileged user, **`onw`**, in the group **`netadmin`**. What that user may change is set in three places, all of which you can read:

| Grant | Where | Allows |
|---|---|---|
| polkit rule | `/etc/polkit-1/rules.d/50-openstick-network-wizard.rules` | NetworkManager and ModemManager actions, and reboot, for members of `netadmin` |
| Tailscale operator | `tailscale set --operator=onw` | Changing Tailscale settings (exit nodes, login) |
| firewall request unit | `/etc/systemd/system/openstick-network-wizard-fwreq.{path,service}` | Asking root to apply a checked firewall file |

There's no sudo rule, no setuid program, and the service unit sets `NoNewPrivileges`, so the web user can't become root. You can join the same group to run `nmcli` and `onw-wifi` without sudo: `sudo usermod -aG netadmin $USER`.

## Seeing it for yourself

| To see… | Do this |
|---|---|
| What a change will run | **Show commands** next to any Apply, or tick *Show the commands before every change* |
| What the last change ran | **System → Last change**, or `cat /run/onw/log` |
| The same steps as a script | **Copy as script** or **Download .sh** in the preview |
| A plan without running anything | Set `DRYRUN=1` in `/etc/onw.conf`: every Apply then shows its plan and stops |
| The wizard's profiles | `nmcli connection show` (they're named `onw-*`), `nmcli connection show onw-ap` |
| The firewall it loaded | `sudo onw-firewall status` (config, mode, live rules with counters) |
| Whether everything is wired up | `sudo onw-doctor`, or **System → Diagnostics** |
| What the API does with a request | Read `www/cgi-bin/api`: each action is one function, `wifi_profile`, `lte`, `eth`, `ts_set`, `fw_set` |

## Where everything lives

| Path | What |
|---|---|
| `/opt/openstick-network-wizard/` | The page, CGI scripts, `httpd.conf` (login hash), `VERSION` |
| `/usr/local/sbin/onw-*` | The helper scripts |
| `/etc/onw.conf` | Settings: interfaces, trusted interfaces, `DRYRUN`. Root-owned; read only if nobody else can write it. |
| `/etc/onw/firewall.conf` | Firewall settings |
| `/etc/NetworkManager/system-connections/onw-*.nmconnection` | The profiles the wizard manages (plain keyfiles; root-only, as they hold passwords) |
| `/run/onw/` | Runtime: token, lock, current plan, log. Gone at reboot. |
| `/etc/polkit-1/rules.d/50-openstick-network-wizard.rules` | The permission grant |
| `/etc/systemd/system/openstick-network-wizard*.{service,path}` | The web server, firewall and firewall-request units |
| `/etc/NetworkManager/dispatcher.d/90-onw-firewall` | Reloads the firewall when Wi-Fi switches between hotspot and client |

`sudo sh install.sh uninstall` removes the wizard but keeps `/etc/onw.conf`, the firewall file and the `onw-*` profiles: your network keeps working exactly as it was.

Next: [command templates](command-templates.md) for doing all of this by hand, and [multiple configurations](multiple-configurations.md) for switching between setups.
