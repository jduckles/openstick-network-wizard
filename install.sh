#!/bin/sh
# SPDX-License-Identifier: MIT · Copyright (c) 2026 Jonah Duckles · openstick-network-wizard
# Install the OpenStick Network Wizard. Run on the stick as root:
#   sudo ./install.sh              (asks for a web UI password)
#   sudo PORT=8080 ONW_PASS=secret ./install.sh
#   sudo ./install.sh uninstall
#   sudo ./install.sh tailscale    (install Tailscale and log the stick in)
#   sudo ./install.sh adopt        (take over the image's existing hotspot/LTE profiles)
#   sudo ./install.sh doctor       (print a diagnostic report to paste into an issue)
set -e
PREFIX=/opt/openstick-network-wizard PORT=${PORT:-80} ONW_USER=${ONW_USER:-admin}
cd "$(dirname "$0")"
[ "$(id -u)" = 0 ] || { echo "run as root: sudo $0"; exit 1; }

# Rename the image's own NetworkManager profiles (e.g. "hotspot", "lte") to the
# names the wizard manages, keeping all their settings. Undo with:
#   nmcli connection modify onw-ap connection.id hotspot
adopt() {
  nmcli -t -f UUID,TYPE,NAME connection show | while IFS=: read -r u t n; do
    case $n in onw-*) continue;; esac
    case $t in
      802-11-wireless|wifi)
        if [ "$(nmcli -e no -g 802-11-wireless.mode connection show uuid "$u")" = ap ]; then tgt=onw-ap; else tgt=onw-client; fi;;
      gsm) tgt=onw-lte;;
      *) continue;;
    esac
    nmcli -t -f NAME connection show | grep -qx "$tgt" && continue
    echo "adopting existing profile '$n' as $tgt"
    nmcli connection modify uuid "$u" connection.id "$tgt"
  done
}

doctor() {
  h() { printf '\n== %s\n' "$*"; }
  h "wizard service"; systemctl is-active openstick-network-wizard; systemctl is-enabled openstick-network-wizard
  journalctl -u openstick-network-wizard -n 8 --no-pager 2>/dev/null
  h "listening"; ss -ltnp 2>/dev/null | grep -E 'busybox|:80 ' || echo "nothing on port 80?"
  h "busybox"; if command -v busybox >/dev/null; then busybox httpd --help 2>&1 | head -1; else echo "busybox NOT installed (apt-get install busybox)"; fi
  h "installed files"; ls -l "$PREFIX/www" "$PREFIX/www/cgi-bin" /usr/local/sbin/onw-* /etc/onw.conf 2>&1
  h "API self-test (overview)"
  (cd "$PREFIX/www/cgi-bin" && REQUEST_METHOD=GET REMOTE_ADDR=127.0.0.1 QUERY_STRING=a=overview ./api 2>&1) | tr -d '\r' | sed 1,2d
  h "onw-wifi status"; onw-wifi status 2>&1
  h "profiles"; nmcli -f NAME,TYPE,DEVICE,AUTOCONNECT,AUTOCONNECT-PRIORITY connection show
  h "devices"; nmcli device
  h "addresses"; ip -br addr
  h "routes"; ip route; ip -4 rule
  h "DNS"; getent hosts github.com >/dev/null && echo "github.com resolves" || echo "DNS lookup FAILED"
  grep -h nameserver /etc/resolv.conf 2>/dev/null
  h "internet"; nmcli networking connectivity check 2>&1
  ping -c1 -W3 1.1.1.1 >/dev/null 2>&1 && echo "ping 1.1.1.1 ok" || echo "ping 1.1.1.1 FAILED"
  h "forwarding (hotspot/USB clients)"; sysctl -n net.ipv4.ip_forward | sed 's/^/ip_forward=/'
  pol=$(iptables -S FORWARD 2>/dev/null | head -n1); echo "${pol:-iptables not available}"
  if [ "$pol" = "-P FORWARD DROP" ] && ip link show docker0 >/dev/null 2>&1; then
    echo "WARNING: Docker set the FORWARD policy to DROP; hotspot/USB clients may get no internet."
    echo "  quick fix: for i in wlan0 usb0 usb1; do iptables -I DOCKER-USER -i \$i -j ACCEPT;"
    echo "             iptables -I DOCKER-USER -o \$i -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT; done"
  fi
  if ip -4 -o addr | awk '$2!="tailscale0"{print $4}' | grep -Eq '^100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.'; then
    echo "NOTE: the carrier gave an address in 100.64.0.0/10, the range Tailscale also uses."
  fi
  h "last change"; cat /run/onw/log 2>/dev/null || echo none
  h "tailscale"; command -v tailscale >/dev/null && tailscale status --peers=false 2>&1 | head -5 || echo "not installed"
}

case $1 in adopt) adopt; exit 0;; doctor) doctor; exit 0;; esac

if [ "$1" = tailscale ]; then
  # Official Tailscale install script (adds their apt repo for this Debian release).
  command -v tailscale >/dev/null || curl -fsSL https://tailscale.com/install.sh | sh
  # IP forwarding, needed if you later offer the stick as an exit node.
  printf 'net.ipv4.ip_forward = 1\nnet.ipv6.conf.all.forwarding = 1\n' > /etc/sysctl.d/99-tailscale.conf
  sysctl -p /etc/sysctl.d/99-tailscale.conf >/dev/null
  systemctl enable --now tailscaled
  # Prints a login URL: open it on any device to add the stick to your tailnet.
  # Unattended: TS_AUTHKEY=tskey-... sudo ./install.sh tailscale
  tailscale up --hostname "${TS_HOSTNAME:-openstick}" --ssh ${TS_AUTHKEY:+--auth-key="$TS_AUTHKEY"}
  tailscale ip -4 | sed 's/^/tailnet address: /'
  exit 0
fi

if [ "$1" = uninstall ]; then
  systemctl disable --now openstick-network-wizard 2>/dev/null || true
  rm -rf "$PREFIX" /etc/systemd/system/openstick-network-wizard.service /usr/local/sbin/onw-wifi /usr/local/sbin/onw-apply
  systemctl daemon-reload; echo "removed (left /etc/onw.conf and the onw-* NetworkManager profiles)"; exit 0
fi

if ! command -v busybox >/dev/null; then
  echo "installing busybox (needs internet)…"; apt-get install -y --no-install-recommends busybox
fi
BB=$(command -v busybox)
"$BB" httpd --help >/dev/null 2>&1 || { echo "this busybox has no httpd applet"; exit 1; }

install -d -m 755 "$PREFIX/www/cgi-bin"
install -m 644 www/index.html www/qr.js "$PREFIX/www/"
install -m 755 www/cgi-bin/api "$PREFIX/www/cgi-bin/api"
install -m 755 sbin/onw-wifi sbin/onw-apply /usr/local/sbin/
[ "${ONW_ADOPT:-1}" = 1 ] && adopt

if [ -z "$ONW_PASS" ]; then
  printf 'Web UI password for user "%s": ' "$ONW_USER"; stty -echo; read -r ONW_PASS; stty echo; echo
fi
[ -n "$ONW_PASS" ] || { echo "a password is required"; exit 1; }
HASH=$("$BB" httpd -m "$ONW_PASS" 2>/dev/null || true)
case $HASH in '$'*) ;; *) HASH=$ONW_PASS; echo "note: busybox can't hash passwords; storing it in plain text (root-only file)";; esac
umask 077; printf '/:%s:%s\n' "$ONW_USER" "$HASH" > "$PREFIX/httpd.conf"; umask 022

[ -f /etc/onw.conf ] || cat > /etc/onw.conf <<'EOF'
# OpenStick Network Wizard settings
WIFI_IF=wlan0
ETH_IF=usb0
# DRYRUN=1 shows the nmcli commands without running them
DRYRUN=0
EOF

# Connectivity check: NetworkManager probes each uplink and pushes one without
# real internet (captive portal, dead router) behind the others, so a Wi-Fi
# client that joins but can't reach the internet doesn't black-hole traffic.
# Costs a tiny HTTP request every few minutes. Skip with ONW_CONNCHECK=0.
CC=/etc/NetworkManager/conf.d/90-onw-connectivity.conf
if [ "${ONW_CONNCHECK:-1}" = 1 ] && [ ! -f "$CC" ] && ! grep -qs '^\[connectivity\]' /etc/NetworkManager/NetworkManager.conf /etc/NetworkManager/conf.d/*.conf; then
  printf '[connectivity]\nenabled=true\nuri=http://nmcheck.gnome.org/check_network_status.txt\ninterval=120\n' > "$CC"
  nmcli general reload conf 2>/dev/null || systemctl reload NetworkManager || true
  echo "enabled NetworkManager connectivity checking ($CC)"
fi

cat > /etc/systemd/system/openstick-network-wizard.service <<EOF
[Unit]
Description=OpenStick Network Wizard (busybox httpd)
After=NetworkManager.service
Wants=NetworkManager.service

[Service]
ExecStart=$BB httpd -f -p $PORT -h $PREFIX/www -c $PREFIX/httpd.conf
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable openstick-network-wizard >/dev/null 2>&1
systemctl restart openstick-network-wizard
echo "OpenStick Network Wizard running on port $PORT, e.g. http://192.168.5.1$( [ "$PORT" = 80 ] || echo ":$PORT" )/"
