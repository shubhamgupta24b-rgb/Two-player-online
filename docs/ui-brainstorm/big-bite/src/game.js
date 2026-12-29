'use strict';
const $=id=>document.getElementById(id),root=$('g'),cv=$('fx'),X=cv.getContext('2d',{alpha:false});
const Q=new URLSearchParams(location.search),STATE=Q.get('state'),AT=+(Q.get('t')||0);
const calm=matchMedia('(prefers-reduced-motion: reduce)').matches;
let seed=Q.has('seed')?+Q.get('seed'):STATE?5:(Math.random()*1e9|0);
const rnd=()=>{seed=seed+0x6D2B79F5|0;let t=Math.imul(seed^seed>>>15,1|seed);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296};
const rr=(a,b)=>a+(b-a)*rnd(),clamp=(v,a,b)=>v<a?a:v>b?b:v,mix=(a,b,k)=>a+(b-a)*k,wrap=a=>{while(a>Math.PI)a-=2*Math.PI;while(a<-Math.PI)a+=2*Math.PI;return a};
const {PI,cos,sin,hypot,atan2,sqrt,floor,ceil,min,max,abs}=Math;
const ID='@@ID@@',NONE=8,NAMES=['You','Mango','Ziggy','Juno','Taco','Pepper','Nova','Biscuit'],DUEL=[1,0];
/* skins.js draws every character and land texture once; the game only stamps them */
const mk=n=>{const c=document.createElement('canvas');c.width=c.height=n;return c};
const ART=SKINS.map(k=>{const a=mk(256),x=a.getContext('2d');x.scale(2.56,2.56);x.translate(50,50);k.draw(x);const t=mk(256),y=t.getContext('2d');y.fillStyle=k.land;y.fillRect(0,0,256,256);k.tile(y);const s=mk(64);s.getContext('2d').drawImage(a,0,0,64,64);
  const pat=X.createPattern(t,'repeat');pat.setTransform(new DOMMatrix().scale(11.6/256));return{face:a,pat,url:s.toDataURL(),tile:t.toDataURL()}});
const sk=p=>SKINS[p.skin],rgb=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16));
let mine=0;try{mine=clamp(+(localStorage.getItem(ID+'-skin')||0),0,SKINS.length-1)}catch(e){}
/* rivals never wear a colour close to yours */
function cast(duel){if(duel)return DUEL;const me=rgb(SKINS[mine].land),far=[...Array(8).keys()].filter(i=>i!==mine).sort((a,b)=>{const d=i=>rgb(SKINS[i].land).reduce((t,v,k)=>t+(v-me[k])**2,0);return d(b)-d(a)}).slice(0,7);return[mine,...far]}

/* =====================================================================
   RULES. World units match the app's cells; the land grid is F times finer.
   ===================================================================== */
const F=3,DT=1/60,SPEED=9.2,TURN=5.2,ROUND=90;
let A=null; // the arena in play
function arena(duel,bots){const a=duel?19:49,b=duel?clamp(a*(H/W)*.955,25,43):49,n=duel?3.4:2,GW=ceil(a*2+2)*F,GH=ceil(b*2+2)*F,N=GW*GH;
  const g={duel,a,b,n,GW,GH,N,ox:GW/F/2,oy:GH/F/2,own:new Uint8Array(N).fill(NONE),tr:new Uint8Array(N).fill(NONE),seq:new Int32Array(N),live:new Uint8Array(N),shape:new Float32Array(N),cells:0,level:1,ring:0,
    time:0,wait:.5,steps:0,over:false,P:[],
    land:[],old:[],until:[],waves:[],dirty:new Set(Array(bots).keys())};
  A=g;const wear=cast(duel);for(let i=0;i<N;i++){const d=level(((i%GW)+.5)/F-g.ox,((i/GW|0)+.5)/F-g.oy);g.shape[i]=d;if(d<=1){g.live[i]=1;g.cells++}}
  for(let i=0;i<bots;i++){const t=duel?(i?-PI/2:PI/2):PI/2+2*PI*i/bots,d=duel?b*.66:a*.62,x=cos(t)*d,y=sin(t)*d;
    const p={i,skin:wear[i],x,y,px:x,py:y,ang:t+PI,aim:t+PI,alive:true,human:false,pts:[],len:0,n:0,land:0,sx:0,sy:0,kills:0,brain:{risk:rr(.7,1.5),hunt:rnd()<.55,plan:[]},num:null,place:0,back:0};g.P.push(p);
    disc(x,y,3,k=>{if(g.live[k])g.own[k]=i})}
  recount();return g}
const level=(x,y)=>Math.pow(Math.pow(abs(x)/A.a,A.n)+Math.pow(abs(y)/A.b,A.n),1/A.n);
const cell=(x,y)=>{const c=floor((x+A.ox)*F),r=floor((y+A.oy)*F);return c<0||r<0||c>=A.GW||r>=A.GH?-1:r*A.GW+c};
function disc(x,y,r,f){const c0=floor((x-r+A.ox)*F),c1=ceil((x+r+A.ox)*F),r0=floor((y-r+A.oy)*F),r1=ceil((y+r+A.oy)*F);for(let R=max(0,r0);R<=min(A.GH-1,r1);R++)for(let C=max(0,c0);C<=min(A.GW-1,c1);C++){const dx=(C+.5)/F-A.ox-x,dy=(R+.5)/F-A.oy-y;if(dx*dx+dy*dy<=r*r)f(R*A.GW+C)}}
function recount(){const{P,own,GW,N}=A;for(const p of P)p.land=p.sx=p.sy=0;for(let i=0;i<N;i++){const o=own[i];if(o<NONE){const p=P[o];p.land++;p.sx+=i%GW;p.sy+=i/GW|0}}}
const share=p=>p.alive?p.land/A.cells:0,rank=()=>A.P.filter(p=>p.alive).sort((a,b)=>b.land-a.land);
const pct=p=>{const v=share(p)*100;return p.land?max(1,Math.round(v)):0};

function capture(p){const{own,tr,N,GW,GH,live}=A,was=p.land;const old=own.slice();
  for(let i=0;i<N;i++)if(tr[i]===p.i){tr[i]=NONE;if(live[i])own[i]=p.i}
  // whatever the outside cannot reach is enclosed
  const seen=new Uint8Array(N),q=new Int32Array(N);let h=0,t=0;for(let i=0;i<N;i++)if(!live[i]){seen[i]=1;q[t++]=i}
  while(h<t){const i=q[h++],x=i%GW;if(x>0&&!seen[i-1]&&own[i-1]!==p.i){seen[i-1]=1;q[t++]=i-1}if(x<GW-1&&!seen[i+1]&&own[i+1]!==p.i){seen[i+1]=1;q[t++]=i+1}if(i>=GW&&!seen[i-GW]&&own[i-GW]!==p.i){seen[i-GW]=1;q[t++]=i-GW}if(i<N-GW&&!seen[i+GW]&&own[i+GW]!==p.i){seen[i+GW]=1;q[t++]=i+GW}}
  const got=[];for(let i=0;i<N;i++){if(!seen[i]&&live[i])own[i]=p.i;if(own[i]===p.i&&old[i]!==p.i)got.push(i)}
  p.pts=[];p.len=p.n=0;recount();const lost=new Set;for(const i of got)if(old[i]<NONE)lost.add(old[i]);A.dirty.add(p.i);lost.forEach(k=>A.dirty.add(k));gained(got,p,lost);
  const k=clamp((p.land-was)/A.cells*14,0,1);if(p.human){pops.push({p,x:p.x,y:p.y,t:T,v:(p.land-was)/A.cells*100});snd.take(k);buzz(8+k*18|0)}
  for(const o of A.P)if(o!==p&&o.alive&&!o.land)kill(o,p,'land')}

function kill(p,by,how){if(!p.alive)return;p.place=A.P.filter(o=>o.alive).length;p.alive=false;p.how=how;p.by=by;if(by)by.kills++;
  const{own,tr,N}=A;ghosts.push({c:p.skin,path:A.land[p.i],t:T});for(let i=0;i<N;i++){if(tr[i]===p.i)tr[i]=NONE;if(own[i]===p.i)own[i]=NONE}
  p.last=p.land/A.cells;p.land=0;p.pts=[];p.n=0;p.back=T+rr(2,4);A.dirty.add(p.i);A.old[p.i]=null;shatter(p);
  const near=p.human||by&&by.human;if(near)shake(p.human?12:6);if(near||onScreen(p))snd.out(near?1:.4);if(near)buzz([20,40,60])}

function step(){const g=A,{P}=g;if(g.over||g.wait>0){g.wait-=DT;for(const p of P){p.px=p.x;p.py=p.y}return}g.steps++;g.time+=DT;
  for(const p of P)if(p.alive&&!p.human&&(g.steps+p.i)%4===0)think(p);
  for(const p of P){p.px=p.x;p.py=p.y;if(!p.alive)continue;p.ang=wrap(p.ang+clamp(wrap(p.aim-p.ang),-TURN*DT,TURN*DT));
    const v=SPEED*(g.duel?.86:1);p.x+=cos(p.ang)*v*DT;p.y+=sin(p.ang)*v*DT;
    // the edge does not kill: you slide along it
    p.slide=false;const lv=level(p.x,p.y),lim=g.level*(1-.55/min(g.a,g.b)/g.level);if(lv>lim){p.x*=lim/lv;p.y*=lim/lv;p.slide=true}}
  const cuts=[];
  for(const p of P){if(!p.alive)continue;const c=cell(p.x,p.y);if(c<0)continue;const t=g.tr[c];
    if(t<NONE&&t!==p.i&&P[t].alive)cuts.push([P[t],p]);else if(t===p.i&&p.n-g.seq[c]>22)cuts.push([p,p])}
  for(const[v,by]of cuts){if(!v.alive||!by.alive)continue;if(v!==by&&cuts.some(([a,b])=>a===by&&b===v)&&v.len<by.len)continue;kill(v,by===v?null:by,by===v?'self':'cut')}
  for(const p of P){if(!p.alive)continue;const c=cell(p.x,p.y);if(g.own[c]===p.i){if(p.n)capture(p);p.len=0;continue}
    if(!p.n)p.pts.push([p.px,p.py]);p.n++;p.len+=hypot(p.x-p.px,p.y-p.py);disc(p.x,p.y,p.slide?.95:.5,k=>{if(g.live[k]&&g.tr[k]!==p.i&&(g.tr[k]===NONE||!P[g.tr[k]].alive)){g.tr[k]=p.i;g.seq[k]=p.n}});
    if(p.n%3===0)p.pts.push([p.x,p.y])}
  if(g.duel){if(P.some(p=>!p.alive)||g.time>=ROUND)finish();return}
  for(const p of P)if(!p.alive&&!p.human&&T>p.back)comeBack(p);
  if(P[0].human&&!P[0].alive||P.some(p=>share(p)>.985))finish()}
/* a beaten computer player starts again on free ground, away from everyone */
function comeBack(p){const g=A;let best=null,bd=5;for(let i=0;i<30;i++){const t=rr(0,2*PI),d=sqrt(rnd())*g.a*.85,x=cos(t)*d,y=sin(t)*d;let free=true;disc(x,y,3.4,k=>{if(!g.live[k]||g.own[k]!==NONE||g.tr[k]!==NONE)free=false});if(!free)continue;let m=1e9;for(const o of g.P)if(o.alive)m=min(m,hypot(o.x-x,o.y-y));if(m>bd){bd=m;best=[x,y]}}
  if(!best){p.back=T+2;return}[p.x,p.y]=best;p.px=p.x;p.py=p.y;p.ang=p.aim=rr(-3,3);p.alive=true;p.born=T;p.len=p.n=0;p.pts=[];p.brain.plan=[];p.kills=0;disc(p.x,p.y,3,k=>{g.own[k]=p.i});recount();g.dirty.add(p.i)}
function finish(){const g=A;g.over=true;g.overAt=T;const r=rank();g.win=r[0]||null;r.forEach((p,i)=>p.place=i+1);if(mode!=='demo')ended()}

/* computer players: loop out and home, run when threatened, some go hunting */
function think(p){const g=A,b=p.brain,x=p.x,y=p.y,home=g.own[cell(x,y)]===p.i,edge=1;let to=null;
  const hx=p.land?(p.sx/p.land+.5)/F-g.ox:0,hy=p.land?(p.sy/p.land+.5)/F-g.oy:0;let H=[hx,hy];if(g.own[cell(hx,hy)]!==p.i&&p.pts.length)H=p.pts[0];
  while(b.plan.length&&hypot(b.plan[0][0]-x,b.plan[0][1]-y)<1.5)b.plan.shift();
  if(home&&!p.n){if(!b.plan.length){let a=rr(0,2*PI);if(level(x,y)>edge*.62)a=atan2(-y,-x)+rr(-1.1,1.1);const o=rr(6,14)*b.risk+sqrt(p.land/F/F)*.45,s=rr(5,12)*b.risk,q=a+(rnd()<.5?1:-1)*PI/2;b.plan=[[x+cos(a)*o,y+sin(a)*o],[x+cos(a)*o+cos(q)*s,y+sin(a)*o+sin(q)*s]]}to=b.plan[0]}
  else{const dh=hypot(x-H[0],y-H[1]);let th=1e9;for(const o of g.P)if(o!==p&&o.alive){for(let i=0;i<p.pts.length;i+=5)th=min(th,hypot(o.x-p.pts[i][0],o.y-p.pts[i][1]));th=min(th,hypot(o.x-x,o.y-y))}
    if(th<dh*.8+2/b.risk||p.len>44*b.risk){b.plan=[];to=H}else to=b.plan[0]||H}
  if(b.hunt||home){let bd=b.hunt?9:6;for(const o of g.P)if(o!==p&&o.alive&&o.pts.length>6)for(let i=0;i<o.pts.length;i+=3){const d=hypot(o.pts[i][0]-x,o.pts[i][1]-y);if(d<bd&&(home||p.len<20)){bd=d;to=o.pts[i]}}}
  if(level(to[0],to[1])>edge*.94){const k=edge*.9/level(to[0],to[1]);to=[to[0]*k,to[1]*k]}if(level(x,y)>edge)to=[0,0];
  const want=atan2(to[1]-y,to[0]-x);let best=-1,ba=want;for(const d of[0,.35,-.35,.7,-.7,1.1,-1.1,1.6,-1.6,2.2,-2.2,2.9]){const k=clear(p,want+d);if(k>best){best=k;ba=want+d}if(k>=16)break}p.aim=wrap(ba)}
function clear(p,a){let x=p.x,y=p.y,h=p.ang;for(let i=0;i<16;i++){for(let j=0;j<3;j++){h=wrap(h+clamp(wrap(a-h),-TURN/30,TURN/30));x+=cos(h)*SPEED/30;y+=sin(h)*SPEED/30;const c=cell(x,y);if(c<0||!A.live[c])return i;if(A.tr[c]===p.i&&p.n-A.seq[c]>14)return i;if(p.n&&A.own[c]===p.i)return 16}}return 16}

/* =====================================================================
   LAND OUTLINES: the grid is traced into smooth shapes, only when it changes
   ===================================================================== */
let acc=0,ghosts=[],pops=[],bits=[],T=0;
const posOf=i=>[((i%A.GW)+.5)/F-A.ox,((i/A.GW|0)+.5)/F-A.oy];
/* two exits per grid corner are enough; the buffers are reused so tracing does not stall a frame */
let nxA=new Int32Array(0),nxB;
function outline(has,cells){const{GW,GH}=A,V=GW+1;if(nxA.length<V*(GH+1)){nxA=new Int32Array(V*(GH+1)).fill(-1);nxB=new Int32Array(V*(GH+1)).fill(-1)}
  const from=[],add=(a,b)=>{if(nxA[a]<0)nxA[a]=b;else nxB[a]=b;from.push(a)};
  for(let n=0;n<cells.length;n++){const i=cells[n],c=i%GW,r=(i-c)/GW,v=r*V+c;if(r===0||!has(i-GW))add(v,v+1);if(c===GW-1||!has(i+1))add(v+1,v+1+V);if(r===GH-1||!has(i+GW))add(v+1+V,v+V);if(c===0||!has(i-1))add(v+V,v)}
  const path=new Path2D();for(const s of from)while(nxA[s]>=0){const lx=[],ly=[];let v=s;do{lx.push(v%V);ly.push(v/V|0);let o;if(nxB[v]>=0){o=nxB[v];nxB[v]=-1}else{o=nxA[v];nxA[v]=-1}v=o}while(v!==s&&v>=0);
    const n=lx.length;if(n<8)continue;let xs=Float32Array.from(lx),ys=Float32Array.from(ly),a=new Float32Array(n),b=new Float32Array(n);
    for(let k=0;k<6;k++){for(let i=0;i<n;i++){const p=i?i-1:n-1,q=i<n-1?i+1:0;a[i]=(xs[p]+2*xs[i]+xs[q])/4;b[i]=(ys[p]+2*ys[i]+ys[q])/4}[xs,a]=[a,xs];[ys,b]=[b,ys]}
    const px=i=>xs[i%n]/F-A.ox,py=i=>ys[i%n]/F-A.oy;path.moveTo((px(0)+px(2))/2,(py(0)+py(2))/2);let i=2;for(;i<n-1;i+=2)path.quadraticCurveTo(px(i),py(i),(px(i)+px(i+2))/2,(py(i)+py(i+2))/2);path.closePath()}
  return path}
function trace(){const g=A;if(!g.dirty.size)return;const by=[];for(const k of g.dirty)by[k]=[];const own=g.own;for(let i=0;i<g.N;i++){const l=by[own[i]];if(l)l.push(i)}
  for(const k of g.dirty)g.land[k]=by[k].length?outline(i=>own[i]===k,by[k]):null;g.dirty.clear()}
/* new land spreads out from where the loop closed; until the wave has passed, everyone involved keeps their old outline underneath */
function gained(list,p,lost){if(mode==='sim'||list.length<4)return;let R=0;for(const i of list){const[a,b]=posOf(i);R=max(R,hypot(a-p.x,b-p.y))}if(!p.human&&!onScreen(p,R*cam.s+80))return;
  const d=clamp(.2+R*.014,.24,.5);for(const k of[p.i,...lost]){if(!(A.until[k]>T))A.old[k]=A.land[k];A.until[k]=max(A.until[k]||0,T+d)}A.waves=A.waves.filter(w=>w.i!==p.i);A.waves.push({i:p.i,x:p.x,y:p.y,t:T,d,R:R+2.5})}

/* =====================================================================
   DRAWING
   ===================================================================== */
let W,H,D,cam={x:0,y:0,s:16,sh:0};
function layout(){W=root.clientWidth;H=root.clientHeight;D=min(devicePixelRatio||1,2);cv.width=W*D;cv.height=H*D}
const shake=v=>{cam.sh=max(cam.sh,calm?0:v)},TH=.8; // slab thickness
const toScreen=(x,y)=>[W/2+(x-cam.x)*cam.s,H/2+(y-cam.y)*cam.s];
const onScreen=(p,m=60)=>{const q=toScreen(p.x,p.y);return q[0]>-m&&q[0]<W+m&&q[1]>-m&&q[1]<H+m};
let star=null;const focus=()=>{if(mode!=='demo')return A.P[0];if(!star||!star.alive||!A.P.includes(star))star=rank()[0]||A.P[0];return star};
const between=()=>{const k=acc/DT;for(const p of A.P){p.rx=mix(p.px,p.x,k);p.ry=mix(p.py,p.y,k)}};
function moveCam(dt){between();const g=A,p=focus();let x=p.rx,y=p.ry,s=W/(26+clamp(sqrt(p.land/F/F)/34,0,1)*17);if(g.duel){x=0;y=0;s=min(W/(g.a*2+.9),H/(g.b*2+1.6))}
  const k=dt?1-Math.exp(-dt*9):1;cam.x=mix(cam.x,x,k);cam.y=mix(cam.y,y,k);cam.s=mix(cam.s,s,dt?1-Math.exp(-dt*2):1);cam.sh*=Math.exp(-dt*8)}
function rim(){const g=A,p=new Path2D();for(let i=0;i<120;i++){const t=i/120*2*PI,c=cos(t),s=sin(t),k=1/Math.pow(Math.pow(abs(c)/g.a,g.n)+Math.pow(abs(s)/g.b,g.n),1/g.n);p.lineTo(c*k,s*k)}p.closePath();return p}
const BOARD='#f2f6fa',LINE='#e1e9f1',OUT='#c3d0dc',OUT2='#a9b9c8';
const world=(dy=0)=>{const a=T*70,s=cam.s*D;X.setTransform(s,0,0,s,(W/2-cam.x*cam.s+sin(a)*cam.sh)*D,(H/2-(cam.y-dy)*cam.s+cos(a*1.3)*cam.sh)*D)};
function paint(dt){const g=A;trace();g.rim||=rim();X.setTransform(1,0,0,1,0,0);X.fillStyle=OUT;X.fillRect(0,0,cv.width,cv.height);
  world(.9);X.fillStyle=OUT2;X.fill(g.rim);world();X.fillStyle=BOARD;X.fill(g.rim);
  X.save();X.clip(g.rim);const x0=cam.x-W/2/cam.s,x1=cam.x+W/2/cam.s,y0=cam.y-H/2/cam.s,y1=cam.y+H/2/cam.s;X.strokeStyle=LINE;X.lineWidth=.09;X.beginPath();for(let x=ceil(x0/2)*2;x<x1;x+=2){X.moveTo(x,y0);X.lineTo(x,y1)}for(let y=ceil(y0/2)*2;y<y1;y+=2){X.moveTo(x0,y);X.lineTo(x1,y)}X.stroke();X.restore();
  for(const v of ghosts){const k=(T-v.t)/.45;if(!v.path)continue;X.globalAlpha=1-k;world(TH*k);X.fillStyle=ART[v.c].pat;X.fill(v.path);X.globalAlpha=1}
  // each land is a thick sheet: soft shadow, rind, pale rim, textured top
  const slab=(l,i)=>{const k=sk(g.P[i]);world(.95);X.fillStyle='rgba(70,95,120,.20)';X.fill(l);X.fillStyle=k.side;for(const d of[TH,TH*.62]){world(d);X.fill(l)}X.fillStyle=k.rim;world(TH*.27);X.fill(l);world();X.fillStyle=ART[g.P[i].skin].pat;X.fill(l)};
  g.waves=g.waves.filter(w=>T-w.t<w.d&&g.P[w.i].alive);g.land.forEach((l,i)=>{if(!g.P[i].alive)return;const o=g.until[i]>T?g.old[i]:l;if(o)slab(o,i)});
  for(const w of g.waves){const l=g.land[w.i];if(!l)continue;const k=(T-w.t)/w.d,q=1-(1-k)**3,rad=w.R*q;X.save();world();X.beginPath();X.arc(w.x,w.y,rad,0,7);X.clip();slab(l,w.i);X.restore();world()}
  if(g.duel)numbers(dt);
  X.lineCap='butt';X.lineJoin='round';for(const p of g.P)if(p.alive&&p.pts.length){const pt=p.pts;X.beginPath();X.moveTo(pt[0][0],pt[0][1]);for(let i=1;i<pt.length-1;i++)X.quadraticCurveTo(pt[i][0],pt[i][1],(pt[i][0]+pt[i+1][0])/2,(pt[i][1]+pt[i+1][1])/2);X.lineTo(p.rx,p.ry);X.strokeStyle=sk(p).side;X.lineWidth=1.3;X.globalAlpha=.9;X.stroke();X.strokeStyle=sk(p).trail;X.lineWidth=.95;X.globalAlpha=1;X.stroke();X.globalAlpha=1}
  const top=rank()[0];for(const p of[...g.P].sort((a,b)=>a.y-b.y))if(p.alive&&onScreen(p))block(p,p===top&&!g.duel);
  for(const b of bits){X.save();X.globalAlpha=clamp((b.life-b.t)*4,0,1);X.translate(b.x,b.y-b.z);X.rotate(b.r);X.fillStyle=b.c;X.beginPath();X.ellipse(0,0,b.s*.55,b.s*.4,0,0,7);X.fill();X.restore()}
  X.setTransform(D,0,0,D,0,0);X.textAlign='center';X.textBaseline='middle';X.lineJoin='round';
  if(!g.duel)for(const p of g.P)if(p.alive&&!p.human&&onScreen(p)&&(mode!=='demo'||p.i)){const q=toScreen(p.rx,p.ry);X.font='17px Barlow';X.lineWidth=4;X.strokeStyle='#fff';X.fillStyle='#33475b';const y=q[1]-cam.s*(p===top?4.3:3.3);X.strokeText(NAMES[p.i],q[0],y);X.fillText(NAMES[p.i],q[0],y)}
  for(const o of pops){const k=(T-o.t)/1.1,q=toScreen(o.x,o.y),t='+'+(o.v<10?o.v.toFixed(1):Math.round(o.v))+'%',z=22+min(16,o.v*1.6);X.save();X.globalAlpha=clamp((1-k)*3,0,1);X.translate(q[0],q[1]);if(g.duel&&o.p.i)X.rotate(PI);X.translate(0,-cam.s*1.8-34*(1-(1-k)**3));X.scale(min(1,k*9),min(1,k*9));X.font=z+'px Barlow';X.lineWidth=5;X.strokeStyle='#fff';X.fillStyle='#33475b';X.strokeText(t,0,0);X.fillText(t,0,0);X.restore()}}
function block(p,lead){const r=A.duel?2.85:2.4,k=p.born?1-(1-min(1,(T-p.born)*3.5))**3:1;X.save();X.translate(p.rx,p.ry);X.scale(k,k);
  X.fillStyle='rgba(40,58,82,.28)';X.beginPath();X.ellipse(.1,1.35,1.45,.55,0,0,7);X.fill();
  // always upright and still; the far player's character faces them
  X.translate(0,-.35);X.save();if(A.duel&&p.i)X.rotate(PI);X.drawImage(ART[p.skin].face,-r,-r,2*r,2*r);X.restore();
  if(lead){X.translate(0,-2.4);X.fillStyle='#ffc62e';X.strokeStyle='#b97a00';X.lineWidth=.1;X.lineJoin='round';X.beginPath();for(const[a,b]of[[-.62,.3],[-.74,-.42],[-.32,-.08],[0,-.62],[.32,-.08],[.74,-.42],[.62,.3]])X.lineTo(a,b);X.closePath();X.fill();X.stroke()}X.restore()}
/* two players: each share is written on its own land, facing its owner */
let numAt=-1;function numbers(dt){const g=A;if(T-numAt>.3||T<numAt){numAt=T;const{N,GW,own}=g,d=new Uint8Array(N);for(const p of g.P)p.best=[0,0,0];for(let i=GW;i<N;i++)if(own[i]<NONE){const o=own[i];d[i]=min(250,1+(own[i-1]===o?d[i-1]:0),1+(own[i-GW]===o?d[i-GW]:0),1+(own[i-GW-1]===o?d[i-GW-1]:0));const b=g.P[o].best;if(d[i]>b[0]){b[0]=d[i];const[x,y]=posOf(i);b[1]=x-d[i]/F/2;b[2]=y-d[i]/F/2}}for(const p of g.P)if(p.best[0]){p.goal=[p.best[1],p.best[2],p.best[0]/F];p.num||=[...p.goal]}}
  for(const p of g.P){if(!p.alive||!p.num)continue;const k=1-Math.exp(-dt*7);p.num=p.num.map((v,i)=>mix(v,p.goal[i],k));const[x,y,r]=p.num,s=min(r*.56,7);X.save();X.translate(x,y);if(p.i)X.rotate(PI);X.scale(.01,.01);X.font=s*100+'px Barlow';X.textAlign='center';X.textBaseline='middle';X.lineJoin='round';X.lineWidth=s*17;X.strokeStyle=sk(p).side;X.fillStyle='#fff';X.strokeText(pct(p)+'%',0,s*6);X.fillText(pct(p)+'%',0,s*6);X.restore()}}
function shatter(p){for(let i=0;i<26;i++){const a=rr(0,6.3),v=rr(3,15);bits.push({x:p.x,y:p.y,z:.4,vx:cos(a)*v,vy:sin(a)*v,vz:rr(4,13),r:rr(0,6),w:rr(-9,9),s:rr(.3,.85),c:sk(p).juice[i%3],t:0,life:rr(.5,1.1)})}}
function fly(dt){let w=0;for(const b of bits){b.t+=dt;if(b.t>b.life)continue;b.vz-=30*dt;b.x+=b.vx*dt;b.y+=b.vy*dt;b.z+=b.vz*dt;if(b.z<0){b.z=0;b.vz*=-.4;b.vx*=.6;b.vy*=.6}b.r+=b.w*dt;bits[w++]=b}bits.length=w;ghosts=ghosts.filter(g=>T-g.t<.45);pops=pops.filter(o=>T-o.t<1.1)}

/* =====================================================================
   SOUND, SCREENS, INPUT
   ===================================================================== */
let AC,SND,soundOn=true;
const snd=new Proxy({},{get:(_,k)=>(...v)=>{if(SND&&soundOn&&(mode!=='demo'||k==='tick')&&AC.state==='running')SND.S[k](...v)}});
const buzz=p=>{try{navigator.userActivation&&navigator.userActivation.hasBeenActive&&navigator.vibrate&&navigator.vibrate(p)}catch(e){}};
const wake=()=>{if(!AC)try{AC=new(window.AudioContext||webkitAudioContext)();SND=makeAudio(AC)}catch(e){return}if(AC.state!=='running'&&!document.hidden)AC.resume()};
for(const n of['pointerdown','pointerup','keydown'])addEventListener(n,wake,true);
let hidden=false;document.addEventListener('visibilitychange',()=>{hidden=document.hidden;if(AC)hidden?AC.suspend():AC.resume()});
let mode='demo',wins=[0,0],timers=[],best=0;const NEED=3;try{best=+localStorage.getItem(ID+'-best')||0}catch(e){}
const later=(d,f)=>timers.push({t:T+d,f,g:A});
// the main button is a slab of land: same texture, same rind
function coat(b,i){const k=SKINS[i];for(const[n,v]of[['land',k.land],['side',k.side],['rim',k.rim],['tile',`url(${ART[i].tile})`]])b.style.setProperty('--'+n,v)}
function buttons(list,mid){$('bar').className=mid===undefined?'':'mid';$('bar').replaceChildren(...list.map(([t,cls,f])=>{const b=document.createElement('button');b.className=cls;b.innerHTML=(/again|match/.test(t)?'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M19.500 12a7.500 7.500 0 1 1-2.400-5.500M17.600 2v5h-5"/></svg>':'')+`<span>${t}</span>`;if(cls==='go')coat(b,mid===undefined?mine:mid);b.onclick=()=>{f();snd.tick()};return b}))}
function banner(a,b,cls='on'){for(const[id,t]of[['end',a],['end2',b]]){$(id).innerHTML=t||'';$(id).className=t?cls:''}}
function clean(){ghosts=[];pops=[];bits=[];timers=[];star=null;numAt=-1;cam.sh=0;banner()}
function show(m){$('title').hidden=$('pick').hidden=!m;$('home').hidden=m;$('hud').hidden=m||A.duel;$('clock').hidden=!A.duel;root.className=A.duel?'duel':m?'menu':'';if(!m)$('bar').replaceChildren();hudAt=-1;rows=[];$('board').replaceChildren()}
function menu(){mode='demo';clean();arena(false,8);A.wait=0;moveCam(0);for(let i=0;i<60*10;i++){T+=DT;step()}clean();moveCam(0);show(true);buttons([['Play','go',()=>play(false)],['2 players','',()=>play(true)]])}
function play(duel,fresh=true){clean();mode=duel?'two':'solo';arena(duel,duel?2:8);if(!duel||fresh)wins=[0,0];A.P[0].human=true;if(duel)A.P[1].human=true;pads.clear();moveCam(0);show(false);snd.go();$('say').textContent='Go';cv.focus({preventScroll:true})}
const tally=i=>`<i style="color:${SKINS[DUEL[i]].land}">${wins[i]}</i><i style="color:${SKINS[DUEL[1-i]].land}">${wins[1-i]}</i>`;
function ended(){const g=A,w=g.win,me=g.P[0];
  if(g.duel){if(w)wins[w.i]++;const last=w&&wins[w.i]>=NEED,name=DUEL.map(i=>SKINS[i].name);
    later(.8,()=>{if(last){banner(w.i?'You lose':'You win',w.i?'You win':'You lose');$('say').textContent=name[w.i]+' wins';snd.victory()}else{banner(tally(0),tally(1),'on score');$('say').textContent=`${name[0]} ${wins[0]}, ${name[1]} ${wins[1]}`;snd.score()}});
    if(last)later(1.6,()=>buttons([['Rematch','go',()=>play(true)]],w.skin));else later(2.3,()=>play(true,false));return}
  const won=me.alive,s=(won?share(me):me.last)*100,rec=s>best;if(rec){best=s;try{localStorage.setItem(ID+'-best',s.toFixed(2))}catch(e){}}
  later(won?.3:.75,()=>{$('hud').hidden=true;banner(`${s.toFixed(1)}%<small>${rec?'New best':'Best '+best.toFixed(1)+'%'}</small>`);$('say').textContent=$('end').textContent;won||rec?snd.victory():snd.defeat();buttons([['Play again','go',()=>play(false)]])})}
let hudAt=-1,rows=[];function hud(){const g=A;if(mode==='demo')return;if(g.duel){const l=max(0,ceil(ROUND-g.time)),t=(l/60|0)+':'+String(l%60).padStart(2,'0');if($('clock').textContent!==t){$('clock').textContent=t;$('clock').className=l<=10?'hot':'';if(l<=5&&l&&!g.over)snd.beep()}return}
  if(T-hudAt<.2&&T>=hudAt||g.over)return;hudAt=T;const me=g.P[0],r=rank(),s=share(me)*100,five=r.slice(0,5);if(!five.includes(me)&&me.alive)five[4]=me;
  $('mine').textContent=s.toFixed(1)+'%';$('fill').style.width=s+'%';$('fill').style.background=sk(me).land;$('kills').textContent=me.kills;
  for(const p of g.P){const k=five.indexOf(p);let e=rows[p.i];if(!e){e=rows[p.i]=document.createElement('li');e.style.background=sk(p).land;e.innerHTML=`<b></b><img src="${ART[p.skin].url}" alt=""><span>${NAMES[p.i]}</span><em></em>`;$('board').append(e)}
    e.style.opacity=k<0?0:1;if(k<0)continue;e.style.transform=`translateY(${k*26}px)`;e.style.width=58+42*share(p)/max(.001,share(r[0]))+'%';e.firstChild.textContent=r.indexOf(p)+1;e.lastChild.textContent=(share(p)*100).toFixed(1)+'%'}}
/* start screen: step through the characters */
function dress(d){mine=(mine+d+SKINS.length)%SKINS.length;const c=$('face').getContext('2d');$('face').width=$('face').height=256;c.drawImage(ART[mine].face,0,0);$('face').setAttribute('aria-label',SKINS[mine].name);try{localStorage.setItem(ID+'-skin',mine)}catch(e){}
  const go=document.querySelector('#bar .go');if(go&&mode==='demo')coat(go,mine);
  if(d){$('face').animate([{transform:`translateX(${d*40}px) scale(.7) rotate(${d*12}deg)`},{transform:'none'}],{duration:calm?0:240,easing:'cubic-bezier(.2,1.6,.4,1)'});snd.tick()}}
$('prev').onclick=()=>dress(-1);$('next').onclick=$('face').onclick=()=>dress(1);
$('home').onclick=()=>{snd.tick();menu()};
$('snd').onclick=()=>{soundOn=!soundOn;$('snd').setAttribute('aria-pressed',soundOn);$('wav').style.display=soundOn?'':'none';if(SND)SND.mute(!soundOn)};
/* drag anywhere: your block heads the way your thumb moves. With two players each half steers its own. */
const pads=new Map();
cv.addEventListener('pointerdown',e=>{if(mode==='demo')return;const r=cv.getBoundingClientRect(),p=mode==='two'&&e.clientY-r.top<H/2?1:0;for(const v of pads.values())if(v.p===p)return;pads.set(e.pointerId,{p,x:e.clientX,y:e.clientY});try{cv.setPointerCapture(e.pointerId)}catch(_){}});
cv.addEventListener('pointermove',e=>{const s=pads.get(e.pointerId);if(!s)return;const dx=e.clientX-s.x,dy=e.clientY-s.y,d=hypot(dx,dy);if(d<7)return;const p=A.P[s.p];if(p)p.aim=atan2(dy,dx);if(d>28){s.x=e.clientX-dx/d*28;s.y=e.clientY-dy/d*28}});
for(const n of['pointerup','pointercancel'])cv.addEventListener(n,e=>pads.delete(e.pointerId));
const keys=new Set(),KEY={ArrowUp:[0,0,-1],ArrowDown:[0,0,1],ArrowLeft:[0,-1,0],ArrowRight:[0,1,0],KeyW:[1,0,-1],KeyS:[1,0,1],KeyA:[1,-1,0],KeyD:[1,1,0]};
const steer=()=>{for(const i of[0,1]){let x=0,y=0;for(const k of keys){const[p,a,b]=KEY[k];if(p===i||mode==='solo'&&i===0){x+=a;y+=b}}if(x||y){const p=A.P[i];if(p&&p.human)p.aim=atan2(y,x)}}};
addEventListener('keydown',e=>{if(!KEY[e.code]||mode==='demo')return;e.preventDefault();keys.add(e.code);steer()});addEventListener('keyup',e=>{if(keys.delete(e.code))steer()});addEventListener('blur',()=>keys.clear());

/* ---------- loop ---------- */
function advance(dt){T+=dt;acc+=dt;while(acc>=DT){acc-=DT;step()}const due=timers.filter(t=>T>=t.t);if(due.length){timers=timers.filter(t=>T<t.t);due.forEach(t=>t.g===A&&t.f())}
  if(mode==='demo'&&A.over){arena(false,8);clean()}fly(dt);moveCam(dt)}
const draw=dt=>{paint(dt);hud()};
let last=0,even=1/60;function frame(t){requestAnimationFrame(frame);if(hidden){last=t;return}const raw=min(.05,(t-last)/1000||0);last=t;even=raw>even*2.2?raw:mix(even,raw,.18);advance(even);draw(even)}
layout();addEventListener('resize',()=>{layout();moveCam(0)});
/* fixed moments for review: ?state=start|play|two|out|score|twowin&t=ms&seed=n */
function review(){const run=n=>{for(let i=0;i<n;i++)advance(DT)};if(STATE==='start')return menu(),draw(0);const two=STATE==='two'||STATE==='score'||STATE==='twowin';
  for(let n=0;n<40;n++){play(two);for(const p of A.P)p.human=false;run(60*(two?16:22));if(A.P.every(p=>two?p.alive:p.i||p.alive&&share(p)>.05)&&!A.over)break}
  if(STATE==='out'){A.P[0].human=true;kill(A.P[0],A.P.find(p=>p.i&&p.alive),'cut')}if(STATE==='score'||STATE==='twowin'){if(STATE==='twowin')wins=[2,1];kill(A.P[1],A.P[0],'cut')}
  run(AT/1000*60);draw(1)}
document.fonts.load('40px Barlow').then(()=>{if(STATE){review();window.READY=1}else{menu();requestAnimationFrame(frame)}dress(0)});
