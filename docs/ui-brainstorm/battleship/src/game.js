'use strict';
const $=id=>document.getElementById(id),root=$('g'),cv=$('fx'),X=cv.getContext('2d'),gl=$('sea').getContext('webgl',{alpha:false,antialias:false,preserveDrawingBuffer:true});
const Q=new URLSearchParams(location.search),STATE=Q.get('state'),FREEZE=Q.has('t')?+Q.get('t'):null;
const calm=matchMedia('(prefers-reduced-motion: reduce)').matches;
let seed=STATE?11:(Math.random()*1e9|0);
const rnd=()=>{seed=seed+0x6D2B79F5|0;let t=Math.imul(seed^seed>>>15,1|seed);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296};
const rr=(a,b)=>a+(b-a)*rnd(),clamp=(v,a,b)=>v<a?a:v>b?b:v,mix=(a,b,k)=>a+(b-a)*k,ease=k=>k<.5?4*k*k*k:1-Math.pow(-2*k+2,3)/2;
const N=8,FLEET=[4,3,3,2,2],TEAM=['#2f86ea','#ef4030'],NAMES=['Blue','Red'];

/* ---------- rules (same as the app) ---------- */
function makeFleet(){const taken=new Set(),out=[];for(const len of FLEET)for(;;){const ac=rnd()<.5,r=rnd()*(ac?N:N-len+1)|0,c=rnd()*(ac?N-len+1:N)|0,cells=[...Array(len)].map((_,i)=>ac?r*N+c+i:(r+i)*N+c);
  const near=[];for(const x of cells)for(let a=-1;a<2;a++)for(let b=-1;b<2;b++){const R=(x/N|0)+a,C=x%N+b;if(R>=0&&R<N&&C>=0&&C<N)near.push(R*N+C)}
  if(near.some(v=>taken.has(v)))continue;cells.forEach(v=>taken.add(v));out.push({cells,ac,flip:rnd()<.5,sink:-1});break}return out}
let G,phase='start',mode='bot';
/* placing: a ship may not touch another, not even at a corner */
const line=(R,C,len,ac)=>[...Array(len)].map((_,i)=>ac?R*N+C+i:(R+i)*N+C),inSea=(R,C,len,ac)=>R>=0&&C>=0&&(ac?R<N&&C+len<=N:C<N&&R+len<=N);
const free=(f,s,R,C,ac)=>inSea(R,C,s.cells.length,ac)&&!f.some(o=>o!==s&&o.cells.some(v=>line(R,C,s.cells.length,ac).some(w=>Math.abs((v/N|0)-(w/N|0))<2&&Math.abs(v%N-w%N)<2)));
function nearest(f,s,R,C,ac,max){let best=null,bd=max;for(let a=0;a<N;a++)for(let b=0;b<N;b++){const d=Math.hypot(a-R,b-C);if(d<bd&&free(f,s,a,b,ac)){bd=d;best=[a,b]}}return best}
const parked=()=>[[1,0],[1,5],[3,0],[3,4],[5,0]].map(([R,C],i)=>({cells:line(R,C,FLEET[i],true),ac:true,flip:false,sink:-1}));
const placing=()=>phase==='start'||phase==='place';
const shipAt=(p,c)=>G.fleet[p].find(s=>s.cells.includes(c)),isSunk=(p,s)=>s.cells.every(c=>G.shots[1-p].has(c)),left=p=>G.fleet[p].filter(s=>!isSunk(p,s)).length;
function botPick(){const mine=G.shots[1],open=(r,c)=>r>=0&&r<N&&c>=0&&c<N&&!mine.has(r*N+c),hits=[...mine].filter(c=>{const s=shipAt(0,c);return s&&!isSunk(0,s)});let t=[];
  if(hits.length>1){const row=hits.every(h=>(h/N|0)===(hits[0]/N|0)),cs=hits.map(h=>h%N).sort((a,b)=>a-b),rs=hits.map(h=>h/N|0).sort((a,b)=>a-b);
    (row?[[rs[0],cs[0]-1],[rs[0],cs.at(-1)+1]]:[[rs[0]-1,cs[0]],[rs.at(-1)+1,cs[0]]]).forEach(([r,c])=>open(r,c)&&t.push(r*N+c))}
  if(!t.length)for(const h of hits)for(const[a,b]of[[-1,0],[1,0],[0,-1],[0,1]])if(open((h/N|0)+a,h%N+b))t.push(((h/N|0)+a)*N+h%N+b);
  if(!t.length){const all=[...Array(64).keys()].filter(i=>!mine.has(i)),ev=all.filter(i=>((i/N|0)+i%N)%2===0);t=ev.length?ev:all}return t[rnd()*t.length|0]}

/* ---------- layout: two seas stacked in one world, the camera moves between them ---------- */
let W,H,D,c,bx,ey,oy,GAP,FS;
function layout(){W=root.clientWidth;H=root.clientHeight;D=Math.min(devicePixelRatio||1,2);cv.width=W*D;cv.height=H*D;$('sea').width=W*.8|0;$('sea').height=H*.8|0;
  const s=H<=620;c=Math.min((W-14)/N,H*.535/N);bx=(W-c*N)/2;ey=s?78:100;GAP=H*1.3;oy=GAP+(H-c*N)*.5;FS=clamp((H-ey-c*N)/390,.46,1.15);sprites.clear();if(G)turret.y=0}
const cellXY=(own,i)=>[bx+(i%N+.5)*c,(own?oy:ey)+((i/N|0)+.5)*c];
const flagY=()=>ey+c*N+14+flag.off,turretXY=()=>[W/2,flagY()+215*FS];

/* ---------- sound ---------- */
let AC,A,soundOn=true;
const snd=new Proxy({},{get:(_,k)=>(...v)=>{if(A&&soundOn&&AC.state==='running')A.S[k](...v)}});
const buzz=p=>{try{navigator.userActivation&&navigator.userActivation.hasBeenActive&&navigator.vibrate&&navigator.vibrate(p)}catch(e){}};
const wake=()=>{if(!AC)try{AC=new(window.AudioContext||webkitAudioContext)();A=makeAudio(AC)}catch(e){return}if(AC.state!=='running'&&!document.hidden)AC.resume();A.sea()};
for(const n of['pointerdown','pointerup','keydown'])addEventListener(n,wake,true);
document.addEventListener('visibilitychange',()=>{if(AC)document.hidden?AC.suspend():AC.resume()});

/* ---------- sea shader ---------- */
const VS='attribute vec2 a;void main(){gl_Position=vec4(a,0.,1.);}';
const FSH=`precision highp float;uniform vec2 R,C,K,V;uniform float T,Z,A,M;uniform vec4 I[6];uniform vec3 F[12];
float h2(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float ns(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h2(i),h2(i+vec2(1,0)),f.x),mix(h2(i+vec2(0,1)),h2(i+vec2(1,1)),f.x),f.y);}
void main(){vec2 s=vec2(gl_FragCoord.x,R.y-gl_FragCoord.y)/R*V;vec2 q=(s-C)/Z;float ca=cos(A),sa=sin(A);q=vec2(ca*q.x+sa*q.y,-sa*q.x+ca*q.y);vec2 w=q+C+K;
vec2 p=w*.0135;p+=vec2(ns(p*.7),ns(p*.7+9.))*1.3;vec2 g=vec2(0.);float hh=0.,sw=0.,wt=1.,f=1.,sp=1.1,it=2.1;
for(int i=0;i<15;i++){vec2 d=vec2(sin(it),cos(it));d=normalize(d+vec2(.75,.35));float x=dot(d,p)*f+T*sp;float e=exp(sin(x)-1.),de=e*cos(x);p-=d*de*wt*.2;hh+=e*wt;g+=d*de*f*wt;sw+=wt;wt*=.8;f*=1.24;sp*=1.09;it+=1232.4;}
hh/=sw;g/=sw;
float foamR=0.;for(int i=0;i<6;i++){float ag=I[i].z;if(ag<0.)continue;float d=distance(w,I[i].xy),r=ag*150.*I[i].w,e=exp(-ag*1.7)*exp(-pow((d-r)/(16.+ag*22.),2.));vec2 n=(w-I[i].xy)/max(d,1.);g+=n*cos((d-r)*.16)*e*1.5;foamR+=e*.55;}
vec3 n=normalize(vec3(-g*1.15,1.));float df=dot(n,normalize(vec3(-.55,-.6,.6)));
vec3 col=mix(vec3(.018,.085,.115),vec3(.07,.235,.27),smoothstep(.18,.62,hh)*.75+df*.3);
col+=vec3(.42,.56,.55)*pow(max(df,0.),7.)*.5;
vec2 fw=w*.045+n.xy*1.6+vec2(T*.05,0.);float rd=1.-abs(2.*ns(fw)-1.),r2=1.-abs(2.*ns(fw*2.3+7.)-1.);float lace=smoothstep(.72,.98,rd*.62+r2*.42);float fo=lace*smoothstep(.36,.6,hh+.22*ns(w*.012+T*.05)-.06)*.75;
fo+=foamR*(.35+1.1*lace);col=mix(col,vec3(.74,.84,.82),clamp(fo,0.,1.)*.62);
for(int i=0;i<12;i++){float k=F[i].z;if(k<=0.)continue;float d=distance(w,F[i].xy);col+=vec3(1.,.33,.07)*k*exp(-d*d/5200.)*(.12+.95*pow(max(dot(n,normalize(vec3((F[i].xy-w)*.02,.55))),0.),2.));}
col=mix(col,vec3(dot(col,vec3(.33)))*vec3(1.05,.8,.72),M);
gl_FragColor=vec4(col,1.);}`;
let U=null;
if(gl){const mk=(t,s)=>{const o=gl.createShader(t);gl.shaderSource(o,s);gl.compileShader(o);if(!gl.getShaderParameter(o,gl.COMPILE_STATUS))console.error(gl.getShaderInfoLog(o));return o},P=gl.createProgram();gl.attachShader(P,mk(gl.VERTEX_SHADER,VS));gl.attachShader(P,mk(gl.FRAGMENT_SHADER,FSH));gl.linkProgram(P);
  if(gl.getProgramParameter(P,gl.LINK_STATUS)){gl.useProgram(P);gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer());gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,3,-1,-1,3]),gl.STATIC_DRAW);gl.enableVertexAttribArray(0);gl.bindAttribLocation(P,0,'a');const l=gl.getAttribLocation(P,'a');gl.enableVertexAttribArray(l);gl.vertexAttribPointer(l,2,gl.FLOAT,false,0,0);U={};for(const n of['R','C','K','V','T','Z','A','M','I','F'])U[n]=gl.getUniformLocation(P,n)}}
if(!U)$('sea').style.background='#0c2f39';

/* ---------- puffs: smoke, fire and spray are lumpy sprites, never soft glows ---------- */
const PUFF={};
function puffs(){const pal={white:['#fffef4','#ffe9a8'],yellow:['#fff0a0','#ffb52e'],orange:['#ffb038','#f2500f'],ember:['#d8420e','#5c1c10'],smoke:['#6a6763','#262729'],dark:['#3b3c3e','#121517'],foam:['#ffffff','#a9c6c8'],black:['#3a3a3b','#050607']};
  const hex=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16));for(const k in pal){const a=hex(pal[k][0]),b=hex(pal[k][1]);PUFF[k]=[0,1,2].map(()=>{const o=document.createElement('canvas');o.width=o.height=96;const x=o.getContext('2d');
    for(let i=0;i<34;i++){const an=rnd()*6.28,d=Math.sqrt(rnd())*30,r=mix(17,7,d/30)*rr(.7,1.2),px=48+Math.cos(an)*d,py=48+Math.sin(an)*d;for(let j=0;j<3;j++){const m=clamp((py+px-60)/80+.25-j*.17,0,1);x.fillStyle=`rgb(${a.map((v,n)=>mix(v,b[n],m)|0)})`;x.globalAlpha=j?.55:.9;x.beginPath();x.arc(px-j*r*.17,py-j*r*.2,r*(1-j*.26),0,7);x.fill()}}return o})}}
let P=[],shells=[],impacts=[],timers=[],now=0,shake=0,stop=0,slow=1,flash=0;
const after=(ms,f)=>timers.push({t:now+ms,f});
const puff=(kind,x,y,s,o={})=>{if(P.length<520)P.push({kind,x,y,s,vx:0,vy:0,g:1.4,life:0,max:800,r:rr(0,6.3),vr:rr(-.6,.6),v:rnd()*3|0,a:1,drag:.94,...o})};
function boom(x,y,k=1){impacts.unshift({x,y,t:0,k});impacts.length=Math.min(6,impacts.length);shake=Math.max(shake,13*k);flash=Math.max(flash,.5*k);
  for(let i=0;i<20*k;i++){const a=rr(0,6.28),v=rr(20,150)*k;puff('blast',x+rr(-6,6),y+rr(-6,6),c*rr(.45,.95)*k,{vx:Math.cos(a)*v,vy:Math.sin(a)*v-26,max:rr(520,1250),g:1.7,life:-rr(0,60)})}
  for(let i=0;i<24*k;i++){const a=rr(0,6.28),v=rr(120,430)*k;P.push({kind:'chip',x,y,vx:Math.cos(a)*v,vy:Math.sin(a)*v,z:0,vz:rr(160,420),life:0,max:rr(600,1300),s:rr(2,6)*k,r:rr(0,6),vr:rr(-14,14),hot:rnd()<.6,drag:.985})}
  for(let i=0;i<14;i++){const a=i/14*6.28+rr(-.2,.2);puff('foam',x+Math.cos(a)*c*.3,y+Math.sin(a)*c*.3,c*.3,{vx:Math.cos(a)*150*k,vy:Math.sin(a)*150*k,max:650,a:.7})}}
function splash(x,y){impacts.unshift({x,y,t:0,k:.62});impacts.length=Math.min(6,impacts.length);shake=Math.max(shake,3.5);
  for(let i=0;i<26;i++){const a=rr(0,6.28),v=rr(5,46);P.push({kind:'drop',x:x+rr(-4,4),y:y+rr(-4,4),vx:Math.cos(a)*v,vy:Math.sin(a)*v,z:0,vz:rr(120,390),life:0,max:1500,s:c*rr(.16,.42),r:rr(0,6),vr:0,v:rnd()*3|0,drag:.99})}
  for(let i=0;i<14;i++){const a=i/14*6.28;puff('foam',x,y,c*.32,{vx:Math.cos(a)*62,vy:Math.sin(a)*62,max:900,a:.8})}}

/* ---------- ships, seen from above, lit from the top left ---------- */
const sprites=new Map();
function poly(x,pts){x.beginPath();pts.forEach((p,i)=>i?x.lineTo(p[0],p[1]):x.moveTo(p[0],p[1]));x.closePath()}
function hullPath(x,L,B,sub){x.beginPath();if(sub){x.moveTo(-L/2,0);x.quadraticCurveTo(-L*.3,-B/2,-L*.1,-B/2);x.lineTo(L*.32,-B/2);x.quadraticCurveTo(L/2,-B*.45,L/2,0);x.quadraticCurveTo(L/2,B*.45,L*.32,B/2);x.lineTo(-L*.1,B/2);x.quadraticCurveTo(-L*.3,B/2,-L/2,0)}
  else{x.moveTo(-L/2,-B*.34);x.lineTo(-L*.36,-B/2);x.lineTo(L*.08,-B/2);x.quadraticCurveTo(L*.33,-B*.42,L/2,0);x.quadraticCurveTo(L*.33,B*.42,L*.08,B/2);x.lineTo(-L*.36,B/2);x.lineTo(-L/2,B*.34)}x.closePath()}
function box(x,a,b,w,h,top,k=1.6){x.fillStyle='rgba(4,12,16,.55)';x.fillRect(a+k,b+k*1.2,w,h);x.fillStyle=top;x.fillRect(a,b,w,h);x.fillStyle='rgba(255,255,255,.32)';x.fillRect(a,b,w,.9);x.fillRect(a,b,.9,h)}
function gun(x,a,b,s,dir,n=2){x.save();x.translate(a,b);x.scale(dir,1);x.fillStyle='rgba(4,12,16,.5)';x.beginPath();x.arc(1.3,1.8,s*.62,0,7);x.fill();x.strokeStyle='#20292d';x.lineWidth=s*.2;for(let i=0;i<n;i++){const o=(i-(n-1)/2)*s*.38;x.beginPath();x.moveTo(0,o);x.lineTo(s*1.55,o);x.stroke()}x.fillStyle='#a8b4b3';poly(x,[[-s*.6,-s*.42],[s*.2,-s*.55],[s*.58,-s*.28],[s*.58,s*.28],[s*.2,s*.55],[-s*.6,s*.42]]);x.fill();x.fillStyle='#758384';poly(x,[[-s*.6,0],[s*.58,0],[s*.58,s*.28],[s*.2,s*.55],[-s*.6,s*.42]]);x.fill();x.restore()}
function band(x,team,a,w,h){x.fillStyle=TEAM[team];x.globalAlpha=.92;x.fillRect(a-w/2,-h/2,w,h);x.globalAlpha=1}
function ship(type,team,burnt,size=c){const key=[type,team,burnt,size].join();if(sprites.has(key))return sprites.get(key);
  const len=FLEET[type],sub=type===2,k=Math.max(D,2),o=document.createElement('canvas'),pw=len*size+16,ph=size+16;o.width=pw*k;o.height=ph*k;const x=o.getContext('2d');x.scale(k,k);x.translate(pw/2,ph/2);
  const L=len*size*.95,B=size*(sub?.42:len===4?.72:len===3?.6:.54),u=B/30;
  if(size>20){x.save();x.translate(4,6);x.fillStyle='rgba(2,10,14,.5)';hullPath(x,L,B,sub);x.fill();x.restore();x.strokeStyle='rgba(220,236,234,.5)';x.lineWidth=3;hullPath(x,L+3,B+3,sub);x.stroke()}
  x.fillStyle=sub?'#1d272b':'#36444a';hullPath(x,L,B,sub);x.fill();
  x.save();x.scale(.965,.86);x.fillStyle=sub?'#344248':'#6d7d80';hullPath(x,L,B,sub);x.fill();x.save();x.clip();x.fillStyle=sub?'#48585d':'#8b9a9a';x.fillRect(-L/2,-B/2,L,B*.42);x.strokeStyle='rgba(12,26,32,.22)';x.lineWidth=.8;for(let i=-L/2;i<L/2;i+=6*u){x.beginPath();x.moveTo(i,-B);x.lineTo(i,B);x.stroke()}x.restore();x.restore();
  if(sub){box(x,-L*.05,-B*.2,L*.2,B*.4,'#5f7074');x.fillStyle='#12191c';x.beginPath();x.arc(L*.09,0,B*.09,0,7);x.fill();x.strokeStyle='#1a2428';x.lineWidth=1.4;for(const i of[.24,.3,.36]){x.strokeRect(L*i-3,-B*.16,5,B*.32)}poly(x,[[-L*.42,-B*.5],[-L*.36,-B*.5],[-L*.33,0],[-L*.36,B*.5],[-L*.42,B*.5]]);x.fillStyle='#2b383d';x.fill();band(x,team,-L*.2,5*u,B*.74)}
  else if(len===4){gun(x,L*.27,0,10*u,1,3);gun(x,L*.15,0,10*u,1,3);gun(x,-L*.27,0,10*u,-1,3);box(x,-L*.17,-B*.29,L*.235,B*.58,'#8f9d9c',2.2);box(x,-L*.02,-B*.2,L*.075,B*.4,'#b9c3c0',2.2);x.fillStyle='#132026';x.fillRect(L*.043,-B*.17,2.2,B*.34);for(const i of[-.075,-.135]){x.fillStyle='#1c2529';x.beginPath();x.ellipse(L*i,0,4.6*u,5.8*u,0,0,7);x.fill();x.fillStyle='#070b0d';x.beginPath();x.ellipse(L*i,0,2.800*u,3.900*u,0,0,7);x.fill()}for(const s of[-1,1])for(const i of[-.13,-.05])box(x,L*i,s*B*.36-1.6*u,7*u,3.200*u,'#c8cec6',1);band(x,team,-L*.405,6*u,B*.76)}
  else if(len===3){gun(x,L*.24,0,10*u,1,2);box(x,-L*.13,-B*.28,L*.27,B*.56,'#8f9d9c',2);box(x,L*.03,-B*.2,L*.08,B*.4,'#b9c3c0',2);x.fillStyle='#132026';x.fillRect(L*.098,-B*.17,2.200,B*.34);x.beginPath();x.ellipse(-L*.05,0,5*u,5.500*u,0,0,7);x.fill();band(x,team,-L*.33,6*u,B*.84)}
  else if(type===3){gun(x,L*.21,0,10*u,1,1);box(x,-L*.17,-B*.27,L*.27,B*.54,'#9aa7a5',2);x.fillStyle='#132026';x.fillRect(L*.06,-B*.2,2.400,B*.4);x.beginPath();x.arc(-L*.08,0,4*u,0,7);x.fill();band(x,team,-L*.33,6*u,B*.84)}
  else{box(x,-L*.02,-B*.24,L*.18,B*.48,'#9aa7a5',2);x.fillStyle='#132026';x.fillRect(L*.125,-B*.18,2.400,B*.36);for(const s of[-1,1])box(x,-L*.24,s*B*.24-3.400*u,L*.2,6.800*u,'#5c6b6e',1.800);band(x,team,-L*.36,5*u,B*.8)}
  if(burnt){x.globalCompositeOperation='source-atop';x.fillStyle='rgba(22,13,10,.74)';x.fillRect(-pw,-ph,pw*2,ph*2);const s0=seed;for(let i=0;i<len*7;i++){x.fillStyle=rnd()<.25?'rgba(190,64,16,.5)':'rgba(5,5,6,.6)';x.beginPath();x.arc(rr(-L/2,L/2),rr(-B/2,B/2),rr(1.500,5)*u,0,7);x.fill()}seed=s0}
  o.pw=pw;o.ph=ph;sprites.set(key,o);return o}
function drawShip(own,s,team,ti){const[x0,y0]=cellXY(own,s.cells[0]),[x1,y1]=cellXY(own,s.cells.at(-1)),mx=(x0+x1)/2,my=(y0+y1)/2,k=s.sink,dead=k>=0,o=ship(ti,team,dead);X.save();if(s.lift){X.translate(s.lift.x,s.lift.y);X.scale(1.1,1.1)}else X.translate(mx+(s.dx||0),my+(s.dy||0));if(s.hop>0)X.scale(1+.09*Math.sin(s.hop*Math.PI),1+.09*Math.sin(s.hop*Math.PI));X.rotate((s.ac?0:Math.PI/2)+(s.flip?Math.PI:0)+(s.da||0)+(s.hop>0?Math.sin(s.hop*12)*.07:0));
  if(!dead){const b=Math.sin(now/900+mx)*.8;X.translate(0,b);X.drawImage(o,-o.pw/2,-o.ph/2,o.pw,o.ph)}
  else{const e=clamp(k/1500,0,1),q=1-Math.pow(1-e,3);X.globalAlpha=mix(1,.62,clamp((k-700)/1500,0,1));for(const sd of[-1,1]){X.save();X.translate(sd*c*.1*q,sd*c*.05*q);X.rotate(sd*.13*q);X.beginPath();const J=[[0,-1],[.12,-.5],[-.1,-.15],[.1,.2],[-.08,.55],[.06,1]];J.forEach(([a,b],i)=>X[i?'lineTo':'moveTo'](a*c*.6,b*o.ph/2));X.lineTo(sd*o.pw,o.ph/2);X.lineTo(sd*o.pw,-o.ph/2);X.closePath();X.clip();const z=mix(1,.94,q);X.scale(z,z);X.drawImage(o,-o.pw/2,-o.ph/2,o.pw,o.ph);X.restore()}}
  X.restore()}

/* ---------- your flagship: the thing you hold ---------- */
const flag={off:0,wake:0},turret={a:-Math.PI/2,aim:-Math.PI/2,rec:[0,0,0],y:0};
let deckC;
function deck(team){const key='deck'+team+FS;if(sprites.has(key))return sprites.get(key);const k=D*FS,o=document.createElement('canvas');o.width=300*k;o.height=1100*k;const x=o.getContext('2d');x.scale(k,k);x.translate(150,6);
  const hull=(w)=>{x.beginPath();x.moveTo(0,0);x.bezierCurveTo(w*.42,52,w*.92,120,w,250);x.lineTo(w,1100);x.lineTo(-w,1100);x.lineTo(-w,250);x.bezierCurveTo(-w*.92,120,-w*.42,52,0,0);x.closePath()};
  x.save();x.translate(12,16);x.fillStyle='rgba(2,10,14,.5)';hull(122);x.fill();x.restore();x.fillStyle='#2a363b';hull(122);x.fill();x.save();x.translate(0,14);x.fillStyle='#75858a';hull(110);x.fill();x.clip();
  x.fillStyle='#87979a';x.fillRect(-120,0,112,1100);x.strokeStyle='rgba(14,28,34,.28)';x.lineWidth=1.500;for(let y=30;y<1100;y+=44){x.beginPath();x.moveTo(-120,y);x.lineTo(120,y);x.stroke()}for(const v of[-74,-37,0,37,74]){x.beginPath();x.moveTo(v,0);x.lineTo(v,1100);x.stroke()}
  // dazzle camouflage, as painted on real warships
  for(const[f,pts]of[['#26343a',[[-120,150],[-10,40],[34,40],[-120,232]]],['#26343a',[[120,120],[8,236],[60,236],[120,190]]],['#d3dad4',[[-120,236],[-120,262],[30,120],[14,110]]],['#26343a',[[-120,330],[-30,262],[-52,410],[-120,372]]],['#d3dad4',[[120,262],[52,300],[120,318]]],['#26343a',[[120,330],[40,330],[120,470]]],['#26343a',[[-120,470],[20,560],[-120,640]]],['#26343a',[[120,560],[30,700],[120,760]]],['#26343a',[[-120,760],[60,860],[-120,940]]]]){x.fillStyle=f;x.globalAlpha=.86;poly(x,pts);x.fill()}x.globalAlpha=1;
  x.restore();x.strokeStyle='rgba(214,226,224,.55)';x.lineWidth=2;x.save();x.translate(-1,14);x.beginPath();x.moveTo(0,2);x.bezierCurveTo(-46,54,-101,122,-110,250);x.lineTo(-110,1100);x.stroke();x.restore();
  // breakwater, chains, hatches, team paint
  x.fillStyle=TEAM[team];poly(x,[[0,58],[24,86],[24,104],[0,78],[-24,104],[-24,86]]);x.fill();
  for(const s of[-1,1]){x.strokeStyle='#222d32';x.lineWidth=4;x.setLineDash([5,3]);x.beginPath();x.moveTo(s*13,40);x.lineTo(s*17,132);x.stroke();x.setLineDash([]);x.fillStyle='#222d32';x.beginPath();x.arc(s*17,136,7,0,7);x.fill();x.fillStyle='#a3b0af';x.beginPath();x.arc(s*17-1,135,3.500,0,7);x.fill()}
  x.strokeStyle='rgba(8,18,22,.6)';x.lineWidth=7;x.beginPath();x.moveTo(-74,176);x.lineTo(0,146);x.lineTo(74,176);x.stroke();x.strokeStyle='#b5c0be';x.lineWidth=4;x.beginPath();x.moveTo(-75,173);x.lineTo(0,143);x.lineTo(75,173);x.stroke();
  for(const y of[330,372])for(const s of[-1,1])box(x,s*82-13,y,26,30,'#5f6f73',3);box(x,-62,520,124,520,'#8f9d9c',7);box(x,-48,540,96,70,'#aeb9b6',6);x.fillStyle='#132026';x.fillRect(-42,546,84,12);
  sprites.set(key,o);return o}
function drawTurret(tx,ty,sc,a,rec,team){X.save();X.translate(tx,ty);X.scale(sc,sc);X.fillStyle='rgba(6,14,18,.55)';X.beginPath();X.arc(5,8,60,0,7);X.fill();X.fillStyle='#3a484d';X.beginPath();X.arc(0,0,58,0,7);X.fill();X.strokeStyle='#97a5a5';X.lineWidth=2;X.beginPath();X.arc(0,0,57,2.4,5.500);X.stroke();
  for(const sh of[1,0]){X.save();if(sh)X.translate(9,14);X.rotate(a);for(let i=0;i<3;i++){const o=(i-1)*25,r=rec[i]*26,x0=30-r;if(sh){X.fillStyle='rgba(3,10,13,.42)';X.fillRect(x0,o-7,132,14);continue}
      X.fillStyle='#1c262b';X.fillRect(x0,o-8.500,60,17);X.fillStyle='#4a595e';X.fillRect(x0,o-8.500,60,8);X.fillStyle='#232e33';X.fillRect(x0+58,o-6.500,74,13);X.fillStyle='#5c6c70';X.fillRect(x0+58,o-6.500,74,5.500);X.fillStyle='#131b1f';X.fillRect(x0+122,o-8,12,16);X.fillStyle='#758588';X.fillRect(x0+122,o-8,12,5);X.fillStyle='#040708';X.fillRect(x0+132,o-3.500,3,7)}
    X.restore()}
  X.save();X.rotate(a);const body=[[-56,-34],[-34,-48],[22,-48],[50,-30],[50,30],[22,48],[-34,48],[-56,34]];X.fillStyle='#17211f';X.save();X.translate(0,0);poly(X,body.map(([p,q])=>[p*1.04,q*1.05]));X.fill();X.restore();X.fillStyle='#82918f';poly(X,body);X.fill();
  X.fillStyle='#a5b1ad';poly(X,[[-56,-34],[-34,-48],[22,-48],[10,-24],[-30,-24]]);X.fill();X.fillStyle='#5a696b';poly(X,[[-56,34],[-34,48],[22,48],[10,24],[-30,24]]);X.fill();X.fillStyle='#6a7a7b';poly(X,[[22,-48],[50,-30],[50,30],[22,48],[10,24],[10,-24]]);X.fill();
  X.fillStyle='#93a19e';X.fillRect(-32,-24,42,48);X.fillStyle='#4f5e61';X.fillRect(-28,-62,15,13);X.fillRect(-28,49,15,13);X.fillStyle='#0f181c';for(const v of[-31,-6,19])X.fillRect(38,v,12,12);X.fillStyle=TEAM[team];X.fillRect(-27,-24,9,48);X.fillRect(-13,-24,4,48);X.fillStyle='#46555a';for(const[p,q]of[[-46,-30],[-46,30],[-32,-40],[14,-40],[-32,40],[14,40]]){X.beginPath();X.arc(p,q,2,0,7);X.fill()}X.restore();X.restore()}
function drawFlag(team){const y=flagY(),o=deck(team);X.drawImage(o,W/2-150*FS,y-6*FS,300*FS,1100*FS);const[tx,ty]=turretXY();drawTurret(W/2,y+415*FS,FS*1.08,mix(-Math.PI/2,turret.a,.8),[0,0,0],team);drawTurret(tx,ty,FS,turret.a,turret.rec,team)}

/* ---------- camera ---------- */
const cam={y:0,from:0,to:0,t:1,d:1,z:1,zt:1,fx:0,fy:0,tilt:0,tiltT:0};
function goto(own,ms=620){cam.from=cam.y;cam.to=own?GAP:0;cam.t=0;cam.d=calm?1:ms}
let own=false,streak=0,aim=null,viewer=0,over=null,desat=0;
const say=t=>$('say').textContent=t;

/* ---------- battle ---------- */
function newGame(m){drag=null;mode=m||mode;G={fleet:[makeFleet(),makeFleet()],shots:[new Set,new Set],turn:0};P=[];shells=[];impacts=[];timers=[];streak=0;aim=null;viewer=0;over=null;flag.off=0;flag.wake=0;slow=1;stop=0;shake=0;flash=0;cam.zt=cam.z=1;cam.tilt=cam.tiltT=0;desat=0;turret.a=turret.aim=-Math.PI/2;turret.rec=[0,0,0];$('end').className='';$('end').textContent=''}
function ui(){const b=$('bar');b.innerHTML='';const add=(cls,html,fn,label)=>{const e=document.createElement('button');e.className=cls;e.innerHTML=html;if(label)e.setAttribute('aria-label',label);e.onclick=fn;b.append(e);return e};
  const two='<svg viewBox="0 0 28 28"><path fill="#5aa4f4" d="M9 5a4 4 0 1 1 0 8 4 4 0 0 1 0-8zM1.500 23c0-5 3-8 7.500-8 1.800 0 3.300.5 4.500 1.300-1.200 1.700-1.800 4-1.800 6.700z"/><path fill="#ff6552" d="M19.500 5a4 4 0 1 1 0 8 4 4 0 0 1 0-8zM13.500 23c0-5 2-8 6-8s7 3 7 8z"/></svg>';
  if(placing()){add('','<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.600"><path d="M3 7h4l9 10h5m-3-3 3 3-3 3M3 17h4l2.500-2.800M13 9.800 16 7h5m-3-3 3 3-3 3"/></svg>',shuffle,'Shuffle your fleet');
    if(phase==='start'){add('go','Battle',()=>begin('bot'));add('',two,()=>begin('two'),'Two players on this phone')}else if(G.set)add('go','Ready',()=>viewer?cover(0,'aim'):cover(1,'place'))}
  if(phase==='end'){add('go','Rematch',()=>{if(mode==='bot'){const f=G.fleet[0].map(q=>({cells:q.cells,ac:q.ac,flip:q.flip,sink:-1}));startScreen();G.fleet[0]=f}else begin('two')}).focus({preventScroll:true})}
  $('peek').hidden=!(phase==='aim'&&!own);$('home').style.visibility=phase==='start'?'hidden':'visible'}
function begin(m){mode=m;if(m==='two')cover(0,'place',true);else{snd.ready();own=true;cam.y=cam.to=GAP;phase='wait';ui();toEnemy(100)}}
function shuffle(){snd.deal();const old=G.fleet[viewer],nw=makeFleet();nw.forEach((q,i)=>{const[a,b]=mid(old[i]),[x,y]=mid(q);q.dx=a-x;q.dy=b-y;q.da=(old[i].ac?0:Math.PI/2)-(q.ac?0:Math.PI/2)});G.fleet[viewer]=nw;G.set=true;ui()}
const mid=q=>{const a=cellXY(true,q.cells[0]),b=cellXY(true,q.cells.at(-1));return[(a[0]+b[0])/2,(a[1]+b[1])/2]};
function wiggle(){if(calm)return;G.fleet[viewer].forEach((q,i)=>after(350+i*130,()=>{if(placing())q.hop=1}))}
function toEnemy(d=0){after(d,()=>{own=false;goto(false);after(calm?30:560,()=>{phase='aim';ui();say('Your turn. Aim and fire.')})})}
function fireSalvo(cell,fromEnemy){phase='fly';ui();const target=fromEnemy?viewer:1-G.turn,s=shipAt(target,cell),willSink=s&&s.cells.every(v=>v===cell||G.shots[G.turn].has(v)),last=willSink&&left(target)===1,n=Math.min(3,1+streak+(last?2:0)),[tx,ty]=cellXY(fromEnemy,cell);
  const fly=last&&!calm?1500:fromEnemy?820:560;if(!fromEnemy){const[x0,y0]=turretXY();turret.aim=Math.atan2(ty-y0,tx-x0)}
  if(last&&!calm){after(180,()=>{cam.zt=1.55;cam.fx=tx;cam.fy=ty;slow=.62})}
  for(let i=0;i<n;i++)after((fromEnemy?0:130)+i*85,()=>{const b=n===1?1:n===2?i*2:i,jx=n>1?rr(-.2,.2)*c:0,jy=n>1?rr(-.2,.2)*c:0;let x0,y0;
    if(fromEnemy){x0=W/2+rr(-90,90);y0=cam.y-60}else{const[a,bb]=turretXY(),o=(b-1)*25*FS,L=162*FS,q=turret.aim;x0=a+Math.cos(q)*L-Math.sin(q)*o;y0=bb+Math.sin(q)*L+Math.cos(q)*o;turret.rec[b]=1;shake=Math.max(shake,8);for(let j=0;j<9;j++){const v=rr(60,330);puff('blast',x0,y0,rr(13,30)*FS,{vx:Math.cos(q+rr(-.26,.26))*v,vy:Math.sin(q+rr(-.26,.26))*v,max:rr(220,640),drag:.88})}for(let j=0;j<4;j++)puff('smoke',x0,y0,34*FS,{vx:Math.cos(q+rr(-.9,.9))*70,vy:Math.sin(q+rr(-.9,.9))*70,max:1100,a:.6})}
    snd.gun(streak,fromEnemy);if(!i)snd.shell(fly/1000,fromEnemy||last);buzz(25);shells.push({x0,y0,x1:tx+jx,y1:ty+jy,t:0,d:fly,h:last?150:90,end:i===n-1,cell,target,trail:0})})}
function land(sh){const{cell,target}=sh,s=shipAt(target,cell);if(!sh.end){if(s){boom(sh.x1,sh.y1,.55);snd.hit(.55)}else splash(sh.x1,sh.y1);return}
  G.shots[G.turn].add(cell);const enemy=target===viewer&&own,[x,y]=cellXY(own,cell);slow=1;
  if(!s){splash(x,y);snd.splash();streak=0;say('Miss');after(calm?500:1050,nextTurn);return}
  streak++;boom(x,y,1.05);stop=calm?0:70;snd.hit();buzz([40,30,90]);const sunk=isSunk(target,s);say(sunk?'Ship sunk':'Hit');
  if(!sunk){after(700,again);return}
  const fin=left(target)===0;stop=calm?0:fin?170:110;s.cells.forEach((v,i)=>{const[p,q]=cellXY(own,v);after(120+i*130,()=>{boom(p+rr(-6,6),q+rr(-6,6),fin?1.200:.85);snd.hit(fin?1.1:.8)})});after(170,()=>{s.sink=0;snd.sink();buzz([120,40,200])});
  after(fin?1900:1500,fin?()=>finish(G.turn):again)}
function again(){if(mode==='bot'&&G.turn===1)after(500,()=>fireSalvo(botPick(),true));else{phase='aim';ui()}}
function nextTurn(){G.turn=1-G.turn;phase='wait';ui();if(mode==='bot'){if(G.turn===1){own=true;goto(true);after(1150,()=>fireSalvo(botPick(),true))}else toEnemy(100)}else cover(G.turn)}
/* Turn change on one phone: black clouds burst out of the last shot and swallow the screen. Everything is
   swapped while they are solid, and they open on the next player's guns, never on anyone's fleet. */
const IN=560,SHUT=1750,OUT=720;let cl=null;
function cover(p,to='aim',fresh=false){phase='pass';ui();const i=impacts[0],o=!fresh&&!own&&i?[i.x,i.y-cam.y]:[W/2,H*.5],q=[],nx=5,ny=Math.ceil(H/W*5);
  for(let a=0;a<=nx;a++)for(let b=0;b<=ny;b++){const x=(a+rr(-.35,.35))*W/nx,y=(b+rr(-.35,.35))*H/ny,d=Math.hypot(x-o[0],y-o[1])/Math.hypot(W,H);q.push({x,y,s:W*rr(.27,.42),w:d*230+rr(0,60),r:rr(0,6.3),v:rnd()*3|0,k:rnd()<.24?'dark':'black',u:rr(-.5,.5)})}
  q.sort(()=>rnd()-.5);cl={t:0,p,to,fresh,o,q,done:false};shake=Math.max(shake,10);snd.clouds();buzz(60)}
function swap(){const{p,fresh,to}=cl;if(fresh)newGame('two');const pl=to==='place';if(pl){G.fleet[p]=parked();G.set=false}G.turn=p;viewer=p;P=[];shells=[];impacts=[];streak=0;aim=null;own=pl;cam.y=cam.from=cam.to=pl?GAP:0;cam.t=1;turret.a=turret.aim=-Math.PI/2;$('who').textContent=NAMES[p];$('who').style.color=['#62a9f7','#ff6552'][p];$('pass').className='on';say(NAMES[p]+' turn');cl.done=true}
function clouds(dt){if(!cl)return;cl.t+=dt;if(!cl.done&&cl.t>=IN)swap();if(cl.t>=SHUT&&!cl.open){cl.open=true;$('pass').className='';snd.clear()}if(cl.t>=SHUT+OUT*.6&&phase==='pass'){phase=cl.to;ui();if(phase==='place')wiggle()}if(cl.t>=SHUT+OUT)cl=null}
function drawClouds(){if(!cl)return;const t=cl.t,out=clamp((t-SHUT)/OUT,0,1);X.setTransform(D,0,0,D,0,0);const solid=calm?(t<IN?t/IN:1-out):t<IN?clamp((t-IN*.72)/(IN*.2),0,1):1-clamp(out/.3,0,1);
  X.globalAlpha=solid;X.fillStyle='#0b0c0d';X.fillRect(0,0,W,H);if(calm){X.globalAlpha=1;return}
  for(const q of cl.q){const k=clamp((t-q.w)/(IN-290),0,1);if(k<=0)continue;const e=1-Math.pow(1-k,3),dx=q.x-W/2,dy=q.y-H/2,l=Math.hypot(dx,dy)||1,g=out*out,x=mix(cl.o[0],q.x,e)+dx/l*g*W*.95+Math.sin(t/700+q.r)*5,y=mix(cl.o[1],q.y,e)+dy/l*g*W*.95+Math.cos(t/800+q.r)*5,z=q.s*mix(.25,1,e)*(1+out*.35);
    X.globalAlpha=1-Math.pow(out,2.2);X.save();X.translate(x,y);X.rotate(q.r+q.u*t/1400+out*q.u*2);X.drawImage(PUFF[q.k][q.v],-z*1.35,-z*1.35,z*2.7,z*2.7);X.restore()}X.globalAlpha=1}
function finish(w){phase='won';ui();over=w;cam.zt=1;turret.aim=-Math.PI/2;const win=mode==='two'||w===0;if(win){flag.t=now;for(let i=0;i<3;i++)after(1000+i*150,()=>{turret.rec[i]=1;snd.gun(2);shake=9;const[a,b]=turretXY(),L=162*FS,o=(i-1)*25*FS;for(let j=0;j<12;j++)puff('blast',a+o,b-L,rr(16,36)*FS,{vx:rr(-60,60),vy:-rr(80,360),max:rr(300,800),drag:.9})})}else cam.tiltT=.09;
  after(650,()=>{const e=$('end');e.textContent=mode==='two'?NAMES[w]+' wins':w?'Defeat':'Victory';e.className='on';win?snd.victory():snd.defeat();say(e.textContent)});after(1000,()=>{phase='end';ui()})}

/* ---------- step ---------- */
let emit=0;
function burning(p){const out=[];for(const v of G.shots[1-p]){const s=shipAt(p,v);if(s)out.push([v,s.sink<0?1:clamp(1-(s.sink-1500)/6000,.34,1)])}return out}
function update(dt){now+=dt;clouds(dt);shake*=Math.exp(-dt/95);flash*=Math.exp(-dt/45);if(stop>0){stop-=dt;return}for(let i=0;i<timers.length;i++)if(timers[i].t<=now){const f=timers.splice(i--,1)[0].f;f();}
  const st=dt*slow,s=st/1000;cam.t=Math.min(1,cam.t+dt/cam.d);cam.y=mix(cam.from,cam.to,ease(cam.t));if(cam.d===1)cam.y=cam.to;cam.z=mix(cam.z,cam.zt,1-Math.exp(-dt/170));cam.tilt=mix(cam.tilt,cam.tiltT,1-Math.exp(-dt/900));if(over===1&&mode==='bot')desat=Math.min(.6,desat+dt/2500);
  let da=turret.aim-turret.a;turret.a+=da*(1-Math.exp(-dt/45));for(let i=0;i<3;i++)turret.rec[i]*=Math.exp(-dt/150);
  if(over!==null&&(mode==='two'||over===0)){const k=clamp((now-flag.t)/2400,0,1);flag.off=-(ey+c*N+14-H*.33)*(1-Math.pow(1-k,3));flag.wake=k<1?1:.35}
  for(const i of impacts)i.t+=s;impacts=impacts.filter(i=>i.t<2.5);
  for(const p of G.fleet)for(const q of p){if(q.sink>=0)q.sink+=st;if(q.dx||q.dy||q.da){const e=calm?0:Math.exp(-dt/60);q.dx=(q.dx||0)*e;q.dy=(q.dy||0)*e;q.da=(q.da||0)*e;if(Math.abs(q.dx)+Math.abs(q.dy)<.2&&Math.abs(q.da)<.004)q.dx=q.dy=q.da=0}if(q.hop>0)q.hop=Math.max(0,q.hop-dt/420)}
  for(const h of shells){h.t+=st;h.trail+=st;const k=Math.min(1,h.t/h.d);h.x=mix(h.x0,h.x1,k);h.y=mix(h.y0,h.y1,k);h.z=Math.sin(k*Math.PI)*h.h;if(h.trail>26){h.trail=0;puff('smoke',h.x,h.y-h.z,8,{max:460,a:.5,g:1.8})}}
  const done=shells.filter(h=>h.t>=h.d);shells=shells.filter(h=>h.t<h.d);done.forEach(land);
  for(const p of P){p.life+=st;if(p.life<0)continue;const f=Math.pow(p.drag,st/16);p.vx*=f;p.vy*=f;p.x+=p.vx*s;p.y+=p.vy*s;p.r+=p.vr*s;if(p.z!==undefined){p.vz-=620*s;p.z+=p.vz*s;if(p.z<0)p.life=p.max}}
  P=P.filter(p=>p.life<p.max);
  emit+=st;if(emit>95){emit=0;const vis=own?viewer:1-viewer;{for(const[v,k]of burning(vis)){if(rnd()<.16*k)snd.crackle();const[x,y]=cellXY(own,v);if(over!==null&&!own&&y>flagY()+8*FS&&Math.abs(x-W/2)<128*FS)continue;puff('blast',x+rr(-.14,.14)*c,y+rr(-.1,.12)*c,c*.36*k,{vy:-26,vx:9,max:rr(380,620)*k+140,g:.9});if(rnd()<.55)puff(rnd()<.5?'smoke':'dark',x,y-c*.12,c*.3*k,{vx:rr(20,42),vy:-rr(16,34),max:rr(1200,2300),g:2.600,a:.5,drag:.995})}
    if(!own){const y=flagY(),w=flag.wake;for(const sd of[-1,1]){puff('foam',W/2+sd*rr(4,60)*FS,y+rr(10,90)*FS,rr(8,16)*FS*(1+w),{vx:sd*rr(24,50)*(1+w),vy:rr(16,40)*(1+w*4),max:1300,a:.4+w*.3,g:1.900})}}}}}

/* ---------- draw ---------- */
function seaDraw(sx,sy){if(!U)return;const e=$('sea');gl.viewport(0,0,e.width,e.height);gl.uniform2f(U.R,e.width,e.height);gl.uniform2f(U.V,W,H);gl.uniform2f(U.C,...pivot());gl.uniform2f(U.K,sx,cam.y+sy);gl.uniform1f(U.T,calm?4:now/1000+3);gl.uniform1f(U.Z,cam.z);gl.uniform1f(U.A,cam.tilt);gl.uniform1f(U.M,desat);
  const I=new Float32Array(24).fill(-1);impacts.forEach((v,i)=>I.set([v.x,v.y,v.t,v.k],i*4));gl.uniform4fv(U.I,I);const F=new Float32Array(36);let n=0;if(G){for(const v of impacts)if(n<3&&v.k>.7&&v.t<.6)F.set([v.x,v.y,(1-v.t/.6)*1.500],n++*3);for(const[v,k]of burning(own?viewer:1-viewer).slice(-(12-n))){const[x,y]=cellXY(own,v);F.set([x,y,k*(.42+.1*Math.sin(now/70+v))],n++*3)}}gl.uniform3fv(U.F,F);gl.drawArrays(gl.TRIANGLES,0,3)}
const pivot=()=>cam.z>1.001?[cam.fx,cam.fy-cam.to]:[W/2,H/2];
function grid(y,strong){X.lineWidth=1;X.strokeStyle=`rgba(214,236,232,${strong?.2:.13})`;X.beginPath();for(let i=0;i<=N;i++){X.moveTo(bx,y+i*c);X.lineTo(bx+N*c,y+i*c);X.moveTo(bx+i*c,y);X.lineTo(bx+i*c,y+N*c)}X.stroke();X.strokeStyle='rgba(230,242,238,.75)';X.lineWidth=2.500;const a=14;for(const[p,q,u,v]of[[bx,y,1,1],[bx+N*c,y,-1,1],[bx,y+N*c,1,-1],[bx+N*c,y+N*c,-1,-1]]){X.beginPath();X.moveTo(p+u*a,q);X.lineTo(p,q);X.lineTo(p,q+v*a);X.stroke()}}
function board(isOwn){const p=isOwn?viewer:1-viewer,y=isOwn?oy:ey;grid(y,isOwn?placing():phase==='aim');
  if(isOwn&&drag&&drag.moved){const h=drag,g=h.spot,cells=g?line(g[0],g[1],h.s.cells.length,h.s.ac):[];X.fillStyle='rgba(255,90,31,.34)';for(const v of cells){const[x,q]=cellXY(true,v);X.fillRect(x-c/2+1,q-c/2+1,c-2,c-2)}}
  G.fleet[p].forEach((s,i)=>{if(!s.lift&&(isOwn||s.sink>=0))drawShip(isOwn,s,p,i)});G.fleet[p].forEach((s,i)=>{if(s.lift)drawShip(isOwn,s,p,i)});
  for(const v of G.shots[1-p]){const[x,q]=cellXY(isOwn,v),s=shipAt(p,v);if(!s){X.fillStyle='rgba(3,16,21,.45)';X.beginPath();X.ellipse(x+1,q+2,c*.27,c*.22,v,0,7);X.fill();X.save();X.translate(x,q);X.rotate(v*1.7);const z=c*.2;for(const[dx,dy,m,al]of[[0,0,1.5,.38],[-.5,.25,.75,.85],[.45,-.15,.85,.85],[.1,.55,.55,.8]]){X.globalAlpha=al;X.drawImage(PUFF.foam[v%3],(dx-m)*z,(dy-m)*z,m*z*2,m*z*2)}X.globalAlpha=1;X.restore()}
    else if(s.sink<0){X.save();X.translate(x,q);X.rotate(v);X.fillStyle='rgba(8,8,9,.9)';poly(X,[[-.3,-.12],[-.1,-.32],[.16,-.2],[.33,-.02],[.14,.12],[.17,.31],[-.12,.2],[-.32,.16]].map(m=>m.map(n=>n*c)));X.fill();X.restore()}}}
function crosshair(){if(aim===null||phase!=='aim'||own)return;const[x,y]=cellXY(false,aim),bad=G.shots[G.turn].has(aim),e=c*(.5+.04*Math.sin(now/110)),col=bad?'rgba(220,230,228,.45)':'#ff5a1f';X.fillStyle=bad?'rgba(220,230,228,.05)':'rgba(255,90,31,.13)';X.fillRect(bx,y-c/2,N*c,c);X.fillRect(x-c/2,ey,c,N*c);X.strokeStyle=col;X.lineWidth=3;for(const[u,v]of[[1,1],[-1,1],[1,-1],[-1,-1]]){X.beginPath();X.moveTo(x+u*e,y+v*e*.4);X.lineTo(x+u*e,y+v*e);X.lineTo(x+u*e*.4,y+v*e);X.stroke()}X.beginPath();X.moveTo(x-7,y);X.lineTo(x+7,y);X.moveTo(x,y-7);X.lineTo(x,y+7);X.stroke()}
function drawP(p){if(p.life<0)return;const k=p.life/p.max;if(p.kind==='chip'){X.save();X.translate(p.x,p.y-p.z);X.rotate(p.r);X.fillStyle=p.hot&&k<.6?(k<.3?'#ffd35c':'#ff6a1c'):'#15191b';X.fillRect(-p.s/2,-p.s/3,p.s*1.500,p.s*.7);X.restore();return}
  const im=(n,s,a,y=p.y)=>{if(a<=0)return;X.globalAlpha=a;X.save();X.translate(p.x,y);X.rotate(p.r);X.drawImage(PUFF[n][p.v],-s,-s,s*2,s*2);X.restore()};
  if(p.kind==='drop'){im('foam',p.s*(.7+p.z/160),.85,p.y-p.z)}
  else{const s=p.s*(1+p.g*(1-Math.pow(1-k,2)))*.62;if(p.kind==='blast'){const n=k<.1?'white':k<.26?'yellow':k<.5?'orange':k<.72?'ember':'dark';im(n,s,p.a*(k>.7?(1-k)/.3:1))}else im(p.kind,s,p.a*(1-k))}X.globalAlpha=1}
function strip(p,vertical){const small=H<=620,sz=vertical?(small?15:18):small?17:23;if(!vertical){const g=small?6:9,tot=FLEET.reduce((a,b)=>a+b*sz,0)+g*4;let x=(W-tot)/2;const y=small?58:74;FLEET.forEach((n,i)=>{const s=G.fleet[p][i],dead=s.sink>=0;mini(x+n*sz/2,y,i,p,dead,sz,0);x+=n*sz+g})}
  else{const x=small?40:46;let y=H-(small?24:34);FLEET.forEach((n,i)=>{mini(x,y,i,p,G.fleet[p][i].sink>=0,sz,0);const s=G.fleet[p][i];y-=sz+(small?8:14)})}}
function mini(x,y,i,p,dead,sz){const o=ship(i,p,dead,sz);X.save();X.translate(x,y);if(dead){X.globalAlpha=.85;for(const d of[-1,1]){X.save();X.translate(d*2.500,d*1.500);X.rotate(d*.16);X.beginPath();X.rect(d<0?-99:0,-30,99,60);X.clip();X.drawImage(o,-o.pw/2,-o.ph/2,o.pw,o.ph);X.restore()}X.strokeStyle='#ff5a1f';X.lineWidth=2.500;X.beginPath();X.moveTo(-5,-6);X.lineTo(5,6);X.moveTo(5,-6);X.lineTo(-5,6);X.stroke()}else X.drawImage(o,-o.pw/2,-o.ph/2,o.pw,o.ph);X.restore()}
function draw(){const sk=calm?0:shake,sx=Math.sin(now*.09)*sk,sy=Math.cos(now*.123)*sk;seaDraw(sx,sy);X.setTransform(D,0,0,D,0,0);X.clearRect(0,0,W,H);
  const[px,py]=pivot();X.save();X.translate(px,py);X.scale(cam.z,cam.z);X.rotate(cam.tilt);X.translate(-px-sx,-py-cam.y-sy);
  if(cam.y<GAP*.98)board(false);if(cam.y>GAP*.02||own)board(true);crosshair();
  const lay=p=>p.kind==='foam'&&p.a<.75;P.filter(lay).forEach(drawP);if(cam.y<GAP*.98)drawFlag(viewer);P.filter(p=>!lay(p)&&(p.kind==='smoke'||p.kind==='dark')).forEach(drawP);P.filter(p=>!lay(p)&&p.kind!=='smoke'&&p.kind!=='dark').forEach(drawP);
  for(const h of shells){const k=h.t/h.d,a=Math.atan2(h.y1-h.y0-(Math.cos(k*Math.PI)*h.h*2.600),h.x1-h.x0),s=(1+h.z/70)*FS*1.05;X.fillStyle='rgba(2,8,11,.45)';X.beginPath();X.ellipse(h.x+h.z*.25,h.y+h.z*.35,9*s,4*s,a,0,7);X.fill();X.save();X.translate(h.x,h.y-h.z);X.rotate(a);X.scale(s,s);X.fillStyle='#ff8a2a';poly(X,[[-10,-4],[-26,0],[-10,4]]);X.fill();X.fillStyle='#1d2529';X.beginPath();X.moveTo(-11,-5);X.lineTo(4,-5);X.quadraticCurveTo(13,-3,16,0);X.quadraticCurveTo(13,3,4,5);X.lineTo(-11,5);X.fill();X.fillStyle='#8c999a';X.fillRect(-10,-4,14,3);X.fillStyle='#d99a34';X.fillRect(-9,-5,3,10);X.restore()}
  X.restore();
  if(phase!=='start'&&over===null){const a=1-clamp(cam.y/(GAP*.35),0,1);if(a>0){X.globalAlpha=a;strip(1-viewer,false);strip(viewer,true);X.globalAlpha=1}}
  if(flash>.02&&!calm){X.fillStyle=`rgba(255,214,150,${flash*.34})`;X.fillRect(0,0,W,H)}drawClouds()}

/* ---------- input: press to aim, slide, let go to fire ---------- */
let down=false,drag=null;
const at=e=>{const b=cv.getBoundingClientRect();return[e.clientX-b.left,e.clientY-b.top+GAP]};
function grab(e){const[x,y]=at(e),f=G.fleet[viewer];let s=null,bd=c*.85;for(const q of f)for(const v of q.cells){const[a,b]=cellXY(true,v),d=Math.hypot(a-x,b-y);if(d<bd){bd=d;s=q;drag={k:q.cells.indexOf(v)}}}if(!s)return;cv.setPointerCapture(e.pointerId);const[mx,my]=mid(s);drag={...drag,s,x,y,ox:mx-x,oy:my-y,moved:false,spot:null}}
function pull(e){const[x,y]=at(e),h=drag;if(!h.moved&&Math.hypot(x-h.x,y-h.y)<8)return;if(!h.moved)snd.lift();h.moved=true;const s=h.s,n=s.cells.length,X0=x+h.ox,Y0=y+h.oy-(e.pointerType==='touch'?c*.5:0);s.lift={x:X0,y:Y0};const C=(X0-bx)/c-(s.ac?n/2:.5),R=(Y0-oy)/c-(s.ac?.5:n/2);h.spot=nearest(G.fleet[viewer],s,R,C,s.ac,1.6)}
function settle(s,R,C,ac,from,turn){s.cells=line(R,C,s.cells.length,ac);s.ac=ac;const[x,y]=mid(s);s.dx=from[0]-x;s.dy=from[1]-y;s.da=turn||0;impacts.unshift({x,y,t:0,k:.4});impacts.length=Math.min(6,impacts.length);turn?snd.turn():snd.place();buzz(15);G.set=true;if(phase==='place')ui()}
function drop(cancel){const h=drag;drag=null;if(!h)return;const s=h.s;if(h.moved){const from=[s.lift.x,s.lift.y];s.lift=null;if(h.spot&&!cancel)settle(s,h.spot[0],h.spot[1],s.ac,from);else{const[x,y]=mid(s);s.dx=from[0]-x;s.dy=from[1]-y;snd.refuse()}return}
  if(cancel)return;const v=s.cells[h.k],R=v/N|0,C=v%N,ac=!s.ac,from=mid(s),g=nearest(G.fleet[viewer],s,ac?R:R-h.k,ac?C-h.k:C,ac,3.2);if(g)settle(s,g[0],g[1],ac,from,ac?Math.PI/2:-Math.PI/2);else{s.hop=1;snd.refuse()}}
function pick(e){const was=aim;const b=cv.getBoundingClientRect(),x=e.clientX-b.left,y=e.clientY-b.top,i=Math.floor((x-bx)/c),j=Math.floor((y-ey)/c);aim=i>=0&&i<N&&j>=0&&j<N?j*N+i:null;if(aim!==null&&aim!==was)snd.tick();track()}
function track(){if(aim===null)return;const[x,y]=cellXY(false,aim),[a,b]=turretXY();turret.aim=Math.atan2(y-b,x-a)}
function shoot(){if(phase!=='aim'||own||aim===null||G.shots[G.turn].has(aim))return;const v=aim;aim=null;fireSalvo(v,false)}
cv.addEventListener('pointerdown',e=>{if(placing()&&!cl){if(!drag)grab(e);return}if(phase!=='aim'||own)return;down=true;cv.setPointerCapture(e.pointerId);pick(e)});
cv.addEventListener('pointermove',e=>{if(drag){pull(e);return}if(down||(e.pointerType==='mouse'&&phase==='aim'&&!own))pick(e)});
cv.addEventListener('pointerup',e=>{if(drag){drop();return}if(!down)return;down=false;pick(e);shoot()});cv.addEventListener('pointercancel',()=>{drop(true);down=false;aim=null});
cv.addEventListener('keydown',e=>{const m={ArrowLeft:[-1,0],ArrowRight:[1,0],ArrowUp:[0,-1],ArrowDown:[0,1]}[e.key];if(phase!=='aim')return;if(m){e.preventDefault();const a=aim??27;aim=clamp((a/N|0)+m[1],0,7)*N+clamp(a%N+m[0],0,7);snd.tick();track();say(String.fromCharCode(65+aim%N)+((aim/N|0)+1)+(G.shots[G.turn].has(aim)?' already hit':''))}else if(e.key==='Enter'||e.key===' '){e.preventDefault();shoot()}});
const pk=$('peek');pk.addEventListener('pointerdown',e=>{if(phase!=='aim')return;pk.setPointerCapture(e.pointerId);own=true;aim=null;goto(true,320)});const unpeek=()=>{if(phase==='aim'&&own){own=false;goto(false,320)}};pk.addEventListener('pointerup',unpeek);pk.addEventListener('pointercancel',unpeek);
$('snd').onclick=()=>{soundOn=!soundOn;if(A)A.mute(!soundOn);$('snd').setAttribute('aria-pressed',soundOn);$('wav').style.display=soundOn?'':'none'};
function startScreen(){newGame('bot');phase='start';cl=null;$('pass').className='';own=true;cam.y=cam.from=cam.to=GAP;cam.t=1;ui();wiggle()}
$('home').onclick=startScreen;
addEventListener('resize',()=>{const o=own;layout();cam.from=cam.to=cam.y=o?GAP:0;cam.t=1});

/* ---------- boot + review states ---------- */
puffs();layout();startScreen();
if(STATE&&STATE!=='start'){own=false;cam.y=cam.from=cam.to=0;phase='aim';
  const f1=G.fleet[1],f0=G.fleet[0],shoot0=(p,v)=>G.shots[p].add(v),dead=(p,s)=>{s.cells.forEach(v=>shoot0(p,v));s.sink=9000},miss=(p,k)=>{let i=0;while(i<k){const v=rnd()*64|0;if(!shipAt(1-p,v)&&!G.shots[p].has(v)){shoot0(p,v);i++}}};
  if(STATE==='win'||STATE==='lose'){const p=STATE==='win'?0:1,f=p?f0:f1;f.forEach((s,i)=>i?dead(p,s):s.cells.slice(1).forEach(v=>shoot0(p,v)));miss(p,8);if(p){dead(0,f1[2]);miss(0,6);G.turn=1;own=true;cam.y=cam.from=cam.to=GAP;after(300,()=>{streak=2;fireSalvo(f0[0].cells[0],true)})}else{dead(1,f0[3]);streak=2;aim=f1[0].cells[0];track();after(300,()=>{aim=null;fireSalvo(f1[0].cells[0])})}}
  else{dead(0,f1[2]);miss(0,7);shoot0(0,f1[0].cells[1]);shoot0(0,f1[0].cells[2]);shoot0(1,f0[1].cells[0]);dead(1,f0[4]);miss(1,5);
    if(STATE==='play'){aim=f1[0].cells[0];track()}if(STATE==='hit'){streak=1;after(300,()=>fireSalvo(f1[0].cells[3]))}if(STATE==='miss')after(300,()=>{let v=0;while(shipAt(1,v)||G.shots[0].has(v))v++;fireSalvo(v)});if(STATE==='sunk'){shoot0(0,f1[0].cells[3]);streak=2;after(300,()=>fireSalvo(f1[0].cells[0]))}
    if(STATE==='enemy'){G.turn=1;own=true;cam.y=cam.from=cam.to=GAP;after(300,()=>fireSalvo(f0[1].cells[1],true))}if(STATE==='pass'){mode='two';cover(1)}if(STATE==='place'){mode='two';cover(0,'place',true)}}ui()}
if(FREEZE!==null){for(let t=0;t<FREEZE;t+=16)update(16);draw()}
else{let lt=performance.now();const loop=t=>{const dt=Math.min(40,t-lt);lt=t;if(dt>0)update(dt);draw();requestAnimationFrame(loop)};requestAnimationFrame(loop)}
