'use strict';
/* Every sound is built from noise and oscillators, so there are no audio files to load or license.
   makeAudio takes any audio context, which lets the sounds be rendered offline and measured. */
function makeAudio(ac){
  const R=(a,b)=>a+(b-a)*Math.random(),sr=ac.sampleRate,master=ac.createGain(),comp=ac.createDynamicsCompressor(),limit=ac.createWaveShaper();
  comp.threshold.value=-14;comp.ratio.value=5;comp.attack.value=.002;comp.release.value=.18;
  const curve=(k,top=1)=>Float32Array.from({length:1025},(_,i)=>Math.tanh((i/512-1)*k)/Math.tanh(k)*top);limit.curve=curve(1.15,.92);master.connect(comp).connect(limit).connect(ac.destination);
  const white=ac.createBuffer(1,sr*3,sr);{const d=white.getChannelData(0);for(let i=0;i<d.length;i++)d[i]=Math.random()*2-1}
  // open-sea echo: a dark tail with two slaps off the water
  const room=ac.createConvolver(),ir=ac.createBuffer(2,sr*2.4|0,sr);for(let ch=0;ch<2;ch++){const d=ir.getChannelData(ch);let lp=0;for(let i=0;i<d.length;i++){const t=i/sr,k=.5*Math.exp(-t*7)+.05;lp+=k*((Math.random()*2-1)-lp);d[i]=lp*Math.exp(-t*2.1)*(1+(Math.abs(t-.19-ch*.03)<.012?3:0)+(Math.abs(t-.43+ch*.02)<.016?2:0))}}
  room.buffer=ir;const wet=ac.createGain();wet.gain.value=.8;room.connect(wet).connect(master);
  const dirty=ac.createWaveShaper();dirty.curve=curve(5);const dg=ac.createGain();dg.gain.value=.62;dirty.connect(dg).connect(master);const ds=ac.createGain();ds.gain.value=.3;dg.connect(ds).connect(room);
  const env=(g,t,v,dur,att)=>{g.gain.setValueAtTime(.0001,t);g.gain.linearRampToValueAtTime(v,t+att);g.gain.exponentialRampToValueAtTime(.0001,t+dur)};
  const out=(node,o)=>{let n=node;if(o.pan){const p=ac.createStereoPanner();p.pan.value=o.pan;node.connect(p);n=p}n.connect(o.dirt?dirty:master);if(o.rev){const s=ac.createGain();s.gain.value=o.rev;n.connect(s).connect(room)}};
  const hiss=(at,dur,f0,f1,vol,o={})=>{const t=ac.currentTime+at,s=ac.createBufferSource(),f=ac.createBiquadFilter(),g=ac.createGain();s.buffer=white;s.loop=true;f.type=o.type||'lowpass';f.Q.value=o.q||.7;f.frequency.setValueAtTime(f0,t);f.frequency.exponentialRampToValueAtTime(f1,t+dur*(o.bend||1));env(g,t,vol,dur,o.att||.003);s.connect(f).connect(g);out(g,o);s.start(t,R(0,2));s.stop(t+dur+.02)};
  const tone=(at,dur,f0,f1,vol,o={})=>{const t=ac.currentTime+at,s=ac.createOscillator(),g=ac.createGain();s.type=o.type||'sine';s.frequency.setValueAtTime(f0,t);s.frequency.exponentialRampToValueAtTime(f1,t+dur);let n=s;if(o.lp){const f=ac.createBiquadFilter();f.type='lowpass';f.frequency.value=o.lp;f.Q.value=o.q||.7;s.connect(f);n=f}if(o.wob){const l=ac.createOscillator(),lg=ac.createGain();l.frequency.value=o.wob[0];lg.gain.value=o.wob[1];l.connect(lg).connect(s.frequency);l.start(t);l.stop(t+dur)}env(g,t,vol,dur,o.att||.003);n.connect(g);out(g,o);s.start(t);s.stop(t+dur+.02)};
  const clang=(at,base,vol,dur)=>[1,1.63,2.41,3.77,5.2].forEach((m,i)=>tone(at,dur/(1+i*.45),base*m*R(.98,1.02),base*m*.985,vol/(1+i*.6),{rev:.35}));
  const horn=(at,dur,f,vol)=>{for(const[m,d]of[[1,0],[1.005,.7],[1.5,.6],[2.01,.35]])tone(at,dur,f*m*.985,f*m,vol*(d||1),{type:'sawtooth',lp:1250,att:.09,rev:.5,wob:[5.5,f*.006]})};
  const blast=(at,k)=>{hiss(at,.05,9000,2500,.7*k,{type:'highpass'});hiss(at,.7*k+.2,2600,90,.95*k,{dirt:1});hiss(at+.02,1.7*k,700,55,.6*k,{rev:.5});tone(at,.9*k,120,27,.95*k);tone(at,.28,240,70,.5*k,{type:'triangle',dirt:1})};
  const S={
    tick(){tone(0,.035,1900,1300,.28,{type:'square',lp:3200})},
    lift(){hiss(0,.28,500,1500,.4,{type:'bandpass',q:1,att:.06});tone(0,.09,170,240,.3,{type:'triangle'})},
    place(){tone(0,.14,150,62,.8);clang(0,310,.2,.4);hiss(.02,.55,2400,500,.5,{type:'bandpass',q:.8,att:.04})},
    turn(){tone(0,.3,130,190,.24,{type:'sawtooth',lp:900,q:6,wob:[23,16]});hiss(.05,.45,700,1900,.36,{type:'bandpass',att:.1})},
    refuse(){tone(0,.09,210,180,.2,{type:'square',lp:900});tone(.11,.12,180,144,.2,{type:'square',lp:900})},
    deal(){for(let i=0;i<5;i++){tone(i*.07,.1,R(130,190),70,.32);hiss(i*.07,.3,R(1400,2400),500,.12,{type:'bandpass',att:.03})}},
    gun(streak=0,far=0){const k=far?.42:.8+Math.min(2,streak)*.12;if(!far){hiss(0,.035,12000,4000,.9,{type:'highpass'});clang(.03,R(95,110),.16,.5)}blast(0,k);hiss(.05,far?1.6:2.1,420,50,.45*k,{rev:.9,att:.02})},
    shell(dur,far=0){const t=far?1:.45;tone(0,dur,far?1750:1250,far?430:760,.085*t*2,{att:dur*(far?.75:.05),wob:[17,14],rev:.2});hiss(0,dur,far?2600:1700,far?700:2600,.16*t,{type:'bandpass',q:4,att:dur*(far?.8:.1)})},
    splash(){tone(0,.3,150,45,.7);hiss(0,.16,900,200,.5);hiss(.03,1.15,900,4200,.75,{type:'bandpass',q:.6,att:.07,rev:.25});hiss(.35,1,5200,1500,.28,{type:'bandpass',att:.15});for(let i=0;i<9;i++)tone(R(.35,1.05),.05,R(700,1500),R(1600,2600),R(.02,.05))},
    hit(k=1){blast(0,k);clang(.02,R(180,240),.2*k,1.1);for(let i=0;i<13;i++)hiss(R(.18,1.15),R(.02,.06),R(1500,5000),900,R(.05,.18)*k,{type:'bandpass',q:3,pan:R(-.7,.7)})},
    sink(){for(const[a,d,f0,f1,v]of[[.1,1.5,96,58,.34],[.9,1.7,73,39,.36],[1.7,1.1,122,64,.2]])tone(a,d,f0,f1,v,{type:'sawtooth',lp:520,q:9,att:.25,rev:.7,wob:[R(3,6),f0*.09]});clang(.35,88,.2,1.8);clang(1.15,66,.18,2);hiss(.4,2.4,1000,120,.3,{att:.4,rev:.3});for(let i=0;i<26;i++){const f=R(170,520);tone(R(.9,3.1),R(.05,.12),f,f*R(1.5,2.2),R(.04,.12))}},
    clouds(){hiss(0,.8,260,2600,.42,{att:.3,dirt:1});hiss(.12,1.5,1900,110,.4,{att:.16,rev:.4});hiss(.05,.9,500,1400,.4,{type:'bandpass',q:.7,att:.25});tone(.1,1,86,32,.42,{att:.08})},
    clear(){hiss(0,.85,350,3200,.32,{type:'bandpass',q:.6,att:.35,rev:.2});tone(0,.5,60,95,.1,{att:.2})},
    ready(){horn(0,1,98,.17);tone(0,.2,90,42,.6)},
    victory(){horn(0,.75,110,.2);horn(.85,2.4,110,.24);horn(.85,2.4,146.8,.12)},
    defeat(){horn(0,1.5,82,.2);horn(1.3,2.8,61.7,.26);hiss(0,3.8,420,120,.25,{att:1.2,rev:.3});clang(.9,58,.2,2.6)},
    crackle(){hiss(0,R(.008,.03),R(1800,5200),1000,R(.03,.09),{type:'bandpass',q:2,pan:R(-.5,.5)})}};
  // the sea itself: two slow swells that never quite line up
  let bed;const sea=()=>{if(bed)return;bed=[];for(const[f,v,rate]of[[420,.075,.11],[1500,.02,.17]]){const s=ac.createBufferSource(),l=ac.createBiquadFilter(),g=ac.createGain(),o=ac.createOscillator(),og=ac.createGain();s.buffer=white;s.loop=true;l.type='lowpass';l.frequency.value=f;g.gain.value=v;o.frequency.value=rate;og.gain.value=v*.6;o.connect(og).connect(g.gain);s.connect(l).connect(g).connect(master);s.start();o.start();bed.push(s,o)}};
  return{S,sea,mute:m=>master.gain.setTargetAtTime(m?0:1,ac.currentTime,.02)}}
