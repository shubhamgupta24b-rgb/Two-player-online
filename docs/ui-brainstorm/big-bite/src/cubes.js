/* Block Party: every player is the same solid cube, told apart by colour alone. Same shape of data as food.js. */
const SKINS=(()=>{
  const hex=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16)),mix=(h,to,k)=>{const a=hex(h),b=hex(to);return'#'+a.map((v,i)=>Math.round(v+(b[i]-v)*k).toString(16).padStart(2,'0')).join('')};
  const poly=(x,c,p)=>{x.fillStyle=c;x.beginPath();p.forEach(([a,b])=>x.lineTo(a,b));x.closePath();x.fill()};
  // corners of a cube seen from above, front edge towards the viewer
  const T=[0,-45],L=[-41,-24],R=[41,-24],C=[0,-3],l=[-41,21],r=[41,21],B=[0,43];
  return[['Red','#f4483f'],['Blue','#2f86ff'],['Yellow','#ffc91f'],['Orange','#ff8426'],['Green','#3fc25a'],['Teal','#19c3bd'],['Pink','#ff7ab8'],['Purple','#9259f2'],['White','#dfe7f0'],['Lime','#b2dd2c'],['Brown','#a56a45'],['Black','#48505c']].map(([name,c])=>{
    const dark=mix(c,'#1a1030',.72),lite=mix(c,'#ffffff',.42),mid=mix(c,'#6a1038',.06),deep=mix(c,'#6a1038',.3);
    return{name,land:c,side:mix(c,'#5a1038',.4),rim:lite,trail:mix(c,'#ffffff',.45),juice:[c,lite,deep],
      // big faint floor tiles, so the land still reads as moving under you
      tile(x){x.fillStyle=mix(c,'#ffffff',.09);x.fillRect(0,0,64,64);x.fillRect(128,0,64,64);x.fillRect(64,64,64,64);x.fillRect(192,64,64,64);x.fillRect(0,128,64,64);x.fillRect(128,128,64,64);x.fillRect(64,192,64,64);x.fillRect(192,192,64,64)},
      draw(x){x.save();x.lineJoin='round';x.strokeStyle=x.fillStyle=dark;x.lineWidth=11;x.beginPath();[T,R,r,B,l,L].forEach(([a,b])=>x.lineTo(a*.95,b*.95));x.closePath();x.stroke();x.fill();x.scale(.95,.95);
        poly(x,mid,[L,C,B,l]);poly(x,deep,[C,R,r,B]);poly(x,lite,[T,R,C,L]);
        // a crisp highlight along the two near edges of the lid, and a glint on the left face
        x.strokeStyle='#ffffff';x.globalAlpha=.85;x.lineWidth=3.4;x.lineCap='round';x.beginPath();x.moveTo(-36,-23.500);x.lineTo(0,-5);x.lineTo(36,-23.500);x.stroke();x.globalAlpha=.3;poly(x,'#ffffff',[[-35,-13],[-25,-8],[-25,18],[-35,13]]);x.restore()}}})})();
