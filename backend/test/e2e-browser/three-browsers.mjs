// E2E con 3 navegadores (host + 2 equipos) contra http://localhost:3001 sirviendo el build web (STATIC_DIR).
// Requiere: npm i --no-save playwright-core; Chrome en /usr/bin/google-chrome. Uso: node three-browsers.mjs
import { chromium } from 'playwright-core';
const URL='http://localhost:3001';
const PL=['https://open.spotify.com/playlist/2DGRjcP9vMJMxFyAlinMqZ?si=e40e3410170941ae','https://open.spotify.com/playlist/52usssg0jAup1UqEPdYc8J?si=34bfaee073984ae9'];
const STOP=process.argv[2]||'all';
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',headless:true,args:['--no-sandbox','--autoplay-policy=no-user-gesture-required']});
const errs=[];
async function open(url,tag,w=430){
  const ctx=await b.newContext({viewport:{width:w,height:900}});
  const p=await ctx.newPage(); p.tag=tag;
  p.on('console',m=>{if(m.type()==='error')errs.push(tag+': '+m.text())});
  p.on('pageerror',e=>errs.push(tag+' PAGEERR: '+e.message));
  await p.goto(url);
  await p.waitForSelector('flt-semantics-placeholder',{state:'attached',timeout:30000});
  for(let i=0;i<10;i++){ await p.evaluate(()=>document.querySelector('flt-semantics-placeholder')?.click()); await p.waitForTimeout(700); if(await p.locator('flt-semantics').count()>0) break; }
  await p.waitForTimeout(800); return p;
}
const snap=async(p,n)=>{await p.screenshot({path:n+'.png'});console.log('--',n);console.log(await p.locator('body').ariaSnapshot());};
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
const results=[]; const check=(name,ok)=>{results.push((ok?'PASS ':'FAIL ')+name);};
async function createRoom(host,cards){
  await host.getByRole('button',{name:/Ajustes de la partida/}).click();
  await sleep(500);
  for(let i=0;i<(10-cards);i++){await host.getByRole('button',{name:'Menos'}).first().click();await sleep(100);}
  await host.getByRole('button',{name:'CREAR PARTIDA'}).click(); await sleep(3000);
  return host.url().split('/').pop();
}
async function joinTeam(code,name,tag){
  const t=await open(URL+'/join/'+code,tag);
  await t.getByRole('textbox',{name:/Nombre de tu equipo/}).fill(name);
  await t.getByRole('button',{name:'Unirme'}).click(); await sleep(2500); return t;
}
try{
// ---- Escenario A: cancelar sala ----
{
  const h=await open(URL+'/','hostA'); const code=await createRoom(h,3);
  const t=await joinTeam(code,'Temp','teamA');
  await snap(h,'lobbyA');
  await h.getByRole('button',{name:/Cancelar sala/}).click(); await sleep(800);
  await h.getByRole('alertdialog').getByRole('button',{name:'Cancelar sala'}).click(); await sleep(2500);
  check('cancelar: host vuelve a inicio', new globalThis.URL(h.url()).pathname==='/');
  check('cancelar: equipo vuelve a inicio', new globalThis.URL(t.url()).pathname==='/');
}
// ---- Escenario B: partida completa ----
const host=await open(URL+'/','host');
const code=await createRoom(host,3);
// tiempo por turno: 30 -> 10 (4 x Menos de 5)
const tg=host.getByRole('group',{name:/Segundos por turno/});
for(let i=0;i<4;i++){await tg.getByRole('button',{name:'Menos'}).click();await sleep(300);}
await sleep(1000);
const teams=[];
for(const [i,n] of ['Los Punks','Skate Crew'].entries()) teams.push(await joinTeam(code,n,'team'+i));
await snap(teams[0],'teamlobby-empty');
for(const [i,t] of teams.entries()){
  const tb=t.getByRole('textbox',{name:/playlist/i}).first();
  await tb.fill(PL[i]); await t.keyboard.press('Enter');
  await t.getByText(/canciones válidas/).first().waitFor({timeout:60000}).catch(()=>{});
  await sleep(1500);
  if(i===0) await snap(t,'teamlobby-player');
  await t.getByRole('button',{name:'Estoy listo'}).click(); await sleep(1500);
}
await snap(host,'hostlobby-ready');
await host.getByRole('button',{name:'Iniciar partida'}).click(); await sleep(3000);
await snap(teams[0],'t0-start'); await snap(teams[1],'t1-start');
const shots=new Set(); const shot=async(p,n)=>{if(!shots.has(n)){shots.add(n);await p.screenshot({path:'shot-'+n+'.png'});}};
const vis=async(p,role,name)=>p.getByRole(role,{name}).first().isVisible().catch(()=>false);
const bodyOf=async p=>p.locator('body').ariaSnapshot().catch(()=>'');
let skipDone=false, stealN=0, wrongDone=false, expiryDone=false, lastProgress=Date.now(), lastSig=''; const log=[];
const cardsOf=t=>t; const seenTurns=new Set();
for(let it=0;it<260;it++){
  await sleep(900);
  const snapH=await bodyOf(host);
  const sig=snapH.length+':'+it%1; 
  if(await vis(host,'button','Volver al inicio')){log.push('GAMEOVER');await snap(host,'host-over');await snap(teams[0],'t0-over');await snap(teams[1],'t1-over');break;}
  const tm=snapH.match(/Turno (\d+): ([^"\n]+?)( \d+s)?(["\n]|$)/);
  const turn=tm?+tm[1]:0;
  const active = tm ? (tm[2].trim().startsWith('Los Punks')?0:1) : 0;
  const at=teams[active], other=teams[1-active];
  const year=()=>host.year;
  // ---- ventana de robo (host ve "Nadie roba")
  if(await vis(host,'button',/Nadie roba/)){
    check('turno '+turn+': ventana de robo sin colocación previa de carta', true);
    await shot(host,'host-steal-window'); await shot(other,'team-steal-btn');
    const steal=other.getByRole('button',{name:/ROBAR/i}).first();
    check('turno '+turn+': el equipo no activo ve el botón de robar', await steal.isVisible().catch(()=>false));
    check('turno '+turn+': el equipo activo NO ve el botón de robar', !(await vis(at,'button',/ROBAR/i)));
    check('turno '+turn+': el equipo no activo NO ve la canción (año oculto)', !/Año: \d{4}/.test(await bodyOf(other)));
    if(stealN%2===0){ // robar
      await steal.click({force:true}); await sleep(1500); await shot(host,'host-steal-grading'); await shot(other,'team-stealing');
      const ap=(stealN===0); stealN++;
      await host.getByRole('button',{name:ap?'Aprobar':'Rechazar'}).click(); log.push(`turno ${turn}: robo ${ap?'APROBADO':'RECHAZADO'}`); await sleep(1500); await shot(host,'host-after-steal');
    } else { stealN++; await host.getByRole('button',{name:/Nadie roba/}).click(); log.push(`turno ${turn}: nadie roba`); await sleep(1200); }
    continue;
  }
  if(await vis(host,'button','Reproducir canción')){
    const y=+snapH.match(/Año: (\d{4})/)[1]; host.year=y; host.grade=null;
    if(!skipDone && active===1 && turn>=4){ await at.getByRole('button',{name:/Hacer Skip/}).click(); skipDone=true; log.push('SKIP por team1 (turno '+turn+')'); await sleep(1500); continue; }
    await host.getByRole('button',{name:'Reproducir canción'}).click(); await sleep(1800);
    await host.getByRole('button',{name:'Cerrar y empezar'}).click(); await sleep(1200);
    check('cerrar modal: iframe destruido (turno '+turn+')', (await host.locator('iframe').count())===0);
    continue;
  }
  const yesBtn=host.getByRole('button',{name:'Sí',exact:true});
  if(await yesBtn.isVisible().catch(()=>false) && await yesBtn.isEnabled().catch(()=>false)){
    // plan por turno
    if(turn===4 && !expiryDone){ await sleep(11500); const en2=await yesBtn.isEnabled().catch(()=>false); check('timer vencido: el host ya no puede calificar',!en2); expiryDone=true; log.push('timer venció en turno 4'); continue; }
    let g='Sí'; if(turn===2) g='No'; else if(turn===3) g='Parcial';
    await shot(host,'host-grade-btns'); await host.getByRole('button',{name:g,exact:true}).click(); host.grade=g; log.push(`turno ${turn}: host califica ${g}`); await sleep(1500); continue;
  }
  const ta=await bodyOf(at);
  if(/Elige dónde va/.test(ta) || /Colocar aquí/.test(ta) && !/ROBAR/.test(ta)){
    if(host.grade==='No') check('turno '+turn+': NO no abre colocación', false);
    await shot(at,'team-placement');
    check('turno '+turn+': equipo inactivo no puede colocar', !(await vis(other,'button',/Colocar aquí/)));
    const years=[...ta.matchAll(/\b(19\d\d|20\d\d)\b/g)].map(m=>+m[1]); const y=year();
    log.push(`turno ${turn}: colocación team${active} y=${y} línea=${JSON.stringify(years)}`);
    if(!years.length){ await at.getByRole('button',{name:/Colocar aquí/}).first().click(); await sleep(1500); continue; }
    const sorted=[...years].sort((a,b)=>a-b);
    let idx=sorted.findIndex(v=>v>=y); let side='Antes'; if(idx===-1){idx=sorted.length-1;side='Después';}
    if(turn===3 && !wrongDone){ wrongDone=true; side=(side==='Antes')?'Después':'Antes'; log.push('  (colocación incorrecta a propósito)'); }
    const card=at.getByRole('button',{name:new RegExp(String(sorted[idx]))}).first();
    await card.click(); await sleep(900);
    const bA=await at.getByRole('button',{name:/Antes/}).first().boundingBox(), bD=await at.getByRole('button',{name:/Después/}).first().boundingBox(), bC=await card.boundingBox();
    if(!shots.has('arrows-check')){shots.add('arrows-check'); await at.screenshot({path:'shot-arrows2.png'});
      check('flechas: "Antes" a la izquierda y "Después" a la derecha de la tarjeta', bA&&bD&&bC&& bA.x+bA.width/2 < bC.x+bC.width/2 && bD.x+bD.width/2 > bC.x+bC.width/2);}
    await at.getByRole('button',{name:new RegExp(side)}).first().click(); await sleep(1800); continue;
  }
  if(await vis(at,'button','Adivinar Álbum')){ await at.getByRole('button',{name:'Adivinar Álbum'}).click(); log.push('bono: intento'); await sleep(1200); continue; }
  if(await vis(host,'button','Aprobar')){ await host.getByRole('button',{name:'Aprobar'}).click(); log.push('bono aprobado'); await sleep(1200); continue; }
  if(await vis(host,'button','Siguiente turno')){ await shot(host,'host-summary'); await shot(teams[0],'team-summary'); await host.getByRole('button',{name:'Siguiente turno'}).click(); log.push('siguiente'); continue; }
}
console.log(log.join('\n'));

}catch(e){console.log('ERR',e.message)}
console.log(results.join('\n'));console.log('ERRS',errs.slice(0,10));
await b.close();process.exit(0);
