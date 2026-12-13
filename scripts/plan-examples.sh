#!/bin/sh
# SPDX-License-Identifier: MIT · Copyright (c) 2026 Jonah Duckles · openstick-network-wizard
# scripts/plan-examples.sh — regenerate docs/plan-examples.md.
#
# Runs the real API (www/cgi-bin/api) in preview mode against a fake
# NetworkManager, so the examples in the docs are exactly what the code
# produces, not hand-written. Needs only a POSIX shell, awk, sed, flock, tac.
#   sh scripts/plan-examples.sh            write docs/plan-examples.md
#   sh scripts/plan-examples.sh --check    fail if the file is out of date
set -eu
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/run"

# A stick with a hotspot running, a saved client network, mobile data and USB.
cat > "$T/bin/nmcli" <<'EOF'
#!/bin/sh
case "$*" in
  "-t -f NAME connection show") printf 'onw-ap\nonw-client\nonw-lte\nonw-eth\nOpenstick\n';;
  "-t -f UUID,TYPE connection show") printf '1111:802-11-wireless\n2222:802-11-wireless\n3333:gsm\n4444:802-3-ethernet\n5555:802-11-wireless\n';;
  "-t -f UUID,TYPE,NAME connection show") printf '1111:802-11-wireless:onw-ap\n2222:802-11-wireless:onw-client\n3333:gsm:onw-lte\n4444:802-3-ethernet:onw-eth\n5555:802-11-wireless:Openstick\n';;
  "-t -f DEVICE,TYPE device") printf 'wlan0:wifi\nwwan0:gsm\nusb0:ethernet\n';;
  *"GENERAL.CONNECTION device show wlan0") echo onw-ap;;
  *"GENERAL.CONNECTION device show wwan0") echo onw-lte;;
  *"GENERAL.CONNECTION device show usb0") echo onw-eth;;
  *"connection.interface-name connection show uuid 4444") echo usb0;;
  *"connection.interface-name connection show uuid"*) echo wlan0;;
  *"connection.autoconnect connection show uuid 1111"|*"connection.autoconnect connection show id onw-ap") echo yes;;
  *"connection.autoconnect connection show uuid 2222"|*"connection.autoconnect connection show id onw-client") echo no;;
  *"connection.autoconnect connection show"*) echo yes;;
  *"connection.autoconnect-priority connection show uuid 2222"|*"connection.autoconnect-priority connection show id onw-client") echo 20;;
  *"connection.autoconnect-priority connection show"*) echo 0;;
  *"802-11-wireless.ssid connection show id onw-client") echo "Cafe Free WiFi";;
  *"802-11-wireless.ssid connection show id onw-ap") echo Openstick;;
  *"802-11-wireless.hidden connection show"*) echo no;;
  *"802-11-wireless.mode connection show id onw-ap") echo ap;;
  *"-s -e no -g 802-11-wireless-security.psk"*) echo "saved-password";;
  "radio wifi"|"radio wwan") echo enabled;;
esac
exit 0
EOF
printf '#!/bin/sh\necho usb0\n' > "$T/bin/onw-gate"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/tailscale"
for s in onw-wifi onw-firewall; do cp "sbin/$s" "$T/bin/"; done
sed -e "s|RUN=/run/onw|RUN=$T/run|" -e "s|^C=/etc/onw.conf|C=$T/none|" -e "s|export LC_ALL=C PATH=|export LC_ALL=C PATH=$T/bin:|" -e "s|/usr/local/sbin/onw-firewall|$T/bin/onw-firewall|" www/cgi-bin/api > "$T/api"
sed -i -e "s|CONF=/etc/onw/firewall.conf|CONF=$T/none|" -e "s|export LC_ALL=C PATH=|export LC_ALL=C PATH=$T/bin:|" -e "s|^C=/etc/onw.conf|C=$T/none|" "$T/bin/onw-firewall"
sed -i "s|^C=/etc/onw.conf|C=$T/none|" "$T/bin/onw-wifi"
chmod +x "$T"/bin/* "$T/api"

req() { # req TITLE NOTE BODY
  body="$3&t=$(cat "$T/run/token")&preview=1"
  res=$(printf '%s' "$body" | REQUEST_METHOD=POST CONTENT_LENGTH=${#body} sh "$T/api" | tr -d '\r' | sed -e '1,/^$/d' -e "s|$T/run|/run/onw|g")
  case $res in "OK preview"*) ;; *) echo "plan-examples: $1: $res" >&2; exit 1;; esac
  printf '\n## %s\n\n%s\n\n' "$1" "$2"
  printf '%s\n' "$res" | awk -F'\t' '
    function sec(s){ if(s!=cur){ if(cur!="") print "```\n"; cur=s; print "**" s "**\n\n```sh" } }
    $1=="do"{sec("Runs now"); print $3 ($2=="try"?"    # failure ignored":"")}
    $1=="sub"{sec("Runs now"); print "    # → " $2}
    $1=="file"{sec("Runs now"); print "    # → " $2 ": " $3}
    $1=="undo"{sec("Undo (only if it fails, or you don’t press Keep)"); print $3}
    $1=="commit"{sec("Cleanup (once kept)"); print $3}
    END{ if(cur!="") print "```" }'
}
# the API makes a token on first contact
REQUEST_METHOD=GET QUERY_STRING=a=token sh "$T/api" >/dev/null

out=docs/plan-examples.md.new
{
cat <<'EOF'
# Plan examples (generated)

These are the exact plans the wizard builds for some typical changes, produced by running the real API in preview mode against a simulated stick (`scripts/plan-examples.sh`). The simulated stick runs the hotspot, has a saved client network "Cafe Free WiFi", mobile data and USB Ethernet.

Lines starting `# →` are the steps inside a helper script (`onw-wifi`, or the firewall settings file). Passwords show as `"${WIFI_PASSWORD:?}"`: the preview never reveals secrets, and a copied script won't run until you set them.

How to read a plan: [how-it-works.md](how-it-works.md#plans). What each command means: [command-templates.md](command-templates.md).
EOF
B=$(printf 'a=wifi_ap&ssid=Openstick&sec=wpa2&psk=&ch=6&ip=192.168.4.1%%2F24')
req "Change the hotspot (channel 6) while it runs" "Hotspot area → Apply. The old profile is renamed \`onw-ap.prev\`, not deleted, until you keep the change." "$B"
req "Join a saved network from hotspot mode" "Wi-Fi switch → Join Wi-Fi → Join “Cafe Free WiFi”, with *bring the hotspot back* ticked." \
  "a=wifi_client&ssid=Cafe+Free+WiFi&sec=wpa2&psk=&fallback=1&activate=1"
req "Switch Wi-Fi to hotspot" "Wi-Fi switch → Hotspot." "a=wifi_mode&mode=ap"
req "Turn Wi-Fi off" "Wi-Fi switch → Off." "a=wifi_mode&mode=off"
req "Mobile data: set an APN, prefer mobile data" "Mobile data area → Apply." "a=lte&enabled=1&apn=internet&prio=lte&roam=0&ipv6=0"
req "Turn mobile data off" "Mobile data switch → Off." "a=lte&enabled=0"
req "USB Ethernet: share internet with the computer" "USB area → Apply." "a=eth&ifname=usb0&mode=shared&ip=192.168.5.1%2F24"
req "Tailscale: use an exit node" "Tailscale area → pick a node → Apply." "a=ts&node=100.64.0.7&lan=1&adv=0&prev_node=&prev_lan=0&prev_adv=0"
req "Firewall: Guest hotspot, forward a camera" "Firewall area → Guest hotspot, one forward → Apply. The root firewall service then loads the nftables table shown by \`onw-firewall show\`." \
  "a=fw&mode=guest&enabled=1&ping=1&tsudp=1&wcwan=1&from=both&forwards=tcp%3A8080%3E192.168.4.50%3A80&dmz="
} > "$out"

if [ "${1:-}" = --check ]; then
  cmp -s "$out" docs/plan-examples.md && { rm -f "$out"; echo "docs/plan-examples.md is up to date"; } ||
    { diff -u docs/plan-examples.md "$out" || true; rm -f "$out"; echo "docs/plan-examples.md is out of date: run sh scripts/plan-examples.sh" >&2; exit 1; }
else
  mv "$out" docs/plan-examples.md; echo "wrote docs/plan-examples.md"
fi
