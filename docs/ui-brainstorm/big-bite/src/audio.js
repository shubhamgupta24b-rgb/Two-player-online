'use strict';
/* Every sound is built from noise and oscillators, so there are no audio files to load or license.
   makeAudio takes any audio context, which lets the sounds be rendered offline and measured. */
function makeAudio(ac){
  const R=(a,b)=>a+(b-a)*Math.random(),sr=ac.sampleRate,master=ac.createGain(),comp=ac.createDynamicsCompressor(),limit=ac.createWaveShaper();
  comp.threshold.value=-14;comp.ratio.value=5;comp.attack.value=.002;comp.release.value=.18;
  const curve=(k,top=1)=>Float32Array.from({length:1025},(_,i)=>Math.tanh((i/512-1)*k)/Math.tanh(k)*top);limit.curve=curve(1.15,.92);master.connect(comp).connect(limit).connect(ac.destination);
  const white=ac.createBuffer(1,sr*3,sr);{const d=white.getChannelData(0);for(let i=0;i<d.length;i++)d[i]=Math.random()*2-1}
  // a small soft room
  const room=ac.createConvolver(),ir=ac.createBuffer(2,sr*2.4|0,sr);for(let ch=0;ch<2;ch++){const d=ir.getChannelData(ch);let lp=0;for(let i=0;i<d.length;i++){const t=i/sr,k=.5*Math.exp(-t*7)+.05;lp+=k*((Math.random()*2-1)-lp);d[i]=lp*Math.exp(-t*2.1)*(1+(Math.abs(t-.19-ch*.03)<.012?3:0)+(Math.abs(t-.43+ch*.02)<.016?2:0))}}
  room.buffer=ir;const wet=ac.createGain();wet.gain.value=.8;room.connect(wet).connect(master);
  const dirty=ac.createWaveShaper();dirty.curve=curve(5);const dg=ac.createGain();dg.gain.value=.62;dirty.connect(dg).connect(master);const ds=ac.createGain();ds.gain.value=.3;dg.connect(ds).connect(room);
  const env=(g,t,v,dur,att)=>{g.gain.setValueAtTime(.0001,t);g.gain.linearRampToValueAtTime(v,t+att);g.gain.exponentialRampToValueAtTime(.0001,t+dur)};
  const out=(node,o)=>{let n=node;if(o.pan){const p=ac.createStereoPanner();p.pan.value=o.pan;node.connect(p);n=p}n.connect(o.dirt?dirty:master);if(o.rev){const s=ac.createGain();s.gain.value=o.rev;n.connect(s).connect(room)}};
  const hiss=(at,dur,f0,f1,vol,o={})=>{const t=ac.currentTime+at,s=ac.createBufferSource(),f=ac.createBiquadFilter(),g=ac.createGain();s.buffer=white;s.loop=true;f.type=o.type||'lowpass';f.Q.value=o.q||.7;f.frequency.setValueAtTime(f0,t);f.frequency.exponentialRampToValueAtTime(f1,t+dur*(o.bend||1));env(g,t,vol,dur,o.att||.003);s.connect(f).connect(g);out(g,o);s.start(t,R(0,2));s.stop(t+dur+.02)};
  const tone=(at,dur,f0,f1,vol,o={})=>{const t=ac.currentTime+at,s=ac.createOscillator(),g=ac.createGain();s.type=o.type||'sine';s.frequency.setValueAtTime(f0,t);s.frequency.exponentialRampToValueAtTime(f1,t+dur);let n=s;if(o.lp){const f=ac.createBiquadFilter();f.type='lowpass';f.frequency.value=o.lp;f.Q.value=o.q||.7;s.connect(f);n=f}if(o.wob){const l=ac.createOscillator(),lg=ac.createGain();l.frequency.value=o.wob[0];lg.gain.value=o.wob[1];l.connect(lg).connect(s.frequency);l.start(t);l.stop(t+dur)}env(g,t,vol,dur,o.att||.003);n.connect(g);out(g,o);s.start(t);s.stop(t+dur+.02)};
  const S={
    tick(){tone(0,.05,620,880,.22)},
    go(){tone(0,.1,330,440,.25,{type:'triangle'});tone(.09,.16,495,660,.25,{type:'triangle'})},
    // paper landing: a soft slap and a rising note, bigger takes ring longer and lower
    take(k=0){hiss(0,.09+k*.1,2600,500,.35+k*.3,{type:'bandpass'});const f=mix(560,330,k);tone(0,.13+k*.12,f,f*1.5,.3,{type:'triangle'});tone(.07,.16+k*.25,f*1.5,f*2,.22+k*.12,{type:'triangle',rev:.15});if(k>.4)tone(0,.3,140,55,.5*k)},
    out(k=1){tone(0,.32,300,60,.55*k,{type:'triangle'});hiss(0,.25,3800,300,.6*k);for(let i=0;i<7;i++)hiss(R(.05,.4),R(.02,.05),R(2000,5000),900,.16*k,{type:'bandpass',q:2,pan:R(-.5,.5)})},
    score(){tone(0,.12,523,523,.25,{type:'triangle'});tone(.12,.3,784,784,.28,{type:'triangle',rev:.2})},
    beep(){tone(0,.09,880,880,.2,{type:'triangle'})},
    victory(){[523,659,784,1047].forEach((f,i)=>tone(i*.11,i===3?.9:.2,f,f,.27,{type:'triangle',rev:.3}))},
    defeat(){[392,330,262].forEach((f,i)=>tone(i*.16,i===2?.7:.22,f,f*.98,.26,{type:'triangle',rev:.25}))}};
  return{S,mute:m=>master.gain.setTargetAtTime(m?0:1,ac.currentTime,.02)}}
