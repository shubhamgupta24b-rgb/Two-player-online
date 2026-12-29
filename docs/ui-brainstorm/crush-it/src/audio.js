'use strict';
/* Every sound is built from noise and oscillators, so there are no audio files to load or license.
   makeAudio takes any audio context, which lets the sounds be rendered offline and measured. */
function makeAudio(ac){
  const R=(a,b)=>a+(b-a)*Math.random(),sr=ac.sampleRate,master=ac.createGain(),comp=ac.createDynamicsCompressor(),limit=ac.createWaveShaper();
  comp.threshold.value=-14;comp.ratio.value=5;comp.attack.value=.002;comp.release.value=.18;
  const curve=(k,top=1)=>Float32Array.from({length:1025},(_,i)=>Math.tanh((i/512-1)*k)/Math.tanh(k)*top);limit.curve=curve(1.15,.92);master.connect(comp).connect(limit).connect(ac.destination);
  const white=ac.createBuffer(1,sr*3,sr);{const d=white.getChannelData(0);for(let i=0;i<d.length;i++)d[i]=Math.random()*2-1}
  // press hall echo: a dark tail with two slaps off the far walls
  const room=ac.createConvolver(),ir=ac.createBuffer(2,sr*2.4|0,sr);for(let ch=0;ch<2;ch++){const d=ir.getChannelData(ch);let lp=0;for(let i=0;i<d.length;i++){const t=i/sr,k=.5*Math.exp(-t*7)+.05;lp+=k*((Math.random()*2-1)-lp);d[i]=lp*Math.exp(-t*2.1)*(1+(Math.abs(t-.19-ch*.03)<.012?3:0)+(Math.abs(t-.43+ch*.02)<.016?2:0))}}
  room.buffer=ir;const wet=ac.createGain();wet.gain.value=.8;room.connect(wet).connect(master);
  const dirty=ac.createWaveShaper();dirty.curve=curve(5);const dg=ac.createGain();dg.gain.value=.62;dirty.connect(dg).connect(master);const ds=ac.createGain();ds.gain.value=.3;dg.connect(ds).connect(room);
  const env=(g,t,v,dur,att)=>{g.gain.setValueAtTime(.0001,t);g.gain.linearRampToValueAtTime(v,t+att);g.gain.exponentialRampToValueAtTime(.0001,t+dur)};
  const out=(node,o)=>{let n=node;if(o.pan){const p=ac.createStereoPanner();p.pan.value=o.pan;node.connect(p);n=p}n.connect(o.dirt?dirty:master);if(o.rev){const s=ac.createGain();s.gain.value=o.rev;n.connect(s).connect(room)}};
  const hiss=(at,dur,f0,f1,vol,o={})=>{const t=ac.currentTime+at,s=ac.createBufferSource(),f=ac.createBiquadFilter(),g=ac.createGain();s.buffer=white;s.loop=true;f.type=o.type||'lowpass';f.Q.value=o.q||.7;f.frequency.setValueAtTime(f0,t);f.frequency.exponentialRampToValueAtTime(f1,t+dur*(o.bend||1));env(g,t,vol,dur,o.att||.003);s.connect(f).connect(g);out(g,o);s.start(t,R(0,2));s.stop(t+dur+.02)};
  const tone=(at,dur,f0,f1,vol,o={})=>{const t=ac.currentTime+at,s=ac.createOscillator(),g=ac.createGain();s.type=o.type||'sine';s.frequency.setValueAtTime(f0,t);s.frequency.exponentialRampToValueAtTime(f1,t+dur);let n=s;if(o.lp){const f=ac.createBiquadFilter();f.type='lowpass';f.frequency.value=o.lp;f.Q.value=o.q||.7;s.connect(f);n=f}if(o.wob){const l=ac.createOscillator(),lg=ac.createGain();l.frequency.value=o.wob[0];lg.gain.value=o.wob[1];l.connect(lg).connect(s.frequency);l.start(t);l.stop(t+dur)}env(g,t,vol,dur,o.att||.003);n.connect(g);out(g,o);s.start(t);s.stop(t+dur+.02)};
  const clang=(at,base,vol,dur)=>[1,1.63,2.41,3.77,5.2].forEach((m,i)=>tone(at,dur/(1+i*.45),base*m*R(.98,1.02),base*m*.985,vol/(1+i*.6),{rev:.35}));
  const blast=(at,k)=>{hiss(at,.05,9000,2500,.7*k,{type:'highpass'});hiss(at,.7*k+.2,2600,90,.95*k,{dirt:1});hiss(at+.02,1.7*k,700,55,.6*k,{rev:.5});tone(at,.9*k,120,27,.95*k);tone(at,.28,240,70,.5*k,{type:'triangle',dirt:1})};
  const S={
    tick(){tone(0,.035,1900,1300,.28,{type:'square',lp:3200})},
    // one stroke of the press: a short thud, then what it landed on; p is how crushed that already is
    soft(p,pan){const o={pan};tone(0,.17,R(190,230),52,1.5,o);tone(0,.09,R(420,520),150,.7,{type:'triangle',pan});hiss(0,.15+p*.06,R(1300,1900),300,2.2,{type:'bandpass',q:1.1,pan});hiss(.02,.1,R(2600,3600),900,.7,{type:'bandpass',q:2,pan})},
    hard(p,pan){tone(0,.17,190,52,1.4,{pan});hiss(0,.1,R(3800,5200),1300,1.8,{type:'bandpass',q:1.5,pan});clang(0,R(250,310)-p*70,.5,.34);for(let i=0;i<3;i++)hiss(R(.01,.09),.035,R(2500,6000),1500,.6,{type:'bandpass',q:3,pan})},
    // it gives way
    burst(hard,pan){tone(0,.34,240,40,1.7,{pan});hiss(0,.24,2400,240,1.7,{pan});hiss(.03,.38,900,2800,1,{type:'bandpass',pan});if(hard){clang(0,170,.55,.7);hiss(0,.16,6000,1500,.9,{type:'highpass',pan})}else for(let i=0;i<6;i++)tone(R(.05,.26),.07,R(300,700),R(700,1300),.25,{pan})},
    gold(){blast(0,.7);for(let i=0;i<16;i++)tone(R(.05,.9),R(.12,.3),R(2300,4200),R(2200,4100),.06,{type:'triangle',rev:.3})},
    lamp(){tone(0,.2,392,392,.8,{type:'square',lp:2200});tone(0,.14,120,60,.9)},
    go(){for(const f of[392,494])tone(0,.5,f,f,.14,{type:'sawtooth',lp:2200,att:.01,rev:.2});blast(0,.35)},
    // the beam gives way
    strain(){tone(0,.6,70,140,.3,{type:'sawtooth',lp:700,q:6,wob:[21,16],att:.1});hiss(0,.6,300,2400,.3,{type:'bandpass',q:2,att:.4})},
    slam(){blast(0,1.15);clang(0,62,.4,2);clang(.03,96,.25,1.4);tone(0,.7,95,24,.95);for(let i=0;i<12;i++)hiss(R(.08,.9),R(.03,.09),R(900,3200),500,R(.08,.2),{type:'bandpass',q:2,pan:R(-.8,.8)})},
    win(){[[0,196],[.13,247],[.26,294],[.39,392]].forEach(([a,f])=>{tone(a,a>.3?1.2:.2,f,f,.17,{type:'sawtooth',lp:2400,rev:.35});tone(a,a>.3?1.2:.2,f*1.006,f*1.006,.12,{type:'sawtooth',lp:2000})})}};
  return{S,mute:m=>master.gain.setTargetAtTime(m?0:1,ac.currentTime,.02)}}
