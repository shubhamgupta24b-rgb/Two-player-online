const SKINS = (() => {
  const path = d => typeof d === 'string' ? new Path2D(d) : d;
  function fill(x, color, d) {
    x.fillStyle = color;
    x.fill(path(d), 'evenodd');
  }
  function stroke(x, color, width, d) {
    x.lineJoin = x.lineCap = 'round';
    x.strokeStyle = color;
    x.lineWidth = width;
    x.stroke(path(d));
  }
  function oval(x, color, a, b, w, h = w, angle = 0) {
    const p = new Path2D();
    p.ellipse(a, b, w, h, angle, 0, Math.PI * 2);
    fill(x, color, p);
  }
  function at(x, a, b, angle, scale, draw) {
    x.save();
    x.translate(a, b);
    x.rotate(angle);
    x.scale(scale, scale);
    draw();
    x.restore();
  }
  // Paint the bevels inside the silhouette, then ink the entire edge in one pass.
  function layer(x, d, color, ink, detail, width = 5) {
    const p = path(d);
    fill(x, color, p);
    x.save();
    x.clip(p, 'evenodd');
    detail();
    x.restore();
    stroke(x, ink, width, p);
  }
  const pose = (angle, draw, dx = 0, dy = 0, size = 1) => x => at(x, dx, dy, angle, size, () => draw(x));

  // Best-candidate sampling on a torus keeps the spacing even across tile edges.
  function scatter(seed, count, mark) {
    const random = () => ((seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 4294967296);
    const points = [];
    for (let i = 0; i < count; i++) {
      let best = -1, a, b;
      for (let n = 0; n < 30; n++) {
        const u = random() * 256, v = random() * 256;
        let nearest = Infinity;
        for (const [px, py] of points) {
          const dx = 128 - Math.abs(Math.abs(px - u) - 128);
          const dy = 128 - Math.abs(Math.abs(py - v) - 128);
          nearest = Math.min(nearest, dx * dx + dy * dy);
        }
        if (nearest > best) { best = nearest; a = u; b = v; }
      }
      // Reserve the most widely spaced points for the largest marks.
      points.push([a, b, random() * Math.PI * 2, .8 + random() * .4, (i + random()) / count]);
    }
    return x => {
      x.save();
      const bounds = new Path2D();
      bounds.rect(0, 0, 256, 256);
      x.clip(bounds);
      for (const [a, b, angle, scale, variant] of points) {
        for (let u = a - 256; u < 280; u += 256) {
          for (let v = b - 256; v < 280; v += 256) {
            if (u > -24 && v > -24) at(x, u, v, angle, scale, () => mark(x, variant));
          }
        }
      }
      x.restore();
    };
  }
  const seed = 'M0-6C2-5 3.6-.3 3.6 2A3.6 3.6 0 0 1-3.6 2C-3.6-.3-2-5 0-6Z';
  const sprinkles = ['#fffcc4', '#ff579a', '#75ffdb', '#ffe03b', '#ffffff'];
  function sprinkle(x, color) {
    stroke(x, '#285cba', 4.6, 'M-3.6 1.4H3.6');
    stroke(x, color, 4.4, 'M-3.6 0H3.6');
  }
  function pepperoni(x) {
    oval(x, '#d52f24', 0, 1, 10, 9);
    oval(x, '#ff5335', 0, -1, 9.6, 8.4);
    oval(x, '#ff9c59', -3, -4, 2.6, 1.7, -.5);
    oval(x, '#c52220', 3, 2, 1.7);
  }
  function sesame(x) {
    oval(x, '#c46018', 0, 1.4, 6.6, 3.1);
    oval(x, '#ffefab', 0, 0, 6.6, 3.1);
  }

  return [
    {
      name: 'Watermelon', land: '#f05268', side: '#209a43', rim: '#e5ffd7', trail: '#ff99a9',
      juice: ['#ff3657', '#54dc43', '#26172a'],
      tile: scatter(749, 51, x => fill(x, '#231e27', seed)),
      draw: pose(.18, x => {
        const ink = '#291324';
        layer(x, 'M-7-40Q-2-49 6-41L42 10Q47 17 43 26C35 44-19 52-41 27Q-46 20-42 12Z', '#078540', ink, () => {
          fill(x, '#2ada47', 'M-45 6H47C40 39-31 51-45 17Z');
          fill(x, '#a5f63e', 'M-46 2H54C35 30-21 45-46 16Z');
          fill(x, '#fff8c3', 'M-48-48H48V8C32 28-22 36-47 12Z');
          fill(x, '#ff244a', 'M-47-49H51V2C33 21-15 30-44 7Z');
          fill(x, '#ff5962', 'M-47-48H6L29 9Q-7 24-44 5Z');
          fill(x, '#bd123d', 'M-4-44L7-43L46 1Q40 7 33 10Z');
          stroke(x, '#ffafb0', 5, 'M-32 2L-8-35');
          stroke(x, '#fffcdf', 4, 'M-21-14L-13-27');
          stroke(x, '#0b622f', 2.8, 'M-43 16C-23 38 32 30 44 10');
          for (const [a,b,r] of [[-4,-17,.06],[-19,-1,.5],[-1,6,.08],[16,-3,-.48]]) {
            at(x,a,b,r,1,() => fill(x,ink,seed));
          }
        });
      }, 3, 0)
    },
    {
      name: 'Donut', land: '#438af5', side: '#b56526', rim: '#ffdd93', trail: '#8fcbff',
      juice: ['#3974ff', '#ff669b', '#ffc250'],
      tile: scatter(13, 63, (x, v) => sprinkle(x, sprinkles[Math.floor(v * 35) % 5])),
      draw: pose(-.21, x => {
        const ink = '#231939';
        const hole = 'M-13 0C-13-12 13-12 13 0C13 12-13 12-13 0Z';
        layer(x, 'M-44-4C-44-50 43-51 44-5L44 6C44 56-44 55-44 6Z' + hole, '#be5428', ink, () => {
          fill(x, '#ffac39', 'M-46-19H50V3C45 43-41 46-46 8Z');
          fill(x, '#ffe590', 'M-47 6Q-26 34-1 28Q-39 27-49-7Z');
          const icing = 'M-45-5C-45-53 45-52 45-5Q43 9 35 11C29 13 34 22 24 22C14 22 17 14 9 18C2 22 4 29-7 29C-18 29-14 17-25 16Q-45 15-45-5Z';
          layer(x, icing, '#2548cb', '#382176', () => {
            fill(x, '#3788ff', 'M-45-3C-45-49 42-53 42-5C42 3 32 3 29 11C25 18 22 8 13 10C0 11-3 30-10 17Q-15 10-25 10Q-41 10-45-3Z');
            fill(x, '#71d7ff', 'M-45-7C-39-43 22-50 36-18Q3-42-24-13Q-35 0-45-7Z');
            oval(x, '#1c43b7', 0, -4, 17, 14);
            oval(x, '#a24329', 0, -1, 14, 10);
            stroke(x, '#edffff', 4, 'M-35-14Q-31-21-23-25');
            for (const [a,b,r,i] of [[-25,-4,.5,3],[-15,-20,1,1],[0,-28,-.4,4],[18,-22,.6,3],[29,-9,-1,1],[22,4,.4,2],[-5,15,-.3,1],[-31,6,-.45,4]]) {
              at(x,a,b,r,.88,() => sprinkle(x,sprinkles[i]));
            }
          }, 2.6);
          stroke(x, '#f79734', 3.5, 'M-9-9Q-1-13 6-10');
        });
      })
    },
    {
      name: 'Pizza', land: '#ffce39', side: '#d96621', rim: '#fff196', trail: '#ffe987',
      juice: ['#ffe53b', '#ef4527', '#e38b22'],
      tile: scatter(44, 34, (x, v) => {
        if (v < .55) at(x,0,0,0,.89,() => pepperoni(x));
        else if (v < .8) fill(x, '#67a538', 'M-7 4Q-6-6 7-4Q6 5-7 4Z');
        else oval(x, '#ffeb88', 0, 0, 6, 3);
      }),
      draw: pose(.29, x => {
        const ink = '#441525';
        layer(x, 'M-40-21Q-2-44 39-22L6 41Q2 49-5 43L-18 22V27C-18 34-27 34-27 26V9Z', '#da5a19', ink, () => {
          fill(x,'#f43628','M-43-25H45L0 38Z');
          fill(x,'#ffaf15','M-40-17Q0-30 40-17L1 42L-31 35Z');
          fill(x,'#ffe33b','M-40-14Q1-37 37-15L-1 35Q-5 39-8 28Q-16 12-21 26Q-22 29-25 26L-27 10Z');
          stroke(x,'#fff6af',4,'M-32-12L-23 4M-9 24L-6 29');
          for (const [a,b,r] of [[-16,-7,.93],[13,-6,1],[0,15,.8]]) at(x,a,b,0,r,() => pepperoni(x));
          fill(x,'#429631','M-8 3Q-7-5 3-3Q1 5-8 3ZM10 7Q16 2 17 7Q16 13 10 7Z');
        });
        layer(x,'M-43-26C-38-41 26-46 40-30C49-21 40-10 31-14Q1-26-32-11Q-46-9-43-26Z','#c95315',ink,() => {
          fill(x,'#ffa42c','M-45-23Q-25-52 40-35Q44-19 31-20Q5-31-30-17Q-43-12-45-23Z');
          stroke(x,'#ffe483',5,'M-35-24Q-27-30-9-31');
          oval(x,'#ffe483',1,-32,3,2);
        });
      }, -5, 0)
    },
    {
      name: 'Burger', land: '#ee913f', side: '#78361f', rim: '#acdf37', trail: '#ffc273',
      juice: ['#ffa135','#7b371f','#a1e332'],
      tile: scatter(486, 50, x => sesame(x)),
      draw: pose(-.13, x => {
        const ink = '#401524';
        layer(x,'M-38 15H38V25C37 46-37 46-38 24Z','#ca4b16',ink,() => {
          fill(x,'#ff9b23','M-40 14H35Q27 44-40 26Z');
          stroke(x,'#ffcd58',4,'M-32 24Q-28 29-13 30');
        });
        layer(x,'M-40 8Q-37-3-25 0H28Q44-1 41 13C40 29-40 29-40 13Z','#602020',ink,() => {
          fill(x,'#a04125','M-42 5H36C28 20-37 21-42 11Z');
          stroke(x,'#d36a38',3,'M-31 11L-23 13M15 14L23 13');
        },4);
        layer(x,'M-41 3L-24-8H35L42 6L19 18Q15 20 12 17L0 10L-26 14Z','#ffb00d',ink,() => {
          fill(x,'#ffed34','M-43 3L42-4L17 15L-4 7L-26 11Z');
        },3);
        layer(x,'M-39-8Q-52 4-39 7C-31 10-29 1-20 6Q-10 14-2 6Q4 0 13 6Q20 11 29 5Q31 3 38 5Q51 4 39-10L21-15L-34-14Z','#41a829',ink,() => {
          stroke(x,'#aff329',7,'M-43 1Q-38-3-30-3T-14 3Q-6-4 4-4T20 2L40-5');
        },3.5);
        layer(x,'M-40-11C-39-49 37-50 40-12Q42 1 0 0Q-42 2-40-11Z','#cd4b15',ink,() => {
          fill(x,'#ff9821','M-41-10C-36-45 27-46 35-16Q38-8 25-7Q-36 0-41-10Z');
          fill(x,'#ffc751','M-42-12Q-21-53 26-30Q-10-30-20-16Q-37-4-42-12Z');
          stroke(x,'#fff0aa',4,'M-32-18Q-30-23-22-26');
          for (const [a,b,r] of [[-19,-14,.4],[-8,-26,-.4],[0,-12,-.7],[11,-24,.6],[23,-15,-.5]]) at(x,a,b,r,.72,() => sesame(x));
        },4.5);
      })
    },
    {
      name: 'Avocado', land: '#a5dc49', side: '#237338', rim: '#eff784', trail: '#d7f67b',
      juice: ['#a5dc49', '#457632', '#aa4a20'],
      tile: scatter(157, 41, (x,v) => {
        if (v < .26) {
          oval(x, '#dff471', 0, 0, 13, 11);
          oval(x, '#945124', 0, 0, 9, 8);
          oval(x, '#cf792d', -1, -1.5, 7.5, 6);
          oval(x, '#ffe59c', -3, -3, 3, 1.7, -.4);
        } else {
          oval(x, '#77bd38', 0, 0, 5, 3.5);
          oval(x, '#e1f578', 5, 6, 3.5, 2);
        }
      }),
      draw: pose(.35, x => {
        const ink = '#143320';
        const skin = 'M-23-24C-17-52 16-51 23-25C29-3 39 1 37 18C34 56-35 52-37 17C-38 1-29-4-23-24Z';
        layer(x,skin,'#128139',ink,() => {
          fill(x,'#48c829','M-39-46H33L32 17C27 47-37 44-39 9Z');
          const flesh = 'M-22-24C-16-50 14-47 20-24C24-7 34 0 32 15C30 44-32 43-33 14C-34 0-26-6-22-24Z';
          fill(x,'#bbf23a',flesh);
          fill(x,'#f1fc7b','M-16-24C-10-42 10-39 15-19C19-4 28 3 26 15C23 36-26 40-28 13C-29 1-21-6-16-24Z');
          stroke(x,'#fffed7',5,'M-22-4Q-18-10-16-18M-12-26L-10-28');
          oval(x,'#91b52e',1,14,21,18);
          oval(x,'#64251a',-1,10,19,18.5);
          oval(x,'#ab431e',-1,9,16.8,16);
          oval(x,'#ec762c',-4,5,13.3,11.8);
          oval(x,'#ffb447',-7,2,8,5,-.54);
          oval(x,'#fff7c5',-9,1,4.3,2.6,-.54);
        });
      }, 5, -1)
    },
    {
      name: 'Mint Pop', land: '#38d5bc', side: '#117e86', rim: '#c5fff1', trail: '#89f9df',
      juice: ['#2fd6ba', '#e6fff4', '#69302b'],
      tile: scatter(611, 56, (x,v) => {
        if (v < .5) {
          fill(x,'#583032','M-6-3L1-6L6 1L2 5L-5 4Z');
          fill(x,'#955341','M-6-3L1-6L3-3L-4 0Z');
        } else {
          stroke(x,'#9effe7',4,'M-6-1H5');
          oval(x,'#12b6ac',4,5,3,2);
        }
      }),
      draw: pose(.43, x => {
        const ink = '#12303c';
        layer(x,'M-8 11H9V37C9 49-8 49-8 37Z','#d58338',ink,() => {
          fill(x,'#ffce75','M-8 23H4V35Q4 41-8 41Z');
        });
        layer(x,'M-29 9V-25Q-29-44-9-44H5C3-34 12-30 18-32C15-25 21-20 29-21V10Q29 24 15 24H-15Q-29 24-29 9Z','#068991',ink,() => {
          fill(x,'#1ee3c6','M-30-47H26L23 3Q23 17 10 17H-17Q-28 17-30 9Z');
          fill(x,'#81ffdf','M-30-47H14L-30-4Z');
          fill(x,'#c9fff2','M-31-47H-1L-31-19Z');
          fill(x,'#54f6d9','M-30 3L14-41L24-27L-19 17Q-30 18-30 3Z');
          stroke(x,'#baffeb',8,'M-10-25V6M9-14V6');
          stroke(x,'#0cb7aa',7,'M-11-27V3M8-16V3');
          stroke(x,'#fff',4.5,'M-22-19V-25Q-22-36-13-36');
          oval(x,'#fff',-22,-11,2.5);
          stroke(x,'#e5fff7',7,'M2-44Q2-30 15-29Q15-18 29-18');
          fill(x,'#51232c','M-5-38L1-37L1-30L-6-32ZM14 9L18 4L23 8L20 13ZM-26 5L-21 3L-17 10L-23 11Z');
        });
      }, -1, 2)
    },
    {
      name: 'Cupcake', land: '#f988c2', side: '#b92b82', rim: '#fff2dd', trail: '#ffbad7',
      juice: ['#ff67b0','#ffda52','#fff4e0'],
      tile: scatter(89, 49, (x,v) => {
        if (v < .4) {
          fill(x, v < .2 ? '#fff3b1' : '#fff5ed','M0-8L2.5-3L8-2L4 2L5 8L0 5L-5 8L-4 2L-8-2L-2.5-3Z');
        } else {
          oval(x,'#da418d',0,1,4.4);
          oval(x,'#fff2f8',0,-1,4);
        }
      }),
      draw: pose(-.14, x => {
        const ink = '#511530';
        layer(x,'M-34 6L-26 36C-24 47 25 47 27 36L34 6Z','#b11867',ink,() => {
          fill(x,'#ff4791','M-35 4H23L16 36Q0 43-28 36Z');
          stroke(x,'#ff91ba',6,'M-21 12L-16 34M-7 13L-5 37M8 13L7 36M23 12L19 34');
          stroke(x,'#ca1b62',3,'M-25 15L-20 35M-11 14L-9 38M4 16L3 37M19 13L15 36');
        });
        layer(x,'M-31-10C-32-20-20-26-11-28Q-8-34 5-32Q32-28 31-11C46-4 42 15 29 15Q21 16 15 10C10 21-7 22-14 11C-32 27-51 1-31-10Z','#f45999',ink,() => {
          fill(x,'#ffacd5','M-43-8Q-26-43 29-32Q41-12 27 0Q27 13 12 5Q-1 20-14 6Q-38 19-43-8Z');
          fill(x,'#ffe6ef','M-41 2Q-35-15-16-14C-33-18-11-36 15-27Q-5-22 7-18Q19-14 29-19Q22-6 1-8Q-21-11-23 0Q-30 11-41 2Z');
          fill(x,'#f56ba1','M-32-10Q-25-8-13-13Q22-10 27-23Q28-8 2-9Q-18-11-28-6Z');
          stroke(x,'#fff',4,'M-32 0Q-28-6-22-6M-19-18L-14-21');
          stroke(x,'#eb3c80',4,'M-14-4L-10-1M18-9L21-13M-2 8L3 6');
          stroke(x,'#8b54e8',4,'M8-3L12-1M-26 6L-22 3');
          stroke(x,'#ffea40',4,'M27 0L30 3M-2-13L-6-15');
        });
        stroke(x,ink,4.5,'M-1-34Q1-44 10-45');
        oval(x,ink,-3,-32,12.7,12);
        oval(x,'#d50c47',-3,-32,9.4,8.9);
        oval(x,'#ff394c',-5,-34,7.3,6.3);
        oval(x,'#fff5dd',-7,-36,3.5,2,-.52);
      })
    },
    {
      name: 'Grapes', land: '#a571eb', side: '#6132b0', rim: '#e4b3ff', trail: '#d5a6ff',
      juice: ['#bb66ff','#6323c8','#a2df3c'],
      tile: scatter(62, 36, (x,v) => {
        if (v < .26) {
          fill(x,'#d3f36b','M-9 4Q-7-7 9-4Q6 8-9 4Z');
          stroke(x,'#87c349',1.8,'M-9 4L2 0');
        } else {
          oval(x,'#7944cb',0,0,8.4,8);
          oval(x,'#c492ff',0,0,6.5,6);
          oval(x,'#f6dcff',-2,-2.5,3,1.6,-.5);
        }
      }),
      draw: pose(.21, x => {
        const ink = '#2b113f';
        stroke(x,ink,10,'M-2-16Q-6-37 5-42');
        stroke(x,'#b67527',3.5,'M-2-16Q-6-37 5-42');
        layer(x,'M-3-23Q3-43 33-41Q35-22 18-16L1-13Z','#289c3f',ink,() => {
          fill(x,'#a3ef28','M-4-18Q10-48 35-43Q25-24-4-18Z');
          stroke(x,'#418622',3,'M-4-16L21-33');
          stroke(x,'#eaff70',3,'M7-29L13-33');
        },4);
        for (const [a,b,r] of [[0,30,14],[-14,11,16],[14,12,16],[-23,-12,16.5],[23,-7,16.5],[-1,-15,17.5],[1,8,15.5]]) {
          oval(x,ink,a,b,r+2.2);
          oval(x,'#6220bb',a,b,r-2);
          oval(x,'#a542f4',a-2,b-3,r-4.2);
          const shine = b > 8 ? .6 : a < 0 ? 1.08 : .9;
          oval(x,'#d67aff',a-4,b-6,r*.45*shine,r*.34*shine,-.6);
          oval(x,'#ffecff',a-6,b-7,4.2*shine,2.5*shine,-.6);
        }
      })
    },
    {
      name: 'Fried Egg', land: '#fff0c5', side: '#d88d45', rim: '#fffdf3', trail: '#ffdc80',
      juice: ['#ffffed','#ffc928','#ed8727'],
      tile: scatter(292, 36, (x,v) => {
        if (v < .36) {
          oval(x,'#fffef6',0,0,12,10);
          oval(x,'#f39f1d',0,0,9,7.8);
          oval(x,'#ffce20',-1,-1,7.5,6.2);
          oval(x,'#fff7b3',-3,-3,3.5,1.6,-.5);
        } else {
          oval(x,'#c8833c',0,0,2.8,2.2);
          oval(x,'#e9aa61',5,-4,1.7);
        }
      }),
      draw: pose(-.2, x => {
        const ink = '#452131';
        const white = 'M-43-2C-44-15-31-15-27-25C-22-41-4-45 8-37C19-30 30-38 36-23C40-13 34-7 42 3C52 17 34 35 17 32C5 30 1 44-15 41C-29 38-27 26-36 23C-47 19-45 9-43-2Z';
        layer(x,white,'#e8a14b',ink,() => {
          at(x,-1,-4,0,1,() => fill(x,'#e8def2',white));
          at(x,-3,-9,0,1,() => fill(x,'#fffef6',white));
          oval(x,'#ffdd8a',1,3,25,23);
          oval(x,'#e66a16',-1,-1,23.5,22.5);
          oval(x,'#ffaf09',-1,-2,21,20);
          oval(x,'#ffda1d',-4,-6,17.4,15.5);
          stroke(x,'#fffec8',5.5,'M-15-7Q-13-14-5-15');
          oval(x,'#fffec8',3,-14,2.4);
          oval(x,'#f5cb88',-29,11,4,3,-.36);
          oval(x,'#ffe2ae',-24,17,2.5);
          oval(x,'#f5cb88',25,-19,3.5,2.7);
        });
      }, -2, -1)
    },
    {
      name: 'Salmon Roll', land: '#ff8e7c', side: '#21394a', rim: '#fffde6', trail: '#ffbcad',
      juice: ['#ff7858','#fff6d9','#193648'],
      tile: scatter(804, 38, (x,v) => {
        if (v < .55) {
          stroke(x,'#ffcfaf',4.5,'M-11 3Q-5-4 11-3');
          stroke(x,'#ffbda2',2.4,'M-5 7Q-1 3 9 3');
        } else {
          oval(x,'#fff6de',-3,-1,6.5,3.2);
          if (v < .8) oval(x,'#ffe4c8',4,5,5,2.6,-.4);
          else fill(x,'#214450','M-1 4L9 1L10 6L0 9Z');
        }
      }),
      draw: pose(-.22, x => {
        const ink = '#10132c';
        layer(x,'M-41-13C-42-49 41-49 41-13V17C41 50-41 50-41 17Z','#17233c',ink,() => {
          fill(x,'#284b58','M-42-15H29V22Q1 46-42 22Z');
          fill(x,'#3e6c72','M-36-7L-28 4V28L-36 22ZM-23 2L-17 7V31L-23 29Z');
          stroke(x,'#73939a',3.5,'M-33 9V16');
          stroke(x,'#3e6c72',4,'M17 14V25');
          oval(x,ink,0,-12,42,27.5);
          oval(x,'#d5dfec',0,-13,37.8,24);
          oval(x,'#fffdef',-1,-15,36.5,22);
          oval(x,'#fcbd91',0,-14,24,15);
          fill(x,'#f05338','M-23-10Q-26-17-17-22Q-5-30 8-27L21-11L-2-1Q-20-2-23-10Z');
          fill(x,'#ff9365','M-20-18L-10-24L7-9L-2-5Z');
          stroke(x,'#fff1cd',3,'M-18-20Q-8-18-3-5M-7-25Q3-21 7-14');
          fill(x,'#358c30','M7-28Q20-27 25-18L19-6L5-11Z');
          fill(x,'#a3e432','M10-26L23-20L18-11L7-15Z');
          oval(x,'#ffed87',14,-20,4,2.5,.5);
          for (const [a,b,r] of [[-29,-13,1.2],[-21,-3,.65],[3,4,-.1],[27,-8,-.8],[-18,-29,-.35]]) {
            oval(x,'#dfd9c3',a,b,4,2,r);
          }
        });
      })
    },
    {
      name: 'Orange', land: '#ff7926', side: '#df4210', rim: '#fff6b5', trail: '#ffb05b',
      juice: ['#ff7512','#ffbc15','#fff4a8'],
      tile: scatter(471, 40, (x,v) => {
        if (v < .55) {
          fill(x,'#ffb43d','M-10 4Q-14 0-9-4Q-5-8 8-7Q14-5 9 1Q-1 8-10 4Z');
          stroke(x,'#ffe586',2.4,'M-8-1Q-4-5 1-4');
        } else {
          oval(x,'#e65016',0,0,4.6,3.2);
          oval(x,'#ffdc5d',5,6,3,2);
        }
      }),
      draw: pose(-.41, x => {
        const ink = '#511830';
        layer(x,'M-44-21Q-44-27-36-27H35Q44-27 44-18L44-7C44 52-44 52-44-7Z','#dd4309',ink,() => {
          fill(x,'#ff8a0e','M-44-24H45C46 40-45 48-44-13Z');
          fill(x,'#ffca26','M-44-30H45C46 35-45 41-44-19Z');
          fill(x,'#fff7bc','M-42-30H42C44 32-43 34-42-22Z');
          for (let i=0; i<5; i++) {
            at(x,0,-23,(i-2)*.62,1,() => {
              fill(x,'#ff8610','M-1 6Q0 4 1 6L9 31Q11 37 0 37Q-11 37-9 31Z');
              fill(x,'#ffb511','M-1 6L2 20Q3 32-7 33Q-10 32-8 28Z');
              oval(x,'#ffe370',-3,27,2.1,4.7,.31);
            });
          }
          stroke(x,'#fff4a1',3,'M-38-5Q-36 2-32 7M-28 12L-26 14');
          oval(x,'#bc4009',15,27,2.4,1.6);
          oval(x,'#bc4009',22,23,2.2,1.6);
        });
      }, 3, 1, 0.96)
    },
    {
      name: 'Chocolate', land: '#a95b43', side: '#542437', rim: '#ed9266', trail: '#d79b78',
      juice: ['#642438','#dd8351','#ffdd9c'],
      tile: scatter(330, 42, (x,v) => {
        if (v < .55) {
          fill(x,'#793629','M-8-6L6-8L9 6L-5 8Z');
          fill(x,'#cf7950','M-8-6L6-8L3-4L-4-2L-5 8Z');
          fill(x,'#bc6042','M-4-2L3-4L5 3L-2 5Z');
        } else {
          oval(x,'#6f302a',0,0,5.8,3.4);
          oval(x,'#e9a068',-1,-1,3,1.6);
        }
      }),
      draw: pose(.34, x => {
        x.scale(1.08, 1);
        const ink = '#321426';
        const bar = 'M-30-37Q-30-41-25-41H5Q3-31 15-31Q16-20 30-22V35L24 42H-23Q-30 42-30 35Z';
        layer(x,bar,'#642134',ink,() => {
          fill(x,'#8d3827','M-31-44H24V33H-31Z');
          for (let j=0; j<3; j++) {
            for (let i=0; i<2; i++) {
              at(x,-16+26*i,-29+25*j,0,1,() => {
                fill(x,'#4d1922','M-12-11H12V12H-12Z');
                fill(x,'#d06b3c','M-12-11H12L7-6L-7 6L-12 11Z');
                fill(x,'#a54a32','M-7-6H7V6H-7Z');
                stroke(x,'#ffad71',2.4,'M-10 0V-8H3');
              });
            }
          }
          fill(x,'#ffc184','M4-42L34-23L30-16Q17-14 12-26Q3-26 4-42Z');
          fill(x,'#e2ecfa','M-31 7L-19 13L-9 8L2 19L15 13L32 19V45H-31Z');
          fill(x,'#f51648','M-31 15L32 25V45H-31Z');
          fill(x,'#bb0c43','M-30 34H23V23L32 25V45H-30Z');
          stroke(x,'#ff8084',4,'M-24 22L-14 24');
          fill(x,'#ffe746','M0 20L3 25L10 27L5 31L5 37L0 34L-6 36L-5 30L-9 25L-3 25Z');
        });
      }, 2, 0, 0.94)
    }
  ];
})();
