// SPDX-License-Identifier: MIT · Copyright (c) 2026 Jonah Duckles · openstick-network-wizard
// preview.js — the Command Preview: shows the exact commands a change will run,
// explains each one in plain words, and exports them as a shell script.
// Loaded by index.html the first time a preview opens; uses its $, $$, esc and MODES.
'use strict';
{const st=document.createElement('style');st.textContent=`/* ---------- command preview ---------- */
#pv{max-width:780px;max-height:min(88dvh,900px);overflow:auto;padding:0}
#pv .pv-h{position:sticky;top:0;background:var(--card);padding:18px 20px 12px;border-bottom:1px solid var(--line2);z-index:1}
#pv .pv-h h2{margin:0 0 2px}#pv .pv-b{padding:4px 20px 8px}
#pv .pv-f{position:sticky;bottom:0;background:var(--card);border-top:1px solid var(--line2);padding:12px 20px calc(12px + env(safe-area-inset-bottom))}
#pv .pv-f .acts{margin-top:8px}
#pv h3{font-size:15px;margin:20px 0 2px}#pv h3+.hint{margin-top:2px}
ol.steps{margin:10px 0 0;padding:0 0 0 22px}ol.steps>li{margin:0 0 14px;padding-left:4px}ol.steps>li::marker{color:var(--mut);font-size:13px;font-variant-numeric:tabular-nums}
pre.cmd{margin:0;max-height:none;font-size:12.5px;line-height:1.5;white-space:pre-wrap;overflow-wrap:anywhere}
pre.cmd .sec{color:var(--warn);font-weight:600}
.why{margin:5px 0 0;font-size:14px}
.inner{margin:8px 0 0;padding:0 0 0 18px;font-size:13px}.inner li{margin:6px 0}.inner code{font-size:12px;overflow-wrap:anywhere}.inner .why{font-size:13px;margin:1px 0 0;color:var(--mut)}
.inner-t{font-size:13px;color:var(--mut);margin:8px 0 0}
details.gl{margin-top:6px}details.gl summary{cursor:pointer;font-size:13px;color:var(--acc);min-height:32px;display:flex;align-items:center}
table.gl{border-collapse:collapse;width:100%;font-size:13px;margin-top:4px}table.gl td{border-top:1px solid var(--line2);padding:5px 8px 5px 0;vertical-align:top}
table.gl td:first-child{font:12px ui-monospace,monospace;white-space:nowrap}table.gl td:nth-child(2){font:12px ui-monospace,monospace;overflow-wrap:anywhere;min-width:10ch;max-width:24ch}
.pvb{font-size:14px}
@media(max-width:619px){table.gl tr{display:grid;grid-template-columns:auto 1fr;gap:0 10px;border-top:1px solid var(--line2);padding:6px 0}table.gl td{border:0;padding:0}table.gl td:nth-child(2){max-width:none}table.gl td:nth-child(3){grid-column:1/-1;color:var(--mut);margin-top:2px}#pv{position:fixed;inset:auto 0 0 0;margin:0;width:100%;max-width:none;max-height:94dvh;border-radius:18px 18px 0 0;border:0}#pv .pv-h,#pv .pv-b,#pv .pv-f{padding-left:14px;padding-right:14px}ol.steps{padding-left:18px}pre.cmd{font-size:11.5px;padding:8px 9px}#pv .pv-f .acts button{padding:8px 12px;min-height:42px}}
`;document.head.append(st)}
function parsePlan(t){ // API lines: do|undo|commit<TAB>run|try<TAB>cmd · sub · file · nft
  const P={what:'',do:[],undo:[],commit:[],file:[],nft:[]};let last=null;
  t.split('\n').forEach(l=>{const c=l.split('\t');
    if(c[0]=='what')P.what=c[1];
    else if(c[0]=='do'||c[0]=='undo'||c[0]=='commit'){last={try:c[1]=='try',cmd:c.slice(2).join('\t'),sub:[]};P[c[0]].push(last)}
    else if(c[0]=='sub'&&last)last.sub.push(c[1]);
    else if(c[0]=='file')P.file.push(c[2]);
    else if(c[0]=='nft')P.nft.push(c[1]);});
  return P;
}
const words=c=>{const o=[];let cur='',q='';for(const ch of c){if(q){cur+=ch;if(ch==q)q=''}else if(ch=="'"||ch=='"'){q=ch;cur+=ch}else if(ch==' '){if(cur)o.push(cur);cur=''}else cur+=ch}if(cur)o.push(cur);return o};
const unq=w=>w.startsWith('"${')?'(hidden: '+w.slice(3,w.indexOf(':'))+')':w.replace(/'\\''/g,"'").replace(/^'|'$/g,'');
const TYPES={wifi:'Wi-Fi',gsm:'mobile data',ethernet:'wired / USB Ethernet'};
const GL={type:'Kind of connection',ifname:'Which network interface it uses (* = whichever modem appears)',
 'connection.autoconnect':'Start by itself when possible (at boot, when in range)','connection.autoconnect-priority':'When several profiles could start, the higher number wins',
 'connection.autoconnect-retries':'How often to retry after a failure (0 = keep trying)',
 '802-11-wireless.ssid':'Network name','802-11-wireless.mode':'ap = be a hotspot · infrastructure = join a network','802-11-wireless.band':'bg = 2.4 GHz (the stick has no 5 GHz)',
 '802-11-wireless.channel':'Radio channel (0 = pick automatically)','802-11-wireless.hidden':'Don’t broadcast the network name',
 '802-11-wireless-security.key-mgmt':'wpa-psk = WPA2-Personal, a shared password','802-11-wireless-security.proto':'rsn = WPA2 only (no old WPA1)',
 '802-11-wireless-security.pairwise':'ccmp = AES encryption only','802-11-wireless-security.group':'ccmp = AES for broadcast traffic too',
 '802-11-wireless-security.pmf':'Protected management frames off, for compatibility with older devices','802-11-wireless-security.psk':'The Wi-Fi password',
 'ipv4.method':'shared = hand out addresses and share the internet (DHCP, DNS, NAT) · auto = get an address by DHCP · manual = fixed address',
 'ipv4.addresses':'The stick’s address and network size','ipv4.gateway':'Where to send internet traffic','ipv4.dns':'Name servers',
 'ipv6.method':'ignore = no IPv6 · auto = IPv6 if offered','ipv4.route-metric':'Route cost: lower wins when Wi-Fi and mobile data are both up (Wi-Fi is 600)',
 'ipv6.route-metric':'The same, for IPv6','gsm.apn':'Your carrier’s access point name','gsm.auto-config':'Look the APN up in NetworkManager’s carrier database',
 'gsm.username':'Carrier login (rarely needed)','gsm.password':'Carrier password (rarely needed)','gsm.pin':'SIM PIN','gsm.home-only':'yes = no data while roaming'};
function why(c){
  const w=words(c),v=w.map(unq);let m;
  if(c.startsWith('# '))return '';
  if(v[0]=='nmcli'){
    const s=v.slice(1).filter((x,i,a)=>x!='--wait'&&a[i-1]!='--wait').join(' '),wait=v[v.indexOf('--wait')+1];
    if(m=s.match(/^connection delete id (\S+)\.prev$/))return `Delete any old copy of ${m[1]} left by an earlier change.`;
    if(m=s.match(/^connection modify id (\S+) connection\.id (\S+)\.prev/))return `Rename the current ${m[1]} to ${m[2]}.prev and stop it starting by itself. It’s kept so the change can be undone.`;
    if(m=s.match(/^connection modify id (\S+)\.prev connection\.id (\S+)/))return `Rename ${m[1]}.prev back to ${m[2]}: the settings you had before.`;
    if(m=s.match(/^connection add con-name (\S+) type (\S+)/))return `Create the profile ${m[1]} (${TYPES[m[2]]||m[2]}) with these settings. A profile is NetworkManager’s saved recipe for one connection.`;
    if(m=s.match(/^connection delete id (\S+)/))return `Delete the profile ${m[1]}.`;
    if(m=s.match(/^connection up (?:id )?(\S+)/))return `Start ${m[1]}${wait?`, waiting up to ${wait} s for it to connect`:''}. If it fails, this step fails.`;
    if(m=s.match(/^connection down (?:id )?(\S+)/))return `Stop ${m[1]}.`;
    if(m=s.match(/^connection modify uuid \S+ connection\.autoconnect (\w+) connection\.autoconnect-priority (-?\d+)/))return `Put back whether one existing Wi-Fi/modem profile starts by itself (${m[1]}, priority ${m[2]}), as it is now.`;
    if(m=s.match(/^connection modify uuid \S+ connection\.autoconnect no\s+#\s*(.*)/))return `Stop the other profile “${m[1]}” starting by itself, so it doesn’t fight the wizard for the Wi-Fi.`;
    if(m=s.match(/^connection modify uuid \S+ connection\.autoconnect (\w+)/))return m[1]=='no'?'Stop a profile the wizard doesn’t manage from starting by itself, so it doesn’t take over.':'Let that profile start by itself again, as before.';
    if(m=s.match(/^connection modify (?:id )?(\S+) connection\.autoconnect (\w+)(?: connection\.autoconnect-priority (-?\d+))?/))return `${m[1]}: ${m[2]=='yes'?'start by itself':'don’t start by itself'}${m[3]!=null?`, priority ${m[3]} (higher wins)`:''}.`;
    if(m=s.match(/^radio (wifi|wwan) (on|off)/))return `Turn the ${m[1]=='wifi'?'Wi-Fi':'mobile data'} radio ${m[2]}.`;
  }
  if(v[0]=='onw-wifi')return {ap:'Switch the Wi-Fi to hotspot mode. onw-wifi is a small helper script on the stick; its steps:',
    client:'Join the saved network. onw-wifi is a small helper script on the stick; its steps:',off:'Turn the Wi-Fi radio off (helper script onw-wifi):'}[v[1]]||'Wi-Fi helper script.';
  if(v[0]=='onw-fwreq')return v[1].endsWith('.prev')?'Ask the firewall service to load the settings you have now.':'Ask the firewall service (running as root) to check these settings and load its nftables rules. Waits for its answer; if it rejects them, the change fails.';
  if(v[0]=='tailscale'&&v[1]=='set'){const g=k=>(v.find(x=>x.startsWith('--'+k+'='))||'').split('=')[1];
    return `Tailscale: exit node ${g('exit-node')||'none'} · LAN access while using it: ${g('exit-node-allow-lan-access')} · offer this stick as an exit node: ${g('advertise-exit-node')}.`}
  if(v[0]=='tailscale'&&v[1]=='login')return 'Start a Tailscale login. It prints a link to approve this stick, shown in the bottom bar.';
  if(v[0]=='systemctl'&&v[1]=='reboot')return 'Restart the stick.';
  return '';
}
function cmdHTML(c){ // multi-line for long commands (still valid shell), secrets highlighted
  const w=words(c);let lines=[w.slice(0,6).join(' ')];
  if(w.length>8&&w[0]=='nmcli'&&w.includes('add')){const i=w.indexOf('type');lines=[w.slice(0,i).join(' ')];for(let k=i;k<w.length;k+=2)lines.push('  '+w[k]+' '+(w[k+1]||''))}
  else lines=[c];
  return esc(lines.join(' \\\n')).replace(/&#34;\$\{(\w+):\?\}&#34;/g,'<span class="sec" title="hidden: set this variable to use the command yourself">"${$1:?}"</span>');
}
function glossary(c){
  const w=words(c);if(!(w[0]=='nmcli'&&w.includes('add')))return '';const i=w.indexOf('type');const rows=[];
  for(let k=i;k<w.length;k+=2)if(GL[w[k]])rows.push(`<tr><td>${esc(w[k])}</td><td>${esc(unq(w[k+1]||''))}</td><td>${esc(GL[w[k]])}</td></tr>`);
  return rows.length?`<details class="gl"><summary>What these ${rows.length} settings mean</summary><table class="gl">${rows.join('')}</table></details>`:'';
}
function stepHTML(x,undo){
  const inner=x.sub.length?`<ol class="inner">${x.sub.map(c=>c.startsWith('# ')?`<li><span class="why">${esc(c.slice(2))}</span></li>`:`<li><code>${esc(c)}</code>${why(c)?`<div class="why">${esc(why(c))}</div>`:''}</li>`).join('')}</ol>`:'';
  const d=why(x.cmd).replace(x.try||undo?' If it fails, this step fails.':'@@','');
  return `<li><pre class="cmd">${cmdHTML(x.cmd)}</pre><p class="why">${esc(d)}${x.try&&!undo?' <span class="hint">(If this fails, it’s ignored and the change carries on.)</span>':''}</p>${glossary(x.cmd)}${inner}</li>`;
}
let pvPlan=null,pvRes=null;
function showPlan(P,what,canApply,note){
  pvPlan=P;$('#pv-what').innerHTML=`<b>${esc(what||P.what)}</b>`;
  const n=P.do.length,fw=P.file.length;
  let h=`<p class="hint">${note?esc(note):`These are the exact commands the stick will run, in order. Nothing has run yet. They run as the unprivileged user <code>onw</code>, which NetworkManager allows to change network settings and nothing else.`}</p>`;
  h+=`<h3>Runs now: ${n} step${n==1?'':'s'}</h3><ol class="steps">${P.do.map(x=>stepHTML(x)).join('')}</ol>`;
  if(fw)h+=`<h3>Firewall settings it will save</h3><p class="hint">To <code>/etc/onw/firewall.conf</code>. The root service turns them into the nftables rules below.</p><pre class="cmd">${esc(P.file.join('\n'))}</pre>`
    +(P.nft.length?`<details class="gl"><summary>The nftables rules it will load (${P.nft.length} lines)</summary><pre class="cmd" style="max-height:340px;overflow:auto">${esc(P.nft.join('\n'))}</pre></details>`:'');
  if(P.undo.length)h+=`<h3>Undo, if needed</h3><p class="hint">Runs only if a step above fails, or if you chose <b>Try for 60 s</b> and nobody pressed Keep. It puts things back as they are right now, in this order, carrying on past any step that fails.</p><ol class="steps">${P.undo.map(x=>stepHTML(x,1)).join('')}</ol>`;
  if(P.commit.length)h+=`<h3>Cleanup, once kept</h3><ol class="steps">${P.commit.map(x=>stepHTML(x,1)).join('')}</ol>`;
  h+=`<p class="hint">To make this change yourself, copy it as a script, or see the <a href="https://github.com/jduckles/openstick-network-wizard/blob/main/docs/command-templates.md" target="_blank" rel="noopener">command templates</a>.</p>`;
  $('#pv-b').innerHTML=h;$('#pv-go').hidden=!canApply;$('#pv').scrollTop=0;
  return new Promise(res=>{pvRes=res;$('#pv').showModal();(canApply?$('#pv-go'):$('#pv-x')).focus({preventScroll:true});$('#pv').scrollTop=0});
}
$('#pv-go').onclick=()=>{const r=pvRes;pvRes=null;$('#pv').close();r&&r(true)};
$('#pv-x').onclick=()=>$('#pv').close();
$('#pv').addEventListener('close',()=>{const r=pvRes;pvRes=null;r&&r(false)});
function script(P){ // the same steps as a shell script, without the wizard's automatic undo
  const all=[...P.do,...P.undo].map(x=>x.cmd).join(' '),secrets=[...new Set([...all.matchAll(/\$\{(\w+):\?\}/g)].map(m=>m[1]))];
  const L=['#!/bin/sh',`# ${P.what}`,`# From OpenStick Network Wizard's command preview, ${new Date().toLocaleString()}.`,
    '# The same steps the wizard runs, without its automatic undo.','# Run on the stick as root (sudo sh this-file.sh) or as a member of the netadmin group.','set -e'];
  if(secrets.length){L.push('','# Set the secrets first, e.g.  WIFI_PASSWORD=\'…\' sh this-file.sh');secrets.forEach(s=>L.push(`: "\${${s}:?set ${s} first}"`))}
  L.push('');
  P.do.forEach(x=>{
    if(x.cmd.startsWith('onw-fwreq ')){L.push('# Firewall: write the settings, then load them. Needs root.','cat > /etc/onw/firewall.conf <<\'EOF\'',...P.file,'EOF','onw-firewall apply');return}
    const d=why(x.cmd);if(d)L.push('# '+d.replace(/\n/g,' '));
    L.push(x.cmd+(x.try?' || true':''));
    x.sub.forEach(c=>L.push('#   '+c.replace(/^# /,'')));
  });
  if(P.undo.length){L.push('','# To undo by hand, run these in order:');P.undo.forEach(x=>L.push('#   '+(x.cmd.startsWith('onw-fwreq ')?'(restore your previous /etc/onw/firewall.conf, then) onw-firewall apply':x.cmd)))}
  if(P.commit.length){L.push('','# Once you are happy with it:');P.commit.forEach(x=>L.push('# '+x.cmd))}
  return L.join('\n')+'\n';
}
$('#pv-copy').onclick=async()=>{const t=script(pvPlan),b=$('#pv-copy');
  try{await navigator.clipboard.writeText(t)}catch(_){const a=document.createElement('textarea');a.value=t;a.style.position='fixed';a.style.opacity=0;$('#pv').append(a);a.select();try{document.execCommand('copy')}catch(_){}a.remove()}
  b.textContent='Copied';setTimeout(()=>b.textContent='Copy as script',1600)};
$('#pv-dl').onclick=()=>{const a=document.createElement('a');a.href=URL.createObjectURL(new Blob([script(pvPlan)],{type:'text/x-sh'}));
  a.download='onw-'+(pvPlan.what||'change').toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'').slice(0,40)+'.sh';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),5000)};

window.onwPv={parse:parsePlan,show:showPlan};
