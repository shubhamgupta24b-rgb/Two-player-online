'use strict';
const $=id=>document.getElementById(id),root=$('g'),cv=$('fx'),X=cv.getContext('2d',{alpha:false});
const Q=new URLSearchParams(location.search),STATE=Q.get('state'),AT=+(Q.get('t')||0),calm=matchMedia('(prefers-reduced-motion: reduce)').matches;
let seed=STATE?7:(Math.random()*1e9|0);
const rnd=()=>{seed=seed+0x6D2B79F5|0;let t=Math.imul(seed^seed>>>15,1|seed);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296};
const {PI,sin,cos,min,max,abs,exp,floor,ceil,hypot}=Math,rr=(a,b)=>a+(b-a)*rnd(),clamp=(v,a,b)=>v<a?a:v>b?b:v,mix=(a,b,k)=>a+(b-a)*k,h1=n=>{const s=sin(n*127.1)*43758.5453;return s-floor(s)};
const INK='#2a1026',TEAM=[{name:'Blue',wall:'#2b78f5',deep:'#1c55c4',lite:'#5b9cff'},{name:'Red',wall:'#ee4337',deep:'#b92a2c',lite:'#ff7a68'}];
const TOTAL=PROPS.reduce((s,p)=>s+p.hp,0);

/* =====================================================================
   RULES: both players crush the same eight things in the same order.
   Every tap is one hit. First to finish wins. The beam shows who is ahead.
   ===================================================================== */
let G,T=0,mode='demo';
const side=i=>({i,k:0,hit:0,sum:0,at:-9,moved:-9,y:null,rate:0,next:0,left:null,stain:null});
function fresh(){G={S:[side(0),side(1)],go:T+(mode==='demo'?0:2.1),lamps:0,over:null,overAt:0,slammed:false,beam:H/2,bv:0};for(const s of G.S)s.stain=stainLayer()}
const running=()=>T>=G.go&&G.over===null;
function tap(i){const s=G.S[i];if(!running())return false;const p=PROPS[s.k];s.at=T;s.sum++;s.hit++;s.moved=-9;const k=s.hit/p.hp;
  s.y=contact(s);G.bv+=(i?1:-1)*46;squirt(i,p,.35+k*.5);buzz(7);const pan=i?.25:-.25;
  if(s.hit>=p.hp){s.left={k:s.k,t:T};squirt(i,p,3);splat(s,p,1);if(p.safe)gold(i);p.safe?snd.gold():snd.burst(p.hard,pan);shake(p.safe?12:6);s.k++;s.hit=0;s.moved=T;if(s.k===PROPS.length){G.over=i;G.overAt=T;ended()}}
  else{splat(s,p,.3);snd[p.hard?'hard':'soft'](k,pan);shake(1.6)}return true}
function bots(dt){for(const s of G.S){if(mode==='two'||mode==='solo'&&!s.i)continue;if(!running())continue;if(!s.rate){s.rate=mode==='demo'?rr(3,3.8):rr(5.2,7.6);s.next=T+rr(.12,.3)}if(T>=s.next){tap(s.i);s.next=T+rr(.75,1.3)/s.rate}}}

/* =====================================================================
   GEOMETRY: each half is drawn from its own player's seat, floor at y=0, up is negative
   ===================================================================== */
let W,H,D,ANVIL,sh=0;
function layout(){W=root.clientWidth;H=root.clientHeight;D=min(devicePixelRatio||1,2);cv.width=W*D;cv.height=H*D;ANVIL=clamp(H*.085,50,82);if(G){G.beam=H/2;for(const s of G.S)s.stain=stainLayer()}}
const BEAM=()=>clamp(H*.036,24,32),room=i=>(i?G.beam:H-G.beam)-BEAM(),size=i=>min(W*.5,max(50,(room(i)-ANVIL)*.56)),shake=v=>{sh=max(sh,calm?0:v)};
const squash=s=>{const p=PROPS[min(s.k,PROPS.length-1)],k=s.hit/p.hp,u=T-s.at;return(1-.7*k**.8)*(1-(s.hit?.13*exp(-u*20)*cos(u*42):0))};
const contact=s=>-(ANVIL+size(s.i)*(s.k<PROPS.length?squash(s):.1));
function seat(i){if(i){X.translate(W/2,0);X.rotate(PI)}else X.translate(W/2,H)}
const abs2=(i,x,y)=>i?[W/2-x,-y]:[W/2+x,H+y];

/* ---------- art prepared once ---------- */
const mk=(w,h=w)=>{const c=document.createElement('canvas');c.width=w;c.height=h;return c};
const ART=PROPS.map(p=>{const a=mk(400),x=a.getContext('2d');x.scale(3.6,3.6);x.translate(55.5,55.5);p.draw(x);const d=x.getImageData(0,0,400,400).data;let x0=400,x1=0,y0=400,y1=0;for(let i=3,n=0;i<d.length;i+=4,n++)if(d[i]>40){const c=n%400,r=n/400|0;if(c<x0)x0=c;if(c>x1)x1=c;if(r<y0)y0=r;if(r>y1)y1=r}
  const w=x1-x0+1,h=y1-y0+1,o=mk(w,h);o.getContext('2d').drawImage(a,-x0,-y0);return{c:o,w,h,ar:w/h}});
// crushing buckles the picture into soft folds that bulge and lean more with every hit
const fold=(n,t)=>{const a=floor(t),f=t-a,e=f*f*(3-2*f);return mix(h1(n+a*3.1),h1(n+a*3.1+3.1),e)-.5};
function crumple(k,s,crush,flat,seedN){const a=ART[k],hh=s*flat,ww=s*a.ar*(1+(1-flat)*.42),n=crush>0?clamp(hh/3|0,12,40):1,st=a.h/n;for(let i=0;i<n;i++){const t=(i+.5)/n,b=1+crush*(.16*sin(t*PI)+.3*fold(seedN,t*4.5)),o=fold(seedN+60,t*3.5)*crush*.2*ww,w=ww*b;X.drawImage(a.c,0,i*st,a.w,min(st+1,a.h-i*st),-w/2+o,-hh+hh*i/n,w,hh/n+1)}}
function stainLayer(){const c=mk(W,H*.72|0);return c}
function blob(x,c,a,b,r){x.fillStyle=c;x.beginPath();x.ellipse(a,b,r*rr(.9,1.15),r*rr(.8,1),rr(0,3),0,7);for(let i=0;i<5;i++){const t=rr(0,6.3),d=r*rr(.7,1.05),q=r*rr(.25,.5);x.moveTo(a+cos(t)*d+q,b+sin(t)*d);x.arc(a+cos(t)*d,b+sin(t)*d,q,0,7)}for(let i=0;i<2;i++){const t=rr(0,6.3),d=r*rr(1.5,2.1),q=r*rr(.1,.2);x.moveTo(a+cos(t)*d+q,b+sin(t)*d);x.arc(a+cos(t)*d,b+sin(t)*d,q,0,7)}x.fill()}
// mess stays on the wall for the rest of the round
function splat(s,p,k){if(p.safe||!s.stain||k<1&&rnd()<.6)return;const x=s.stain.getContext('2d'),h=s.stain.height,z=size(s.i),n=k<1?1:6;for(let i=0;i<n;i++){const d=rr(.55,k<1?.95:1.6)*z,t=rr(-PI*.95,-.05*PI),r=(k<1?rr(3,7):i<2?rr(19,30):rr(7,15))*W/411,a=W/2+cos(t)*d,b=h-ANVIL+sin(t)*d*.95,c=p.juice[i%2];blob(x,c,a,b,r);if(k>=1&&r>13){x.fillStyle=c;for(const o of[-.4,.35]){const l=rr(20,70);x.beginPath();x.roundRect(a+r*o,b,r*.3,l,r*.15);x.fill();x.beginPath();x.arc(a+r*(o+.15),b+l,r*.22,0,7);x.fill()}}}}

/* ---------- drops, chunks and coins ---------- */
let bits=[];
function squirt(i,p,k){const z=size(i),y=-(ANVIL+z*.12),n=calm?3:ceil(9*k);for(let j=0;j<n;j++){const d=rnd()<.5?-1:1,v=rr(160,430)*(.7+k*.22);bits.push({i,x:d*z*rr(.3,.6),y:y-rr(0,z*.25),vx:d*v*rr(.5,1),vy:-v*rr(.35,1.15),r:rr(3,8)*(.8+k*.16)*W/411,c:p.juice[j%3],t:0,life:rr(.4,.85),hard:p.hard,a:rr(0,6),w:rr(-14,14)})}}
function gold(i){const z=size(i);for(let j=0;j<46;j++){const t=rr(-PI*.96,-PI*.04),v=rr(260,900);bits.push({i,x:rr(-.4,.4)*z,y:-(ANVIL+z*.2),vx:cos(t)*v,vy:sin(t)*v,r:rr(7,13)*W/411,c:'#ffc62e',coin:1,t:0,life:rr(1.2,2.2),a:rr(0,6),w:rr(6,16)})}}
function fly(dt){let w=0;for(const b of bits){b.t+=dt;if(b.t>b.life)continue;b.vy+=1500*dt;b.x+=b.vx*dt;b.y+=b.vy*dt;b.a+=b.w*dt;if(b.y>-ANVIL+4&&b.vy>0&&abs(b.x)<W/2){b.y=-ANVIL+4;b.vy*=-.35;b.vx*=.6}bits[w++]=b}bits.length=w;if(bits.length>420)bits.splice(0,bits.length-420)}

/* =====================================================================
   DRAWING
   ===================================================================== */
const box=(x,y,w,h,r,c,lw=5)=>{X.beginPath();X.roundRect(x,y,w,h,r);X.fillStyle=c;X.fill();if(lw){X.strokeStyle=INK;X.lineWidth=lw;X.stroke()}};
function hazard(x,y,w,h,step,a='#ffc62e',b=INK){X.save();X.beginPath();X.rect(x,y,w,h);X.clip();X.fillStyle=a;X.fillRect(x,y,w,h);X.fillStyle=b;for(let i=-h-step;i<w+h;i+=step*2){X.beginPath();X.moveTo(x+i,y+h);X.lineTo(x+i+h,y);X.lineTo(x+i+h+step,y);X.lineTo(x+i+step,y+h);X.fill()}X.restore()}
function half(s){const i=s.i,t=TEAM[i],L=room(i)+BEAM(),z=size(i),u=W/411;X.save();seat(i);X.beginPath();X.rect(-W/2,-L,W,L);X.clip();
  X.fillStyle=t.wall;X.fillRect(-W/2,-L,W,L);
  // wall: two broad darker bays behind the press
  X.fillStyle=t.deep;X.globalAlpha=.55;X.fillRect(-W*.36,-L,W*.72,L);X.globalAlpha=1;X.fillStyle=t.wall;X.fillRect(-W*.3,-L,W*.6,L);
  X.drawImage(s.stain,-W/2,-s.stain.height);
  if(s.y===null)s.y=contact(s)-z*.4;
  const A=ANVIL,mv=clamp((T-s.moved)/.17,0,1),gap=W*.66,slide=s.moved>0?(1-(1-(1-mv)**2))*gap:0;
  // belt and anvil
  X.fillStyle='rgba(20,8,30,.28)';X.fillRect(-W/2,-A-6,W,8);
  box(-W/2-9,-A,W+18,A*.42,0,'#39425a',5);const roll=(s.k*gap-slide);X.fillStyle='#262c40';for(let x=-W/2-((roll%34)+34)%34;x<W/2+34;x+=34){X.beginPath();X.roundRect(x,-A+7,20,A*.42-14,4);X.fill()}
  box(-W/2-9,-A*.58,W+18,A*.7,0,'#8794b0',5);X.fillStyle='#aab6cf';X.fillRect(-W/2,-A*.58+3,W,6);hazard(-W/2,-A*.2,W,A*.2+2,13*u);
  // things on the belt
  const put=(k,x,f,c)=>{if(k>=PROPS.length)return;X.save();X.translate(x,-A+3);X.fillStyle='rgba(20,8,30,.3)';X.beginPath();X.ellipse(0,0,z*.56*(1+(1-f)*.4),z*.06,0,0,7);X.fill();crumple(k,z,c,f,k*17+i);X.restore()};
  if(s.left&&T-s.left.t<.25)put(s.left.k,slide-gap,.14,1);
  put(s.k+1,gap+slide,1,0);
  if(s.k<PROPS.length){const p=PROPS[s.k],k=s.hit/p.hp;put(s.k,slide,squash(s),k*.9)}
  // press: rod out of the beam, heavy head, striped jaw
  const hw=min(W*.66,z*1.38),hh=clamp(L*.13,30,56),y=s.y-hh,rod=hw*.2,lit=exp(-(T-s.at)*16);
  box(-rod*.95,-L,rod*1.9,max(8,(L+y)*.42),5,'#5b6782');box(-rod/2,-L,rod,L+y+6,0,'#cfd8e8');X.fillStyle='#fff';X.fillRect(-rod*.27,-L,rod*.16,L+y);X.fillStyle='#93a0ba';X.fillRect(rod*.2,-L,rod*.2,L+y);
  box(-hw/2,y,hw,hh,7,lit>.3?'#fff':'#b9c4d8',6);if(lit<=.3){X.fillStyle='#dfe6f2';X.fillRect(-hw/2+7,y+6,hw-14,5);X.fillStyle='#8c99b5';X.fillRect(-hw/2+7,y+hh*.5,hw-14,4)}
  X.fillStyle=INK;for(const q of[-1,1]){X.beginPath();X.arc(q*(hw/2-16),y+hh*.3+2,4.5,0,7);X.fill()}hazard(-hw/2+3,y+hh*.6,hw-6,hh*.4-3,11*u);
  // impact lines where the jaw meets the target
  if(lit>.12&&!calm){X.strokeStyle='#fff';X.lineCap='round';X.lineWidth=5*lit*u;for(const q of[-1,1])for(let j=0;j<3;j++){const a=(-.32+j*.32),r0=hw/2+10+(1-lit)*20,r1=r0+30*lit*u;X.beginPath();X.moveTo(q*(r0*cos(a)),s.y+r0*sin(a)*.6);X.lineTo(q*(r1*cos(a)),s.y+r1*sin(a)*.6);X.stroke()}}
  for(const b of bits)if(b.i===i){X.save();X.translate(b.x,b.y);const k=clamp((b.life-b.t)*6,0,1);if(b.coin){X.scale(max(.15,abs(cos(b.a)))*k,k);X.fillStyle='#ffc62e';X.strokeStyle=INK;X.lineWidth=3;X.beginPath();X.arc(0,0,b.r,0,7);X.fill();X.stroke();X.fillStyle='#fff0a0';X.beginPath();X.arc(-b.r*.2,-b.r*.2,b.r*.42,0,7);X.fill()}
    else{X.rotate(b.hard?b.a:Math.atan2(b.vy,b.vx));X.scale(k,k);X.fillStyle=b.c;X.beginPath();if(b.hard)X.rect(-b.r,-b.r*.6,b.r*2,b.r*1.2);else X.ellipse(0,0,b.r*1.35,b.r*.75,0,0,7);X.fill()}X.restore()}
  X.restore()}
function beam(){const b=BEAM(),y=G.beam,u=W/411;X.save();X.translate(0,y);X.fillStyle='rgba(20,8,30,.35)';X.fillRect(0,-b-7,W,b*2+14);box(-9,-b,W+18,b*2,0,'#4a5570',6);X.fillStyle='#7b89a8';X.fillRect(0,-b+3,W,5);X.fillStyle='#343c54';X.fillRect(0,b-8,W,5);hazard(0,-b*.46,W,b*.92,17*u);
  // start lamps sit on the beam, readable from both ends
  const wait=G.go-T;if(mode!=='demo'&&wait>-.7){const n=wait>0?3-ceil(wait/.7-.001)+1:4;box(W/2-92*u,-b*.98,184*u,b*1.96,b*.6,INK,0);for(let j=0;j<3;j++){const on=n>=4||j<n-0&&wait<2.1-j*.7;X.fillStyle=n>=4?'#4be36b':on?'#ff4a3d':'#4a2a44';X.beginPath();X.arc(W/2+(j-1)*56*u,0,b*.62,0,7);X.fill();if(on){X.fillStyle='rgba(255,255,255,.55)';X.beginPath();X.ellipse(W/2+(j-1)*56*u-b*.18,-b*.2,b*.2,b*.13,-.6,0,7);X.fill()}}}X.restore()}
function draw(){const a=T*83;X.setTransform(D,0,0,D,sin(a)*sh*D,cos(a*1.3)*sh*D);X.fillStyle=INK;X.fillRect(-40,-40,W+80,H+80);for(const s of G.S)if(room(s.i)>-BEAM())half(s);beam();if(white>0){X.fillStyle=`rgba(255,255,255,${white*.8})`;X.fillRect(-40,-40,W+80,H+80)}}
let white=0;

/* =====================================================================
   FLOW
   ===================================================================== */
let timers=[];const later=(d,f)=>timers.push({t:T+d,f,g:G});
function advance(dt){T+=dt;const due=timers.filter(t=>T>=t.t);if(due.length){timers=timers.filter(t=>T<t.t);due.forEach(t=>t.g===G&&t.f())}
  if(mode!=='demo'){const n=clamp(floor((T-(G.go-2.1))/.7)+1,0,4);if(n!==G.lamps){G.lamps=n;n<4?snd.lamp():snd.go()}}
  bots(dt);fly(dt);sh*=exp(-dt*9);white=max(0,white-dt*6);
  for(const s of G.S){const rest=contact(s)-min(size(s.i)*.42,95);if(s.y===null)s.y=rest;s.y=mix(s.y,G.over===null?rest:-room(s.i)*.93,1-exp(-dt*(G.over===null?17:7)))}
  // the beam: a stiff spring towards the leader's advantage, then the final slam
  if(G.over===null){const to=H/2-clamp((G.S[0].sum-G.S[1].sum)/TOTAL*1.9,-1,1)*H*.2;G.bv+=((to-G.beam)*150-G.bv*17)*dt;G.beam+=G.bv*dt}
  else if(mode!=='demo'){const u=T-G.overAt,end=G.over?H-BEAM()*.75:BEAM()*.75;if(u<.55)G.beam+=(calm?0:sin(T*95)*1.6);else if(!G.slammed){G.fall=(G.fall||0)+dt;const from=G.from??=G.beam,k=min(1,(G.fall/.2)**2.4);G.beam=mix(from,end,k);if(k===1){G.slammed=true;crushed()}}else{const v=T-G.slamAt;if(v<2.6&&!calm&&rnd()<dt*42){const w=G.over;bits.push({i:w,x:rr(-W/2,W/2),y:-(room(w)+20),vx:rr(-40,40),vy:rr(20,160),r:rr(8,14)*W/411,c:'#ffc62e',coin:1,t:0,life:rr(1.6,2.6),a:rr(0,6),w:rr(5,12)})}G.beam=end+(G.over?-1:1)*34*exp(-v*9)*abs(sin(v*19))}}}
// the loser's whole half is flattened: everything left on it sprays out from under the beam
function crushed(){const w=G.over,l=G.S[1-w];G.slamAt=T;snd.slam();shake(30);white=calm?0:1;buzz([90,40,160]);for(let j=0;j<70;j++){const p=PROPS[min(PROPS.length-1,l.k+j%4)],y=-(room(w)-2);bits.push({i:w,x:rr(-W/2,W/2),y,vx:rr(-260,260),vy:rr(40,760),r:rr(4,13)*W/411,c:p.juice[j%3],hard:p.hard,t:0,life:rr(.7,1.5),a:rr(0,6),w:rr(-12,12)})}
  gold(w)}
function ended(){if(mode==='demo'){later(1.2,()=>{fresh();bits=[]});return}snd.strain();const w=G.over,lost=mode==='solo'&&w===1;
  later(1.35,()=>{$('end').className='on'+(mode==='two'&&w?' flip':'')+(lost?' flat':'');$('word').textContent=lost?'Crushed':'You win';$('say').textContent=lost?'Crushed. You lose.':TEAM[w].name+' wins';if(!lost)snd.win()});
  later(1.9,()=>{buttons([['Rematch','go',()=>play(mode)]]);$('home').hidden=$('snd').hidden=false})}
function buttons(l){$('bar').replaceChildren(...l.map(([t,c,f])=>{const b=document.createElement('button');b.textContent=t;b.className=c;b.onclick=()=>{snd.tick();f()};return b}))}
function reset(){timers=[];bits=[];sh=white=0;$('end').className='';$('word').textContent='';$('bar').replaceChildren()}
function menu(){mode='demo';reset();fresh();$('title').hidden=false;$('home').hidden=true;$('snd').hidden=false;buttons([['2 players','go',()=>play('two')],['1 player','',()=>play('solo')]])}
function play(m){mode=m;reset();fresh();$('title').hidden=$('home').hidden=$('snd').hidden=true;$('say').textContent='Get ready';cv.focus({preventScroll:true})}

let AC,SND,soundOn=true;
const snd=new Proxy({},{get:(_,k)=>(...v)=>{if(SND&&soundOn&&(mode!=='demo'||k==='tick')&&AC.state==='running')SND.S[k](...v)}});
const buzz=p=>{if(mode==='demo')return;try{navigator.userActivation&&navigator.userActivation.hasBeenActive&&navigator.vibrate&&navigator.vibrate(p)}catch(e){}};
const wake=()=>{if(!AC)try{AC=new(window.AudioContext||webkitAudioContext)();SND=makeAudio(AC)}catch(e){return}if(AC.state!=='running'&&!document.hidden)AC.resume()};
for(const n of['pointerdown','pointerup','keydown'])addEventListener(n,wake,true);
let hidden=false;document.addEventListener('visibilitychange',()=>{hidden=document.hidden;if(AC)hidden?AC.suspend():AC.resume()});
$('home').onclick=()=>{snd.tick();menu()};
$('snd').onclick=()=>{soundOn=!soundOn;$('snd').setAttribute('aria-pressed',soundOn);$('wav').style.display=soundOn?'':'none';if(SND)SND.mute(!soundOn)};
// every finger counts the moment it lands; halves are split at the middle of the screen, not at the moving beam
cv.addEventListener('pointerdown',e=>{if(mode==='demo')return;e.preventDefault();const y=e.clientY-cv.getBoundingClientRect().top;if(mode==='two')tap(y<H/2?1:0);else tap(0)});
cv.addEventListener('contextmenu',e=>e.preventDefault());for(const n of['touchstart','gesturestart'])cv.addEventListener(n,e=>e.preventDefault(),{passive:false});
addEventListener('keydown',e=>{if(e.repeat||mode==='demo'||e.target.tagName==='BUTTON')return;if(e.code==='Space'){e.preventDefault();tap(0)}else if(e.code==='Enter'&&mode==='two'){e.preventDefault();tap(1)}});

let last=0;function frame(t){requestAnimationFrame(frame);if(hidden){last=t;return}const dt=min(.05,(t-last)/1000||0);last=t;advance(dt);draw()}
layout();addEventListener('resize',()=>{layout();for(const s of G.S)s.y=null});
/* fixed moments: ?state=start|ready|even|ahead|slam|win|farwin|lost&t=ms */
function review(){const run=s=>{for(let i=0;i<s*60;i++)advance(1/60)};if(STATE==='start'){menu();run(2.5+AT/1000);return draw()}
  play(STATE==='lost'?'solo':'two');if(STATE==='ready'){run(AT/1000);return draw()}run(2.2);const go=(a,b)=>{for(let i=0;i<max(a,b);i++){if(i<a&&G.over===null)tap(0);if(i<b&&G.over===null)tap(1);run(.13)}};
  if(STATE==='even')go(23,24);if(STATE==='ahead')go(38,24);if(STATE==='slam'||STATE==='win')go(TOTAL,38);if(STATE==='farwin'||STATE==='lost'){if(STATE==='lost')G.S[1].rate=9;mode==='solo'?go(35,0):go(40,TOTAL);while(G.over===null)run(.1)}
  G.S.forEach(s=>s.at=STATE==='ahead'||STATE==='even'?T-.01:s.at);run(AT/1000);draw()}
document.fonts.load('40px Barlow').then(()=>{if(STATE){review();window.READY=1}else{menu();requestAnimationFrame(frame)}});
