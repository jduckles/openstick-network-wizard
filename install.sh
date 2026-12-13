#!/bin/sh
# SPDX-License-Identifier: MIT · Copyright (c) 2026 Jonah Duckles · openstick-network-wizard
# Install the OpenStick Network Wizard. Run on the stick as root:
#   sudo ./install.sh              install/update (asks for a web password the first time)
#   sudo ./install.sh passwd       change the web password
#   sudo ./install.sh tailscale    install Tailscale and log the stick in
#   sudo ./install.sh adopt        take over the image's existing hotspot/LTE profiles
#   sudo ./install.sh doctor       print a diagnostic report
#   sudo ./install.sh uninstall
#   sudo onw-firewall off          emergency: drop the wizard's firewall rules now
# Re-running keeps the existing password and port. Overrides: PORT=, ONW_PASS=,
# ONW_USER= (web login name), ONW_ADOPT=0, ONW_CONNCHECK=0.
#
# Privilege model: the web server and CGIs run as the system user "onw", which is
# in group "netadmin". A polkit rule lets netadmin manage NetworkManager and
# ModemManager and reboot the stick, nothing more. Tailscale gets onw as its
# operator. No sudo, no setuid, and the service can't gain privileges.
set -e
PREFIX=/opt/openstick-network-wizard ONW_USER=${ONW_USER:-admin}
UNIT=/etc/systemd/system/openstick-network-wizard.service
SUNIT=/etc/systemd/system/openstick-network-wizard-sampler.service   # old versions only
FWUNIT=/etc/systemd/system/openstick-network-wizard-firewall.service
RQUNIT=/etc/systemd/system/openstick-network-wizard-fwreq
DISPATCH=/etc/NetworkManager/dispatcher.d/90-onw-firewall
RULE=/etc/polkit-1/rules.d/50-openstick-network-wizard.rules
SVCUSER=onw GROUP=netadmin
[ -n "$PORT" ] || PORT=$(sed -n 's/.* -p \([0-9]*\) .*/\1/p' "$UNIT" 2>/dev/null)
PORT=${PORT:-80}
cd "$(dirname "$0")"
[ "$(id -u)" = 0 ] || { echo "run as root: sudo $0 $*"; exit 1; }

# Rename the image's own NetworkManager profiles (e.g. "hotspot", "lte") to the
# names the wizard manages, keeping their settings. Undo with:
#   nmcli connection modify onw-ap connection.id hotspot
adopt() {
  nmcli -t -f UUID,TYPE,NAME connection show | while IFS=: read -r u t n; do
    case $n in onw-*) continue;; esac
    case $t in
      802-11-wireless)
        if [ "$(nmcli -e no -g 802-11-wireless.mode connection show uuid "$u")" = ap ]; then tgt=onw-ap; else tgt=onw-client; fi;;
      gsm) tgt=onw-lte;;
      *) continue;;
    esac
    nmcli -t -f NAME connection show | grep -qx "$tgt" && continue
    echo "adopting existing profile '$n' as $tgt"
    nmcli connection modify uuid "$u" connection.id "$tgt"
  done
}
operator() { # let the web user drive Tailscale (exit nodes, login) without root
  command -v tailscale >/dev/null && id "$SVCUSER" >/dev/null 2>&1 && tailscale set --operator="$SVCUSER" 2>/dev/null \
    && echo "tailscale operator set to $SVCUSER" || true
}

case $1 in
adopt)  adopt; exit 0;;
doctor) exec sh ./sbin/onw-doctor;;
tailscale)
  # Tailscale's official installer (adds their apt repository for this Debian release).
  command -v tailscale >/dev/null || curl -fsSL https://tailscale.com/install.sh | sh
  # IP forwarding, needed if you later offer the stick as an exit node.
  printf 'net.ipv4.ip_forward = 1\nnet.ipv6.conf.all.forwarding = 1\n' > /etc/sysctl.d/99-tailscale.conf
  sysctl -p /etc/sysctl.d/99-tailscale.conf >/dev/null
  systemctl enable --now tailscaled
  # Prints a login URL to open on any device. Unattended: TS_AUTHKEY=tskey-...
  tailscale up --hostname "${TS_HOSTNAME:-$(hostname)}" --ssh ${TS_AUTHKEY:+--auth-key="$TS_AUTHKEY"}
  operator
  tailscale ip -4 | sed 's/^/tailnet address: /'
  exit 0;;
uninstall)
  systemctl disable --now openstick-network-wizard openstick-network-wizard-sampler \
    openstick-network-wizard-firewall openstick-network-wizard-fwreq.path 2>/dev/null || true
  command -v nft >/dev/null && nft delete table inet onw 2>/dev/null || true
  rm -rf "$PREFIX" "$UNIT" "$SUNIT" "$FWUNIT" "$RQUNIT.path" "$RQUNIT.service" "$DISPATCH" "$RULE" /run/onw /run/onw-fw
  rm -f /usr/local/sbin/onw-wifi /usr/local/sbin/onw-apply /usr/local/sbin/onw-doctor /usr/local/sbin/onw-gate /usr/local/sbin/onw-sampler /usr/local/sbin/onw-firewall /usr/local/sbin/onw-fwreq
  command -v tailscale >/dev/null && tailscale set --operator= 2>/dev/null || true
  userdel "$SVCUSER" 2>/dev/null || true
  groupdel "$GROUP" 2>/dev/null || true
  systemctl daemon-reload
  echo "removed (kept /etc/onw.conf, /etc/onw/firewall.conf and the onw-* NetworkManager profiles)"; exit 0;;
esac

# ---- dependencies -------------------------------------------------------------
need=
command -v busybox >/dev/null || need="$need busybox"
command -v flock   >/dev/null || need="$need util-linux"
command -v nft     >/dev/null || need="$need nftables"     # only the nft tool; nftables.service stays off
{ [ -x /usr/lib/polkit-1/polkitd ] || command -v pkaction >/dev/null; } || need="$need polkitd"
[ -z "$need" ] || { echo "installing:$need"; apt-get install -y --no-install-recommends $need; }
BB=$(command -v busybox)
"$BB" httpd --help >/dev/null 2>&1 || { echo "this busybox has no httpd applet"; exit 1; }

# ---- user and group -----------------------------------------------------------
getent group "$GROUP" >/dev/null || groupadd --system "$GROUP"
if id "$SVCUSER" >/dev/null 2>&1; then usermod -a -G "$GROUP" "$SVCUSER"
else useradd --system --user-group --groups "$GROUP" --no-create-home --home-dir /nonexistent \
       --shell /usr/sbin/nologin --comment "OpenStick Network Wizard" "$SVCUSER"; fi

# ---- files (root-owned; the web user can read and run them, not change them) --
install -d -m 755 "$PREFIX/www/cgi-bin"
install -m 644 www/index.html www/diag.html www/qr.js www/preview.js "$PREFIX/www/"
rm -f "$PREFIX/www/chart.js"
if [ -f VERSION ]; then install -m 644 VERSION "$PREFIX/VERSION"; else git describe --tags --always 2>/dev/null > "$PREFIX/VERSION" || echo dev > "$PREFIX/VERSION"; fi
install -m 755 www/cgi-bin/api www/cgi-bin/diag "$PREFIX/www/cgi-bin/"
install -m 755 sbin/onw-wifi sbin/onw-apply sbin/onw-doctor sbin/onw-gate sbin/onw-firewall sbin/onw-fwreq /usr/local/sbin/
[ "${ONW_ADOPT:-1}" = 1 ] && adopt

# ---- web password (kept on re-install) ----------------------------------------
if [ -s "$PREFIX/httpd.conf" ] && [ -z "$ONW_PASS" ] && [ "$1" != passwd ]; then
  echo "keeping the existing web password (change it with: sudo ./install.sh passwd)"
else
  if [ -z "$ONW_PASS" ]; then
    printf 'Web password for user "%s": ' "$ONW_USER"
    stty -echo 2>/dev/null || true; read -r ONW_PASS; stty echo 2>/dev/null || true; echo
  fi
  [ -n "$ONW_PASS" ] || { echo "a password is required"; exit 1; }
  HASH=$("$BB" httpd -m "$ONW_PASS" 2>/dev/null || true)
  case $HASH in '$'*) ;; *) HASH=$ONW_PASS; echo "note: busybox can't hash passwords; stored in plain text (readable by root and $SVCUSER only)";; esac
  ( umask 077; printf '/:%s:%s\n' "$ONW_USER" "$HASH" > "$PREFIX/httpd.conf" )
fi
chown "root:$SVCUSER" "$PREFIX/httpd.conf"; chmod 640 "$PREFIX/httpd.conf"

# ---- config (root-owned 644: scripts refuse a config others could edit) --------
[ -f /etc/onw.conf ] || cat > /etc/onw.conf <<'EOF'
# OpenStick Network Wizard settings (shell syntax; must stay root-owned, mode 644)
WIFI_IF=wlan0
ETH_IF=usb0
# Interfaces whose clients may use the web UI. Wi-Fi is added automatically
# while it runs the hotspot; set TRUST_WIFI_CLIENT=1 to also trust a network
# the stick has joined as a client (anyone on that network could then reach it).
TRUST='lo usb* tailscale0'
TRUST_WIFI_CLIENT=0
# Extra host names the UI may be reached by (DNS-rebinding guard), space separated
ALLOW_HOSTS=
# DRYRUN=1 shows the planned commands without running them
DRYRUN=0
EOF
chown root:root /etc/onw.conf; chmod 644 /etc/onw.conf

# ---- polkit: what netadmin may do -------------------------------------------
install -d -m 755 "${RULE%/*}"
cat > "$RULE" <<EOF
// OpenStick Network Wizard: members of "$GROUP" may manage networking and reboot.
polkit.addRule(function(action, subject) {
  if (!subject.isInGroup("$GROUP")) return polkit.Result.NOT_HANDLED;
  if (action.id.indexOf("org.freedesktop.NetworkManager.") == 0 ||
      action.id.indexOf("org.freedesktop.ModemManager1.") == 0 ||
      action.id == "org.freedesktop.login1.reboot" ||
      action.id == "org.freedesktop.login1.reboot-multiple-sessions")
    return polkit.Result.YES;
  return polkit.Result.NOT_HANDLED;
});
EOF
chmod 644 "$RULE"
operator

# ---- NetworkManager connectivity check ------------------------------------------
# Probes each uplink and pushes one without real internet (captive portal, dead
# router) behind the others. A tiny HTTP request every few minutes.
CC=/etc/NetworkManager/conf.d/90-onw-connectivity.conf
if [ "${ONW_CONNCHECK:-1}" = 1 ] && [ ! -f "$CC" ] && ! grep -qs '^\[connectivity\]' /etc/NetworkManager/NetworkManager.conf /etc/NetworkManager/conf.d/*.conf; then
  printf '[connectivity]\nenabled=true\nuri=http://nmcheck.gnome.org/check_network_status.txt\ninterval=120\n' > "$CC"
  nmcli general reload conf 2>/dev/null || systemctl reload NetworkManager || true
  echo "enabled NetworkManager connectivity checking ($CC)"
fi

# ---- firewall (root side) -------------------------------------------------------
install -d -m 755 /etc/onw
[ -f /etc/onw/firewall.conf ] || cat > /etc/onw/firewall.conf <<'EOF'
# OpenStick Network Wizard firewall. MODE: off|standard|guest|locked|custom (custom uses the yes/no keys)
MODE=standard
ENABLED=yes
WAN_SSH=no
WAN_PING=yes
TAILSCALE_UDP=yes
HOTSPOT_ADMIN=yes
WIFI_CLIENT_IS_WAN=yes
OPEN_PORTS=
EOF
chown root:root /etc/onw/firewall.conf; chmod 644 /etc/onw/firewall.conf
# (no ProtectKernelModules: NAT for port forwards may need modules loaded on first use)
FWHARDEN='NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_UNIX AF_NETLINK AF_INET AF_INET6
RestrictSUIDSGID=yes
LockPersonality=yes
MemoryDenyWriteExecute=yes
SystemCallArchitectures=native'
cat > "$FWUNIT" <<EOF
[Unit]
Description=OpenStick Network Wizard firewall (nftables table inet onw)
Wants=network-pre.target
Before=network-pre.target
After=local-fs.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/onw-firewall apply
ExecReload=/usr/local/sbin/onw-firewall apply
ExecStop=/usr/local/sbin/onw-firewall off
CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_RAW
$FWHARDEN

[Install]
WantedBy=multi-user.target
EOF
# The web user (onw) asks for changes by writing /run/onw/fw.req; this root
# unit validates and applies them, then reports in /run/onw-fw/status.
cat > "$RQUNIT.path" <<EOF
[Unit]
Description=OpenStick Network Wizard firewall change requests

[Path]
PathExists=/run/onw/fw.req

[Install]
WantedBy=multi-user.target
EOF
cat > "$RQUNIT.service" <<EOF
[Unit]
Description=OpenStick Network Wizard firewall change request

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/onw-firewall request
RuntimeDirectory=onw-fw
RuntimeDirectoryMode=0755
RuntimeDirectoryPreserve=yes
ReadWritePaths=/etc/onw /run/onw
# read and remove the request in onw's private directory, load nft rules
CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_RAW CAP_DAC_OVERRIDE
$FWHARDEN
EOF
# Re-apply when Wi-Fi changes between hotspot and client (they're different zones).
install -d -m 755 "${DISPATCH%/*}"
cat > "$DISPATCH" <<'EOF'
#!/bin/sh
# OpenStick Network Wizard: re-apply the firewall when an interface goes up or down
case "$2" in up|down) systemctl try-reload-or-restart --no-block openstick-network-wizard-firewall.service ;; esac
exit 0
EOF
chmod 755 "$DISPATCH"

# ---- services -------------------------------------------------------------------
HARDEN='UMask=0077
RuntimeDirectory=onw
RuntimeDirectoryMode=0700
RuntimeDirectoryPreserve=yes
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6 AF_NETLINK
RestrictSUIDSGID=yes
RestrictRealtime=yes
LockPersonality=yes
MemoryDenyWriteExecute=yes
SystemCallArchitectures=native'
cat > "$UNIT" <<EOF
[Unit]
Description=OpenStick Network Wizard (busybox httpd)
After=NetworkManager.service polkit.service
Wants=NetworkManager.service

[Service]
ExecStart=$BB httpd -f -p $PORT -h $PREFIX/www -c $PREFIX/httpd.conf
Restart=on-failure
User=$SVCUSER
Group=$SVCUSER
SupplementaryGroups=$GROUP
# may bind port $PORT, nothing else privileged; can never gain privileges
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
$HARDEN
[Install]
WantedBy=multi-user.target
EOF
# the signal sampler of earlier versions is no longer used
if [ -f "$SUNIT" ]; then systemctl disable --now openstick-network-wizard-sampler 2>/dev/null || true; rm -f "$SUNIT"; fi
rm -f /usr/local/sbin/onw-sampler
rm -rf /run/onw                     # may hold root-owned files from older versions
systemctl daemon-reload
systemctl enable openstick-network-wizard openstick-network-wizard-firewall openstick-network-wizard-fwreq.path >/dev/null 2>&1
systemctl restart openstick-network-wizard openstick-network-wizard-fwreq.path
systemctl restart openstick-network-wizard-firewall || echo "warning: firewall failed to load; see: journalctl -u openstick-network-wizard-firewall (emergency: sudo onw-firewall off)"
U="http://192.168.5.1$( [ "$PORT" = 80 ] || echo ":$PORT" )"
echo "OpenStick Network Wizard $(cat "$PREFIX/VERSION" 2>/dev/null) running as user $SVCUSER on port $PORT: $U/   (diagnostics: $U/diag.html)"
echo "tip: add yourself to '$GROUP' to run nmcli/onw-wifi without sudo: sudo usermod -aG $GROUP \$USER"
