// SPDX-License-Identifier: MIT · Copyright (c) 2026 Jonah Duckles · openstick-network-wizard
// Minimal QR encoder: byte mode, EC level M, versions 1-10. Returns a boolean matrix.
function qr(text){
  const bytes=[...new TextEncoder().encode(text)];
  // [ec codewords per block, [blocks, data codewords]...] for EC level M
  const T=[0,[10,[1,16]],[16,[1,28]],[26,[1,44]],[18,[2,32]],[24,[2,43]],[16,[4,27]],[18,[4,31]],[22,[2,38],[2,39]],[22,[3,36],[2,37]],[26,[4,43],[1,44]]];
  const AL=[0,[],[6,18],[6,22],[6,26],[6,30],[6,34],[6,22,38],[6,24,42],[6,26,46],[6,28,50]];
  let v=1,cap;
  for(;v<=10;v++){cap=T[v].slice(1).reduce((s,[n,d])=>s+n*d,0);if(4+(v<10?8:16)+8*bytes.length<=cap*8)break}
  if(v>10)throw Error('too long for QR');
  const bits=[],push=(x,n)=>{for(let i=n-1;i>=0;i--)bits.push(x>>>i&1)};
  push(4,4);push(bytes.length,v<10?8:16);bytes.forEach(b=>push(b,8));
  push(0,Math.min(4,cap*8-bits.length));while(bits.length%8)bits.push(0);
  const data=[];for(let i=0;i<bits.length;i+=8)data.push(parseInt(bits.slice(i,i+8).join(''),2));
  for(let p=0xEC;data.length<cap;p^=0xEC^0x11)data.push(p);
  // Reed-Solomon over GF(256), poly 0x11D
  const mul=(x,y)=>{let z=0;for(let i=7;i>=0;i--){z=(z<<1)^((z>>>7)*0x11D);z^=((y>>>i)&1)*x}return z};
  const ecn=T[v][0],div=Array(ecn).fill(0);div[ecn-1]=1;
  for(let i=0,r=1;i<ecn;i++){for(let j=0;j<ecn;j++){div[j]=mul(div[j],r);if(j+1<ecn)div[j]^=div[j+1]}r=mul(r,2)}
  const rs=d=>{const r=Array(ecn).fill(0);for(const b of d){const f=b^r.shift();r.push(0);div.forEach((c,i)=>r[i]^=mul(c,f))}return r};
  const blocks=[];let k=0;
  for(const [n,d] of T[v].slice(1))for(let i=0;i<n;i++){const b=data.slice(k,k+=d);blocks.push([b,rs(b)])}
  const cw=[],maxd=Math.max(...blocks.map(b=>b[0].length));
  for(let i=0;i<maxd;i++)blocks.forEach(b=>i<b[0].length&&cw.push(b[0][i]));
  for(let i=0;i<ecn;i++)blocks.forEach(b=>cw.push(b[1][i]));
  // modules
  const N=v*4+17,M=[...Array(N)].map(()=>Array(N).fill(false)),F=[...Array(N)].map(()=>Array(N).fill(false));
  const set=(x,y,d)=>{M[y][x]=d;F[y][x]=true};
  for(let i=0;i<N;i++){set(6,i,i%2==0);set(i,6,i%2==0)}
  const finder=(cx,cy)=>{for(let dy=-4;dy<=4;dy++)for(let dx=-4;dx<=4;dx++){const x=cx+dx,y=cy+dy,d=Math.max(Math.abs(dx),Math.abs(dy));if(x>=0&&x<N&&y>=0&&y<N)set(x,y,d!=2&&d!=4)}};
  finder(3,3);finder(N-4,3);finder(3,N-4);
  const al=AL[v];al.forEach((a,i)=>al.forEach((b,j)=>{if((i==0&&j==0)||(i==0&&j==al.length-1)||(i==al.length-1&&j==0))return;
    for(let dy=-2;dy<=2;dy++)for(let dx=-2;dx<=2;dx++)set(a+dx,b+dy,Math.max(Math.abs(dx),Math.abs(dy))!=1)}));
  const fmt=mask=>{const d=0<<3|mask;let r=d;for(let i=0;i<10;i++)r=(r<<1)^((r>>>9)*0x537);const b=(d<<10|r)^0x5412,g=i=>(b>>>i&1)==1;
    for(let i=0;i<=5;i++)set(8,i,g(i));set(8,7,g(6));set(8,8,g(7));set(7,8,g(8));for(let i=9;i<15;i++)set(14-i,8,g(i));
    for(let i=0;i<8;i++)set(N-1-i,8,g(i));for(let i=8;i<15;i++)set(8,N-15+i,g(i));set(8,N-8,true)};
  fmt(0);
  if(v>=7){let r=v;for(let i=0;i<12;i++)r=(r<<1)^((r>>>11)*0x1F25);const b=v<<12|r;
    for(let i=0;i<18;i++){const d=(b>>>i&1)==1,a=N-11+i%3,c=i/3|0;set(a,c,d);set(c,a,d)}}
  let i=0;
  for(let right=N-1;right>=1;right-=2){if(right==6)right=5;
    for(let vert=0;vert<N;vert++)for(let j=0;j<2;j++){const x=right-j,up=((right+1)&2)==0,y=up?N-1-vert:vert;
      if(!F[y][x]&&i<cw.length*8){M[y][x]=(cw[i>>>3]>>>(7-(i&7))&1)==1;i++}}}
  const MS=[(x,y)=>(x+y)%2,(x,y)=>y%2,(x,y)=>x%3,(x,y)=>(x+y)%3,(x,y)=>((x/3|0)+(y/2|0))%2,(x,y)=>x*y%2+x*y%3,(x,y)=>(x*y%2+x*y%3)%2,(x,y)=>((x+y)%2+x*y%3)%2];
  const apply=m=>{for(let y=0;y<N;y++)for(let x=0;x<N;x++)if(!F[y][x]&&MS[m](x,y)==0)M[y][x]=!M[y][x]};
  const score=()=>{let s=0,dark=0;
    for(let a=0;a<N;a++)for(const row of [0,1]){let run=1;for(let b=1;b<N;b++){const p=row?M[a][b-1]:M[b-1][a],c=row?M[a][b]:M[b][a];
      if(c==p){run++;if(run==5)s+=3;else if(run>5)s++}else run=1}}
    for(let y=0;y<N-1;y++)for(let x=0;x<N-1;x++){const c=M[y][x];if(c==M[y][x+1]&&c==M[y+1][x]&&c==M[y+1][x+1])s+=3}
    M.forEach(r=>r.forEach(c=>dark+=c));return s+10*Math.floor(Math.abs(dark*20/(N*N)-10))};
  let best=0,bs=1e9;for(let m=0;m<8;m++){apply(m);fmt(m);const s=score();if(s<bs){bs=s;best=m}apply(m)}
  apply(best);fmt(best);return M;
}
