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
  await p.goto(url); await p.waitForTimeout(3500);
  await p.evaluate(()=>document.querySelector('flt-semantics-placeholder')?.click());
  await p.waitForTimeout(800); return p;
}
const snap=async(p,n)=>{await p.screenshot({path:n+'.png'});console.log('--',n);console.log(await p.locator('body').ariaSnapshot());};
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
const results=[]; const check=(name,ok)=>{results.push((ok?'PASS ':'FAIL ')+name);};
async function createRoom(host,cards){
  await host.getByRole('group',{name:/Ajustes de la partida/}).click({position:{x:200,y:20}});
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
let skipDone=false, expiryDone=false, bonusN=0, wrongDone=false, turnsSeen=new Set(); const log=[];
let phase='play'; // play -> grade -> place -> (bonus) -> next
for(let it=0;it<200;it++){
  await sleep(1000);
  const snapH=await host.locator('body').ariaSnapshot();
  if(await vis(host,'button','Volver al inicio')){log.push('GAMEOVER');await snap(host,'host-over');await snap(teams[0],'t0-over');await snap(teams[1],'t1-over');break;}
  const tm=snapH.match(/Turno (\d+): ([^"\n]+?)( \d+s)?(["\n]|$)/);
  const active = tm ? (tm[2].trim().startsWith('Los Punks')?0:1) : 0;
  const at=teams[active], other=teams[1-active];
  // 1) reproducir
  if(await vis(host,'button','Reproducir canción')){
    const y=+snapH.match(/Año: (\d{4})/)[1];
    if(!skipDone && active===1){ await at.getByRole('button',{name:/Hacer Skip/}).click(); skipDone=true; log.push('SKIP by team1'); await sleep(1500); continue; }
    await host.getByRole('button',{name:'Reproducir canción'}).click(); await sleep(2000);
    await shot(host,'host-modal'); await host.getByRole('button',{name:'Cerrar y empezar'}).click(); await sleep(1200);
    const iframes=await host.locator('iframe').count(); check('cerrar modal: iframe del embed destruido (turno '+tm?.[1]+')', iframes===0);
    host.year=y; continue;
  }
  const y=host.year;
  // 2) calificar durante el timer
  const yesBtn=host.getByRole('button',{name:'Sí',exact:true});
  if(await yesBtn.isVisible().catch(()=>false)){
    const en=await yesBtn.isEnabled().catch(()=>false);
    if(en){
      if(!expiryDone && active===1){ // dejar vencer el timer (10s) y comprobar que no se puede calificar
        await shot(host,'host-timer'); await sleep(11500);
        const en2=await yesBtn.isEnabled().catch(()=>false);
        check('timer vencido: host ya no puede calificar', !en2);
        expiryDone=true; log.push('timer expiró en turno '+tm?.[1]); continue;
      }
      const g= active===0?'Sí':'Parcial'; await shot(host,'host-grade-btns');
      await host.getByRole('button',{name:g,exact:true}).click(); log.push('grade '+g+' (turno '+tm?.[1]+')'); await sleep(1500);
      // el equipo inactivo ve solo su línea
      continue;
    }
  }
  // 3) colocación del equipo activo
  const ta=await at.locator('body').ariaSnapshot();
  if(/Elige dónde va/.test(ta)){
    await shot(at,'team-placement'); if(!shots.has('placement-dump')){shots.add('placement-dump');console.log(ta);console.log('INACTIVE:',await other.locator('body').ariaSnapshot());}
    // años de las tarjetas de mi línea
    const years=[...ta.matchAll(/\b(19\d\d|20\d\d)\b/g)].map(m=>+m[1]);
    log.push(`placement team${active} y=${y} timeline=${JSON.stringify(years)}`);
    const cardBtns=await at.locator('flt-semantics[id^="flt-semantic-node"]').count();
    // vacío
    if(!years.length){ await at.getByRole('button',{name:/Colocar aquí/}).first().click(); await sleep(1500); continue; }
    check('equipo inactivo ve solo su línea (turno '+tm?.[1]+')', !(await other.locator('body').innerText().catch(()=>'')).includes('Colocar aquí'));
    // tocar una carta -> flechas Antes/Después
    const sorted=[...years].sort((a,b)=>a-b);
    let idx=sorted.findIndex(v=>v>=y); let side='Antes'; if(idx===-1){idx=sorted.length-1;side='Después';}
    let correct=true;
    if(active===1&&!wrongDone){ // colocar mal a propósito una vez
      wrongDone=true; correct=false; side=(side==='Antes')?'Después':'Antes'; if(side==='Antes'&&idx===0&&sorted[0]<y){} }
    const card=at.getByRole('button',{name:new RegExp(String(sorted[idx]))}).first();
    await card.click(); await sleep(700);
    if(!shots.has('arrows')){shots.add('arrows');console.log('ARROWS:',await at.locator('body').ariaSnapshot());await at.screenshot({path:'shot-arrows.png'});}
    await at.getByRole('button',{name:new RegExp(side)}).first().click(); log.push(`  click ${side} de ${sorted[idx]} (correcto esperado: ${correct})`); await sleep(1500);
    continue;
  }
  if(await vis(at,'button','Adivinar Álbum')){ await at.getByRole('button',{name:'Adivinar Álbum'}).click(); log.push('bonus attempt'); await sleep(1200); continue; }
  if(await vis(host,'button','Aprobar')){ const ap=(bonusN++%2===0); await host.getByRole('button',{name:ap?'Aprobar':'Rechazar'}).click(); log.push('bonus '+ap); await sleep(1200); continue; }
  if(await vis(host,'button','Siguiente turno')){ await shot(host,'host-summary'); await host.getByRole('button',{name:'Siguiente turno'}).click(); log.push('next'); continue; }
}
console.log(log.join('\n'));

}catch(e){console.log('ERR',e.message)}
console.log(results.join('\n'));console.log('ERRS',errs.slice(0,10));
await b.close();process.exit(0);
