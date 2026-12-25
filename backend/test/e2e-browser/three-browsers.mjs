// E2E con 3 navegadores (host + 2 equipos) contra http://localhost:3001 sirviendo el build web (STATIC_DIR).
// Requiere: npm i --no-save playwright-core; Chrome en /usr/bin/google-chrome.
// Uso: node three-browsers.mjs [A|B|C|D|E|F|all]   A = lobby/ajustes/buscador, B = CLASSIC completa, C = TRIVIA completa,
//      D = sala inactiva 15 min (envejece updatedAt en Mongo; requiere MONGODB_URI y espera el barrido de 60 s),
//      E = cambios 9 (renombrar equipo, Trivia 500, 1.ª carta automática, guía de colocar en la 2.ª ronda, fin inmediato
//      por puntos, mazo espaciado; requiere MONGODB_URI), F = cancelar una partida ya iniciada,
//      G = cambios 10 (botón tras el preview, skip cierra el modal, skip solo con fichas, playlists en partida; jugador skipss43).
// CHROME=<ruta> cambia el ejecutable de Chrome.
import { writeFileSync } from 'node:fs';
import { chromium } from 'playwright-core';
const URL='http://localhost:3001';
const PL=['https://open.spotify.com/playlist/2DGRjcP9vMJMxFyAlinMqZ?si=e40e3410170941ae','https://open.spotify.com/playlist/52usssg0jAup1UqEPdYc8J?si=34bfaee073984ae9'];
const ONLY=(process.argv[2]||'all').toUpperCase();
const run=k=>ONLY==='ALL'||ONLY===k;
const b=await chromium.launch({executablePath:process.env.CHROME||'/usr/bin/google-chrome',headless:true,args:['--no-sandbox','--autoplay-policy=no-user-gesture-required']});
const errs=[]; const pages=[];
async function open(url,tag,w=430){
  // STORE=1: capturas en alta resolución (×2.5) para la ficha de Play Store.
  const ctx=await b.newContext(process.env.STORE==='1'?{viewport:{width:w,height:900},deviceScaleFactor:2.5}:{viewport:{width:w,height:900}});
  const p=await ctx.newPage(); p.tag=tag;
  p.on('console',m=>{if(m.type()==='error')errs.push(tag+': '+m.text())});
  p.on('pageerror',e=>errs.push(tag+' PAGEERR: '+e.message));
  p.on('response',r=>{if(r.status()===404)errs.push(tag+' 404 '+r.url());});
  pages.push(p);
  await p.goto(url);
  await p.waitForSelector('flt-semantics-placeholder',{state:'attached',timeout:30000});
  for(let i=0;i<10;i++){ await p.evaluate(()=>document.querySelector('flt-semantics-placeholder')?.click()); await p.waitForTimeout(700); if(await p.locator('flt-semantics').count()>0) break; }
  await p.waitForTimeout(800); return p;
}
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
const bodyOf=async p=>p.locator('body').ariaSnapshot().catch(()=>'');
const snap=async(p,n)=>{await p.screenshot({path:'shot-'+n+'.png'});};
const vis=async(p,role,name)=>p.getByRole(role,{name}).first().isVisible().catch(()=>false);
// GIF=1: graba la animación con el screencast de Chrome (page.screenshot tarda ~600 ms con WebGL) en gif-<name>-NNN.jpg
// + gif-<name>.json con los timestamps; si no, solo espera.
const burst=async(p,name,ms,action=async()=>{})=>{
  if(process.env.GIF!=='1') return action().then(()=>sleep(ms));
  const cdp=await p.context().newCDPSession(p); const ts=[]; let i=0;
  cdp.on('Page.screencastFrame',async f=>{ cdp.send('Page.screencastFrameAck',{sessionId:f.sessionId}).catch(()=>{});
    writeFileSync('gif-'+name+'-'+String(i++).padStart(3,'0')+'.jpg',Buffer.from(f.data,'base64')); ts.push(f.metadata.timestamp); });
  await cdp.send('Page.startScreencast',{format:'jpeg',quality:85}); await action(); await sleep(ms+1200); // +1,2 s: confeti completo
  await cdp.send('Page.stopScreencast'); await cdp.detach(); writeFileSync('gif-'+name+'.json',JSON.stringify(ts));
};
// Reproduce el preview dentro del iframe de Spotify y espera «Iniciar cuenta regresiva» (sale al terminar, ~30 s).
// Devuelve [ms hasta que apareció el botón, si estaba oculto al abrir].
async function startCountdown(host){
  const t0=Date.now(); let fr=null;
  for(let i=0;i<40&&!fr;i++){ fr=host.frames().find(f=>f.url().includes('open.spotify.com/embed')); if(!fr) await sleep(300); }
  const hidden=!(await vis(host,'button','Iniciar cuenta regresiva'));
  await host.evaluate(()=>{ window.__m=[]; if(window.__l) return; window.__l=1; addEventListener('message',e=>window.__m.push(e.origin+' '+JSON.stringify(e.data).slice(0,200))); });
  // La capa de semántica (activada solo por el arnés) tapa el iframe: se deja pasar el clic mientras tanto.
  const pe=v=>host.evaluate(v=>{for(const e of document.querySelectorAll('flt-semantics-host,flt-semantics'))e.style.pointerEvents=v;},v);
  let clicked=false;
  for(let i=0;i<20&&!clicked;i++){
    const bb=await fr?.locator('[data-testid="play-pause-button"]').first().boundingBox().catch(()=>null);
    if(bb){ await pe('none'); await host.mouse.click(bb.x+bb.width/2,bb.y+bb.height/2); await pe(''); }
    await sleep(1500);
    clicked=await host.evaluate(()=>window.__m.some(x=>x.includes('playback_update'))).catch(()=>false);
  }
  await host.getByRole('button',{name:'Iniciar cuenta regresiva'}).waitFor({timeout:75000});
  const ms=Date.now()-t0;
  // Duración que reporta el embed (preview ~30 s; algunos son más cortos).
  const dur=await host.evaluate(()=>Math.max(0,...window.__m.map(x=>+(x.match(/"duration":(\d+)/)?.[1]??0)))).catch(()=>0);
  await host.getByRole('button',{name:'Iniciar cuenta regresiva'}).click(); await sleep(1200);
  return [ms,hidden,dur];
}
const results=[]; const check=(name,ok)=>{results.push((ok?'PASS ':'FAIL ')+name);};
const log=[];
const coinsOf=body=>{const m=body.match(/Fichas de skip: (\d+), usadas (\d+)/);return m?[+m[1],+m[2]]:null;}; // fichas propias [tiene, usadas]
const scoreOf=(body,name)=>{const m=body.match(new RegExp(name.replace(/[.*+?^${}()|[\]\\]/g,'\\$&')+'[^\\n]*?(-?\\d+) pts'));return m?+m[1]:null;};

async function createRoom(host){ // CREAR PARTIDA directo (sin ajustes en Home)
  await host.getByRole('button',{name:'CREAR PARTIDA'}).click(); await sleep(3000);
  return host.url().split('/').pop();
}
// Pulsa Menos/Más de la fila "<label> <valor>" (localizada por geometría: el orden del DOM semántico no es fiable).
async function step(host,label,btn,times){
  for(let i=0;i<times;i++){
    const val=await host.getByText(new RegExp('^'+label+' \\d+$')).first().boundingBox();
    const bs=await host.getByRole('button',{name:new RegExp('^'+btn)}).all();
    let best=null,bd=1e9;
    for(const x of bs){const bb=await x.boundingBox(); if(!bb||!val)continue;
      const dy=Math.abs(bb.y+bb.height/2-(val.y+val.height/2)); const dx=btn==='Menos'?val.x-bb.x:bb.x-val.x;
      if(dy<bd&&dx>-5){bd=dy;best=x;}}
    await best.click(); await sleep(350);
  }
}
const chip=(host,name)=>host.getByRole('checkbox',{name,exact:true});
// Las secciones de ajustes vienen plegadas: se abren antes de tocar sus controles.
async function openSections(host){
  for(const sec of ['Modo de juego','Objetivos y tiempo']){await host.getByRole('button',{name:new RegExp(sec)}).first().click();await sleep(700);}
}
async function setupSettings(host,{trivia=false,cards=3,secs=10}){
  await openSections(host);
  if(trivia){await chip(host,'Trivia').click();await sleep(500);}
  await chip(host,'Solo cartas').click();await sleep(500);
  await step(host,'Objetivo de cartas','Menos',10-cards);
  await step(host,'Segundos por turno','Menos',(30-secs)/5);
  await sleep(800);
}
async function joinTeam(code,name,tag){
  const t=await open(URL+'/join/'+code,tag);
  const tb=t.getByRole('textbox',{name:/Nombre del equipo/});
  let pre=''; for(let i=0;i<20&&!pre;i++){pre=await tb.inputValue().catch(()=>''); if(!pre) await sleep(400);}
  if(name){await tb.fill(name);}
  await t.getByRole('button',{name:'Unirme'}).click(); await sleep(2500); t.pre=pre; return t;
}
// La lista semántica de Flutter solo contiene lo cercano al viewport: se hace scroll hasta que el botón exista.
async function reveal(p,role,name){
  const l=p.getByRole(role,{name}).first();
  for(let i=0;i<12&&!(await l.isVisible().catch(()=>false));i++){await p.mouse.move(215,450);await p.mouse.wheel(0,500);await sleep(400);}
  return l;
}
async function importPlaylist(t,url){
  // Flutter web: sin foco previo el texto a veces no llega al campo; se reintenta hasta ver la tarjeta del jugador.
  for(let k=0;k<4;k++){
    const tb=t.getByRole('textbox',{name:/Link de la playlist del nuevo jugador/});
    await tb.click(); await tb.fill(url); await sleep(600); await t.keyboard.press('Enter');
    const ok=await t.getByRole('group',{name:/\d+ canciones/}).first().waitFor({timeout:15000}).then(()=>true).catch(()=>false);
    if(ok){ await sleep(1500); return; }
  }
  throw new Error('importPlaylist: no se creó el jugador tras 4 intentos');
}

try{
// ---- Escenario A: Home, lobby del host, nombres precargados, playlists sin "válidas", buscador ----
if(run('A')){
  const h=await open(URL+'/','hostA');
  const home=await bodyOf(h);
  check('A1 home sin "Ordena las canciones en tu línea del tiempo"', !/Ordena las canciones/.test(home));
  check('A1 home sin ajustes (CREAR PARTIDA directo)', !/Ajustes de la partida/.test(home) && /CREAR PARTIDA/.test(home));
  const code=await createRoom(h);
  check('A1 crear partida lleva al lobby del host', /^SKP-\d{4}$/.test(code));
  const lob0=await bodyOf(h);
  check('A2 lobby: secciones plegadas por defecto y switches "Recorrido guiado" (activo) y "Pasar el host" visibles', !/Condición de victoria/.test(lob0)&&/Recorrido guiado/.test(lob0)&&/Pasar el host/.test(lob0));
  await openSections(h);
  let lob=await bodyOf(h);
  check('A2 lobby host muestra ajustes (modo, victoria, objetivos, segundos)', /Condición de victoria/.test(lob)&&/Objetivo de puntos 1000/.test(lob)&&/Objetivo de cartas 10/.test(lob)&&/Segundos por turno 30/.test(lob));
  await chip(h,'Solo puntos').click(); await sleep(600); await step(h,'Objetivo de puntos','Menos',1); await sleep(500);
  lob=await bodyOf(h);
  check('A2 "Solo puntos": objetivo de puntos baja a 950 y se oculta el de cartas', /Objetivo de puntos 950/.test(lob)&&!/Objetivo de cartas/.test(lob));
  await chip(h,'Solo cartas').click(); await sleep(600);
  lob=await bodyOf(h);
  check('A2 "Solo cartas": se oculta el objetivo de puntos', !/Objetivo de puntos/.test(lob)&&/Objetivo de cartas 10/.test(lob));
  await step(h,'Objetivo de cartas','Menos',3); await sleep(500);
  check('A2 objetivo de cartas editable (7)', /Objetivo de cartas 7/.test(await bodyOf(h)));
  await chip(h,'Trivia').click(); await sleep(600);
  check('A2 modo Trivia seleccionable', /Trivia: sin turnos fijos/.test(await bodyOf(h)));
  await chip(h,'Clásico').click(); await sleep(500);

  const t0=await joinTeam(code,null,'teamA0');
  // El nombre ahora va en un campo editable: se espera a que el lobby termine de pintarse.
  let b0=''; for(let i=0;i<10&&!/Equipo 1/.test(b0);i++){ b0=await bodyOf(t0); if(!/Equipo 1/.test(b0)) await sleep(500); }
  check('A3 equipo 1 se une con "Equipo 1" precargado sin escribir', t0.pre==='Equipo 1' && /Equipo 1/.test(b0));
  const t1=await joinTeam(code,'Skate Crew','teamA1');
  check('A3 equipo 2 ve "Equipo 2" precargado y lo edita (pre='+JSON.stringify(t1.pre)+')', t1.pre==='Equipo 2' && /Skate Crew/.test(await bodyOf(t1)));
  check('A3 host ve ambos nombres', /Equipo 1/.test(await bodyOf(h))&&/Skate Crew/.test(await bodyOf(h)));

  await importPlaylist(t0,PL[0]);
  const tl=await bodyOf(t0);
  check('A4 al importar playlist no hay texto de válidas/inválidas', /canciones/.test(tl)&&!/válidas|inválidas|invalidas/i.test(tl));
  check('A4 se crea la tarjeta del jugador con su playlist', /100 canciones/.test(tl));
  await snap(t0,'A-team-lobby');
  // buscador: el owner ya quedó registrado. Flutter web con semántica activa vacía el campo al llegar
  // resultados (artefacto de la capa semántica), así que se teclea SIN semántica y luego se activa.
  await t1.reload(); await t1.waitForTimeout(6000);
  await t1.mouse.click(200,283); await sleep(500); await t1.keyboard.type('skipss',{delay:80}); await sleep(2500);
  await t1.screenshot({path:'shot-A-search.png'});
  for(let i=0;i<10;i++){ await t1.evaluate(()=>document.querySelector('flt-semantics-placeholder')?.click()); await sleep(700); if(await t1.locator('flt-semantics').count()>0) break; }
  await sleep(800);
  const sb=await bodyOf(t1);
  check('A5 buscador encuentra al owner registrado ("skipss43", 2 playlists)', /skipss43/.test(sb)&&/2 playlists/.test(sb));
  await t1.getByText('skipss43').first().click(); await sleep(2500);
  const after=await bodyOf(t1);
  check('A5 al elegirlo se agrega el jugador con todas sus playlists', /100 canciones/.test(after)&&/15 canciones/.test(after));
  // Bug cambios 7: salir a inicio con la partida guardada dejaba la tarjeta en una columna de una letra.
  // Mismo navegador del host (la sesión vive en su localStorage): sale a inicio y vuelve.
  const hh=h; await hh.goto(URL+'/'); await hh.waitForSelector('flt-semantics-placeholder',{state:'attached',timeout:30000});
  for(let i=0;i<10;i++){ await hh.evaluate(()=>document.querySelector('flt-semantics-placeholder')?.click()); await hh.waitForTimeout(700); if(await hh.locator('flt-semantics').count()>0) break; }
  await sleep(1500);
  const card=await hh.getByRole('group',{name:new RegExp('Partida en curso '+code+' · Host')}).first().boundingBox().catch(()=>null);
  check('A6 inicio: tarjeta "Partida en curso" compacta (con el bug medía >1000 px de alto)', !!card && card.height<200);
  await hh.getByRole('button',{name:'Volver'}).first().click(); await sleep(2500);
  check('A6 "Volver" regresa al lobby del host', hh.url().endsWith('/host/'+code) && /Recorrido guiado/.test(await bodyOf(hh)));
  await (await reveal(h,'button',/Cancelar sala/)).click(); await sleep(800);
  await h.getByRole('alertdialog').getByRole('button',{name:'Cancelar sala'}).click(); await sleep(2500);
  check('A cancelar: host vuelve a inicio', new globalThis.URL(h.url()).pathname==='/');
  check('A cancelar: equipos vuelven a inicio', new globalThis.URL(t0.url()).pathname==='/'&&new globalThis.URL(t1.url()).pathname==='/');
}

// ---- Escenario D: sala sin actividad 15 min se cancela y desaparece del inicio (cambios 8) ----
if(run('D')){
  const {MongoClient}=await import('mongodb');
  const h=await open(URL+'/','hostD');
  const code=await createRoom(h);
  const t0=await joinTeam(code,null,'teamD0');
  const t1=await joinTeam(code,null,'teamD1');
  check('D1 host ve los 2 equipos', /Equipo 1/.test(await bodyOf(h))&&/Equipo 2/.test(await bodyOf(h)));
  // Equipo 2 sale a inicio (ve la tarjeta) y cierra la pestaña: es el "dispositivo que se conectó antes".
  const ctx1=t1.context(); await t1.close();
  let t1b;
  t1b=await ctx1.newPage(); t1b.on('pageerror',e=>errs.push('teamD1 PAGEERR: '+e.message));
  await t1b.goto(URL+'/'); await t1b.waitForSelector('flt-semantics-placeholder',{state:'attached',timeout:30000});
  for(let i=0;i<10;i++){ await t1b.evaluate(()=>document.querySelector('flt-semantics-placeholder')?.click()); await sleep(700); if(await t1b.locator('flt-semantics').count()>0) break; }
  await sleep(2500);
  check('D2 equipo 2 en inicio ve la tarjeta de su partida', new RegExp('Partida en curso '+code).test(await bodyOf(t1b)));
  await t1b.close();
  const mc=await MongoClient.connect(process.env.MONGODB_URI);
  await mc.db().collection('matches').updateOne({roomCode:code},{$set:{updatedAt:new Date(Date.now()-16*60_000)}});
  await mc.close();
  const atHome=p=>new globalThis.URL(p.url()).pathname==='/';
  let msg='';
  for(let i=0;i<90&&!(atHome(h)&&atHome(t0));i++){ await sleep(1000); if(!msg) msg=(await bodyOf(h)).match(/La sala se canceló por inactividad/)?.[0]??''; }
  if(!msg) msg=(await bodyOf(t0)).match(/La sala se canceló por inactividad/)?.[0]??'';
  check('D3 el barrido manda a inicio al host y al equipo conectado', atHome(h)&&atHome(t0));
  check('D3 aviso "La sala se canceló por inactividad"', !!msg);
  await sleep(1500);
  check('D3 sin tarjeta en inicio de host y equipo conectado', !/Partida en curso/.test(await bodyOf(h))&&!/Partida en curso/.test(await bodyOf(t0)));
  const t1c=await ctx1.newPage(); t1c.on('pageerror',e=>errs.push('teamD1 PAGEERR: '+e.message));
  await t1c.goto(URL+'/'); await t1c.waitForSelector('flt-semantics-placeholder',{state:'attached',timeout:30000});
  for(let i=0;i<10;i++){ await t1c.evaluate(()=>document.querySelector('flt-semantics-placeholder')?.click()); await sleep(700); if(await t1c.locator('flt-semantics').count()>0) break; }
  await sleep(3000);
  const hb=await bodyOf(t1c);
  check('D4 el equipo que estaba desconectado ya no ve la tarjeta al abrir el inicio', /CREAR PARTIDA/.test(hb)&&!/Partida en curso/.test(hb));
  await snap(t1c,'D-home-limpio');
}

// ---- Escenario E: cambios 9 ----
async function startGame(host,teams,lists){
  for(const [i,t] of teams.entries()){ await importPlaylist(t,lists[i]); await t.getByRole('button',{name:'Estoy listo'}).click(); await sleep(1500); }
  await (await reveal(host,'button','Iniciar partida')).click(); await sleep(3000);
}
if(run('E')){
  const host=await open(URL+'/','hostE');
  const code=await createRoom(host);
  await openSections(host);
  await chip(host,'Trivia').click(); await sleep(900);
  check('E1 al elegir Trivia el objetivo de puntos pasa a 500', /Objetivo de puntos 500/.test(await bodyOf(host)));
  await chip(host,'Clásico').click(); await sleep(900);
  check('E1 al volver a Clásico el objetivo vuelve a 1000', /Objetivo de puntos 1000/.test(await bodyOf(host)));
  await chip(host,'Solo puntos').click(); await sleep(600);
  await step(host,'Objetivo de puntos','Menos',17); await sleep(600);
  check('E1 objetivo de puntos 150 (Solo puntos)', /Objetivo de puntos 150/.test(await bodyOf(host)));
  const teams=[await joinTeam(code,null,'teamE0'),await joinTeam(code,null,'teamE1')];
  const tb=teams[0].getByRole('textbox',{name:/Nombre del equipo/});
  for(let k=0;k<4&&!/Los Rockeros/.test(await bodyOf(host));k++){ await tb.click(); await tb.fill('Los Rockeros'); await sleep(400); await teams[0].keyboard.press('Enter'); await sleep(1500); }
  check('E2 el equipo cambia su nombre en el lobby y lo ven host y el otro equipo', /Los Rockeros/.test(await bodyOf(host))&&/Los Rockeros/.test(await bodyOf(teams[1])));
  await snap(teams[0],'E-rename');
  await startGame(host,teams,PL);
  // Mazo: orden de juego = deck.remaining desde el final. Playlists de 100 y 15: con 15 de la chica caben 45 sin 3 seguidas.
  const {MongoClient}=await import('mongodb');
  const mc=await MongoClient.connect(process.env.MONGODB_URI);
  const mt=await mc.db().collection('matches').findOne({roomCode:code}); await mc.close();
  const order=[...mt.deck.remaining].reverse().map(t=>t.title.split(' ')[0]).slice(0,40);
  const triple=order.findIndex((x,i)=>i>=2&&x===order[i-1]&&x===order[i-2]);
  check('E3 mazo mezclado: sin 3 seguidas de la misma playlist en las primeras 40 ('+order.join('').replace(/big/g,'B').replace(/small/g,'s')+')', triple===-1);
  const names=['Los Rockeros','Equipo 2'];
  const guides=[];
  const dismiss=async()=>{ for(const [pi,pg] of [host,...teams].entries()){ if(!(await vis(pg,'button','Entendido'))) continue;
    const tn=(await bodyOf(host)).match(/Turno (\d+)/); guides.push({who:pi,turn:tn?+tn[1]:0,text:await bodyOf(pg)});
    await pg.getByRole('button',{name:'Entendido'}).first().click({force:true,timeout:3000}).catch(()=>{}); await sleep(600);} };
  let over=false, autoOk=0, placeGuideTurn=0;
  for(let turn=1;turn<=3&&!over;turn++){
    const at=teams[(turn-1)%2];
    await dismiss();
    await (await reveal(host,'button','Reproducir canción')).click(); await sleep(1800);
    await startCountdown(host);
    await dismiss();
    const year=+((await bodyOf(host)).match(/Año: (\d{4})/)?.[1]??0);
    await host.getByRole('button',{name:'Sí',exact:true}).click(); await sleep(1800);
    if(turn<=2){
      const ab=await bodyOf(at);
      const ok=!(await vis(at,'button',/Colocar aquí/))&&new RegExp('\\b'+year+'\\b').test(ab)&&(await vis(at,'button','Adivinar Álbum'));
      if(ok) autoOk++;
      check('E4 t'+turn+': la 1.ª carta ('+year+') queda en la línea sin tocar «Colocar aquí» y pasa al bono', ok);
      if(turn===1) await snap(at,'E-auto-placed');
      await dismiss();
      await at.getByRole('button',{name:'Pasar'}).click(); await sleep(1500);
      await dismiss();
      await (await reveal(host,'button','Siguiente turno')).click(); await sleep(1800);
      continue;
    }
    // t3 (2.ª ronda): elegir hueco a mano; la guía de colocar aparece aquí.
    for(let k=0;k<4;k++){ await sleep(500); const g=await bodyOf(at); if(/«Antes» o «Después»/.test(g)&&await vis(at,'button','Entendido')){placeGuideTurn=turn; await snap(at,'E-place-guide');} await dismiss(); }
    const years=[...(await bodyOf(at)).matchAll(/\b(19\d\d|20\d\d)\b/g)].map(m=>+m[1]).filter(y=>y!==year);
    const sorted=[...new Set(years)].sort((a,c)=>a-c);
    let idx=sorted.findIndex(v=>v>=year), side='Antes'; if(idx===-1){idx=sorted.length-1;side='Después';}
    await at.getByRole('button',{name:new RegExp(String(sorted[idx]))}).first().click(); await sleep(900);
    await at.getByRole('button',{name:new RegExp(side)}).first().click(); await sleep(2000);
    over=await vis(host,'button','Volver al inicio');
    check('E6 al llegar a 150 pts la partida termina en ese momento (sin bono ni "Siguiente turno")', over&&!(await vis(at,'button','Adivinar Álbum')));
    check('E6 los equipos ven el fin de partida y el ganador', (await vis(teams[0],'button','Volver al inicio'))&&(await vis(teams[1],'button','Volver al inicio'))&&/Los Rockeros/.test(await bodyOf(teams[1])));
    await snap(host,'E-over');
  }
  check('E5 recorrido guiado: la guía de colocar sale en el 2.º turno del equipo (turno '+placeGuideTurn+')', placeGuideTurn===3);
  check('E5 la guía de colocar no salió en la 1.ª ronda', !guides.some(g=>g.turn<=2&&/«Antes» o «Después»/.test(g.text)));
}

// ---- Escenario F: cancelar una partida ya iniciada (cambios 9) ----
if(run('F')){
  const host=await open(URL+'/','hostF');
  const code=await createRoom(host);
  const teams=[await joinTeam(code,null,'teamF0'),await joinTeam(code,null,'teamF1')];
  await startGame(host,teams,PL);
  check('F1 partida iniciada', await vis(host,'button','Reproducir canción')||/Turno 1/.test(await bodyOf(host)));
  // Cierra el paso del recorrido guiado: su capa tapa el resto de la pantalla.
  if(await vis(host,'button','Entendido')){ await host.getByRole('button',{name:'Entendido'}).first().click({force:true}); await sleep(800); }
  await (await reveal(host,'button',/Cancelar partida/)).click(); await sleep(900);
  check('F2 pide confirmación', /¿Cancelar la partida\?/.test(await bodyOf(host)));
  await snap(host,'F-confirm');
  await host.getByRole('alertdialog').getByRole('button',{name:'Volver'}).click(); await sleep(1500);
  check('F2 «Volver» no cancela', new globalThis.URL(host.url()).pathname!=='/'&&/Turno 1/.test(await bodyOf(host)));
  await (await reveal(host,'button',/Cancelar partida/)).click(); await sleep(900);
  await host.getByRole('alertdialog').getByRole('button',{name:'Cancelar partida'}).click(); await sleep(3000);
  const atHome=p=>new globalThis.URL(p.url()).pathname==='/';
  check('F3 host y equipos vuelven a inicio', atHome(host)&&atHome(teams[0])&&atHome(teams[1]));
  check('F3 sin tarjeta "Partida en curso" en el host', !/Partida en curso/.test(await bodyOf(host)));
}

// ---- Escenario G: cambios 10 (partida completa a 3 cartas y 150 pts con las playlists de skipss43 en ambos equipos) ----
// Agrega al jugador registrado con el buscador (sin semántica: con ella Flutter web vacía el campo al llegar resultados).
async function addRegistered(t,q){
  for(let k=0;k<4&&!/15 canciones/.test(await bodyOf(t));k++){
    await t.reload(); await t.waitForTimeout(6000+k*2000);
    await t.mouse.click(200,283); await sleep(500); await t.keyboard.type(q,{delay:80}); await sleep(2500);
    for(let i=0;i<10;i++){ await t.evaluate(()=>document.querySelector('flt-semantics-placeholder')?.click()); await sleep(700); if(await t.locator('flt-semantics').count()>0) break; }
    await sleep(800); await t.getByText(q).first().click({timeout:5000}).catch(()=>{}); await sleep(2500);
  }
}
// Botón `name` en la misma fila (geometría) que el n-ésimo texto que cumple `re`.
async function btnNear(p,re,name,n=0){
  const tb=await p.getByText(re).nth(n).boundingBox(); let best=null,bd=1e9;
  for(const x of await p.getByRole('button',{name}).all()){ const bb=await x.boundingBox(); if(!bb||!tb) continue;
    const d=Math.abs(bb.y+bb.height/2-(tb.y+tb.height/2)); if(d<bd){bd=d;best=x;} }
  return best;
}
const colaOf=async p=>+((await bodyOf(p)).match(/Canciones en la cola: (\d+)/)?.[1]??-1);
if(run('G')){
  const host=await open(URL+'/','hostG');
  const code=await createRoom(host);
  await openSections(host);
  await step(host,'Objetivo de cartas','Menos',7);
  await step(host,'Objetivo de puntos','Menos',17); await sleep(600);
  const lob=await bodyOf(host);
  check('G0 ajustes: 3 cartas y 150 puntos', /Objetivo de cartas 3/.test(lob)&&/Objetivo de puntos 150/.test(lob));
  const teams=[await joinTeam(code,null,'teamG0'),await joinTeam(code,null,'teamG1')];
  for(const t of teams){ await addRegistered(t,'skipss43'); const b=await bodyOf(t); 
    check('G0 '+t.tag+': skipss43 agregado con sus 2 playlists', /97 canciones|100 canciones/.test(b)&&/15 canciones/.test(b));
    await t.getByRole('button',{name:'Estoy listo'}).click(); await sleep(1500); }
  await (await reveal(host,'button','Iniciar partida')).click(); await sleep(3000);
  const dismiss=async()=>{ for(const pg of [host,...teams]){ if(!(await vis(pg,'button','Entendido'))) continue;
    await pg.getByRole('button',{name:'Entendido'}).first().click({force:true,timeout:3000}).catch(()=>{}); await sleep(600);} };
  const NM=['Equipo 1','Equipo 2'];
  let over=false, played=0;
  for(let turn=1;turn<=14&&!over;turn++){
    await dismiss();
    const bh0=await bodyOf(host);
    const ai=/Turno \d+: Equipo 1/.test(bh0)?0:1, at=teams[ai];
    // G4: sin fichas el Skip está deshabilitado (turno 2: Equipo 2 aún no gana fichas).
    if(turn===2){
      const bt=await bodyOf(at);
      check('G4 sin fichas: «Skip (sin fichas)» deshabilitado y sin opción de pagar con puntos', /Skip \(sin fichas\)[^\n]*\[disabled\]/.test(bt)&&!/pts \(sin fichas\)/.test(bt));
      // G3: el host quita y agrega playlists en plena partida; la cola de canciones cambia.
      await (await reveal(host,'button','Playlists')).click(); await sleep(1500);
      const q0=await colaOf(host);
      await (await btnNear(host,/^15 canciones$/,'Quitar playlist',0)).click(); await sleep(1500);
      const q1=await colaOf(host);
      await (await btnNear(host,/^15 canciones$/,'Quitar playlist',0)).click(); await sleep(1500);
      const q2=await colaOf(host);
      check('G3 quitar la playlist chica de un equipo no cambia la cola (el otro la tiene) y de ambos la reduce ('+q0+' → '+q1+' → '+q2+')', q0>0&&q1===q0&&q2<q1);
      await snap(host,'G-playlists-removed');
      const tb=host.getByRole('textbox',{name:/Link de la playlist del nuevo jugador/}).last();
      await tb.click(); await tb.fill(PL[1]); await sleep(500); await host.keyboard.press('Enter');
      let q3=q2; for(let k=0;k<30&&q3<=q2;k++){ await sleep(1000); q3=await colaOf(host); }
      check('G3 agregar la playlist de nuevo (link) la devuelve a la cola ('+q2+' → '+q3+')', q3>q2);
      const tb2=await bodyOf(teams[1]);
      check('G3 el equipo sigue en la partida (sin errores) tras el cambio', /Turno \d+/.test(tb2)||/Es tu turno|Turno de/.test(tb2));
      await host.getByRole('button',{name:'Listo'}).click(); await sleep(1200);
    }
    await (await reveal(host,'button','Reproducir canción')).click(); await sleep(1500);
    // G2: con ficha, el skip con el modal abierto lo cierra y vuelve «Reproducir canción» con otra canción.
    const sk=at.getByRole('button',{name:/Skip \(usa 1 ficha\)/});
    if(!over&&await sk.isVisible().catch(()=>false)&&!results.some(r=>r.includes('G2'))){
      const y0=(await bodyOf(host)).match(/Año: (\d{4})/)?.[1], c0=coinsOf(await bodyOf(at));
      check('G1 al abrir el modal no hay botón «Iniciar cuenta regresiva»', !(await vis(host,'button','Iniciar cuenta regresiva')));
      await sk.click(); await sleep(2500);
      const hb=await bodyOf(host), c1=coinsOf(await bodyOf(at));
      check('G2 skip con el modal abierto: el modal se cierra y vuelve «Reproducir canción»', !/Reproduce la canción/.test(hb)&&await vis(host,'button','Reproducir canción'));
      check('G2 skip: canción nueva (año '+y0+' → '+hb.match(/Año: (\d{4})/)?.[1]+'), gasta 1 ficha '+JSON.stringify(c0)+' → '+JSON.stringify(c1), c0&&c1&&c1[0]===c0[0]-1&&scoreOf(await bodyOf(at),NM[ai])!==null);
      await snap(host,'G-after-skip');
      await host.getByRole('button',{name:'Reproducir canción'}).click(); await sleep(1500);
    }
    const [ms,hidden,dur]=await startCountdown(host);
    if(turn===1) check('G1 «Iniciar cuenta regresiva» oculto al abrir y sale al terminar el preview ('+dur+' ms), no por el respaldo de 60 s ('+ms+' ms)', hidden&&dur>0&&ms>=dur&&ms<55000);
    await dismiss();
    const year=+((await bodyOf(host)).match(/Año: (\d{4})/)?.[1]??0);
    await host.getByRole('button',{name:'Sí',exact:true}).click(); await sleep(2000);
    await dismiss();
    if(/Elige dónde va/.test(await bodyOf(at))){
      // El equipo no ve la canción en juego: todos los años del cuerpo son de su línea (un año igual también vale).
      const years=[...(await bodyOf(at)).matchAll(/\b(19\d\d|20\d\d)\b/g)].map(m=>+m[1]);
      const sorted=[...new Set(years)].sort((a,c)=>a-c);
      let idx=sorted.findIndex(v=>v>=year), side='Antes'; if(idx===-1){idx=sorted.length-1;side='Después';}
      if(sorted.length){ await at.getByRole('button',{name:new RegExp(String(sorted[idx]))}).first().click().catch(()=>{}); await sleep(900);
        await at.getByRole('button',{name:new RegExp(side)}).first().click().catch(()=>{}); await sleep(2000); }
    }
    played++;
    over=await vis(host,'button','Volver al inicio'); if(over) break;
    await dismiss();
    if(await vis(at,'button','Pasar')){ await at.getByRole('button',{name:'Pasar'}).click(); await sleep(1500); }
    if(await vis(host,'button',/Nadie roba/)){ await host.getByRole('button',{name:/Nadie roba/}).click(); await sleep(1500); }
    over=await vis(host,'button','Volver al inicio'); if(over) break;
    await dismiss();
    if(await vis(host,'button','Siguiente turno')){ await (await reveal(host,'button','Siguiente turno')).click(); await sleep(1800); }
  }
  await snap(host,'G-over');
  check('G5 partida completa: termina con un ganador ('+played+' turnos)', over&&(await vis(teams[0],'button','Volver al inicio'))&&(await vis(teams[1],'button','Volver al inicio')));
  check('G2 el skip con ficha se probó', results.some(r=>r.startsWith('PASS G2')));
}

// ---- Partida (CLASSIC o TRIVIA) ----
async function game(mode){
  const T=mode==='TRIVIA', P=T?'C':'B';
  const host=await open(URL+'/','host'+mode);
  await burst(host,P+'0home',2500);
  const code=await createRoom(host);
  const SECS=T?10:(process.env.STORE==='1'?30:20); // Clásica: margen para el paso guiado + calificar antes de que venza
  await setupSettings(host,{trivia:T,cards:T?2:3,secs:SECS});
  if(!T){ await host.getByRole('switch',{name:/Pasar el host/}).click(); await sleep(800); check(P+' lobby: switch "Pasar el host" activado', /Pasar el host[^\n]*\[checked\]|checked[^\n]*Pasar el host/.test(await bodyOf(host))); } // Clásica: sin host fijo
  const lob=await bodyOf(host);
  check(P+' ajustes aplicados en lobby (cartas '+(T?2:3)+', '+SECS+' s'+(T?', Trivia':'')+')', new RegExp('Objetivo de cartas '+(T?2:3)).test(lob)&&new RegExp('Segundos por turno '+SECS).test(lob)&&(!T||/Trivia: sin turnos fijos/.test(lob)));
  const names=[null,'Los Punks'];
  const teams=[]; for(const [i,n] of names.entries()) teams.push(await joinTeam(code,n,P+'team'+i));
  const NM=['Equipo 1','Los Punks'];
  for(const [i,t] of teams.entries()){
    await importPlaylist(t,PL[i]);
    await t.getByRole('button',{name:'Estoy listo'}).click(); await sleep(1500);
  }
  await snap(host,P+'-hostlobby-ready');
  await (await reveal(host,'button','Iniciar partida')).click(); await sleep(3000);

  const shots=new Set(); const shot=async(p,n)=>{if(!shots.has(n)){shots.add(n);await p.screenshot({path:'shot-'+P+'-'+n+'.png'});}};
  const ctx={year:null,grade:null,stealN:0,skipDone:false,expiryDone:false,unaffordDone:false,buzzN:0,rounds:0,buzzer:-1,preScore:null,lastTurn:0,bonusN:0};
  const plan=turn=>{ // nota por turno (CLASSIC): t1 No (nadie roba), t2 Sí, t3 No (robo aprobado), t4 No (ventana expira), t6 No (robo rechazado), resto Sí
    if(T) return turn===3?'No':'Sí'; // t2 es la ronda donde nadie responde
    return ({1:'No',3:'No',4:'No',6:'No'})[turn]||'Sí';
  };
  let over=false;
  for(let it=0;it<400&&!over;it++){
    await sleep(900);
    // ---- recorrido guiado: cada paso se lee y se cierra antes de seguir jugando
    let guided=false;
    for(const [pi,pg] of [host,...teams].entries()){
      if(!(await vis(pg,'button','Entendido'))) continue;
      const gb=await bodyOf(pg), hb0=await bodyOf(host);
      // La guía de colocar sale en la 2.ª ronda a propósito: la 1.ª carta se coloca sola (cambios 9).
      const tn=hb0.match(/Turno (\d+)/); if(tn&&+tn[1]>2&&!/«Antes» o «Después»|coloca la canción por año/.test(gb)) ctx.tourLate=true;
      if(pi===0) ctx.tourHost=true; else ctx.tourTeam=true;
      await shot(pg,'guide-'+(pi===0?'host':'team'));
      const paused=pi===0&&/empiezan a correr/.test(gb);
      if(paused) ctx.pausedN=(ctx.pausedN||0)+1;
      if(paused&&!ctx.pauseChecked) check(P+' recorrido: el timer del host no corre mientras ve el paso', !/\b\d{1,2}s\b/.test(hb0));
      // El paso puede cerrarse solo si el juego avanzó mientras tanto.
      await pg.getByRole('button',{name:'Entendido'}).first().click({force:true,timeout:3000}).catch(()=>{}); guided=true; await sleep(600);
      if(paused&&!ctx.pauseChecked){ ctx.pauseChecked=true; check(P+' recorrido: «Entendido» arranca el timer', /\b\d{1,2}s\b/.test(await bodyOf(host))); }
    }
    if(guided) continue;
    const bh=await bodyOf(host);
    // ---- pasar el host: la canción queda tapada hasta que alguien recibe el celular
    if(await vis(host,'button',/Ya tengo el celular/)){
      ctx.passN=(ctx.passN||0)+1;
      if(ctx.passN===1) check(P+' pasar el host: la pantalla tapa la siguiente canción', /Pasa el celular del host/.test(bh)&&!/Año: \d{4}/.test(bh)&&!(await vis(host,'button','Reproducir canción')));
      await host.getByRole('button',{name:/Ya tengo el celular/}).click(); await sleep(900); continue;
    }
    if(await vis(host,'button','Volver al inicio')){
      over=true; await snap(host,P+'-host-over'); await snap(teams[0],P+'-t0-over');
      check(P+' fin de partida en host y equipos', (await vis(teams[0],'button','Volver al inicio'))&&(await vis(teams[1],'button','Volver al inicio')));
      break;
    }
    const tm=bh.match(/Turno (\d+): ([^"\n]+?)( \d+s)?(["\n]|$)/);
    const turn=tm?+tm[1]:ctx.lastTurn; if(tm) ctx.lastTurn=turn;
    const active=tm?(tm[2].trim().startsWith('Equipo 1')?0:1):(ctx.buzzer>=0?ctx.buzzer:0);
    const at=teams[active], other=teams[1-active];
    // ---- ventana de robo
    if(await vis(host,'button',/Nadie roba/)){
      const bo=await bodyOf(other);
      if(T&&ctx.preScore!==null&&!ctx.penaltyChecked){ctx.penaltyChecked=true; const sa=scoreOf(await bodyOf(at),NM[active]); check(P+' trivia: quien falla pierde 25 puntos ('+ctx.preScore+' → '+sa+')', sa===ctx.preScore-25);}
      if(ctx.stealN===0){
        check(P+' cuenta atrás "Robo: Ns" visible en host y equipo no activo', /Robo: \d+s/.test(await bodyOf(host))&&/Robo: \d+s/.test(bo));
      }
      check(P+' t'+turn+': el equipo activo no ve el botón de robar', !(await vis(at,'button',/ROBAR/i)));
      check(P+' t'+turn+': ventana de robo oculta el año a los equipos', !/Año: \d{4}/.test(bo));
      const steal=other.getByRole('button',{name:/ROBAR/i}).first();
      const coins=coinsOf(bo);
      const sc=scoreOf(bo,NM[1-active]);
      const wantExpire=!T&&turn===4&&!ctx.expiryDone;
      const wantSteal=!T&&(turn===3||turn===6);
      if(coins&&coins[0]===0&&!ctx.unaffordDone){
        ctx.unaffordDone=true;
        check(P+' sin fichas: botón de robo deshabilitado y aviso', /ROBAR! \(−1 ficha\)[^\n]*\[disabled\]/.test(bo)&&/Necesitas una ficha de skip para robar/.test(bo));
      }
      if(wantExpire){
        ctx.expiryDone=true; const t0=Date.now();
        let gone=false; while(Date.now()-t0<12000){await sleep(400); if(!(await vis(host,'button',/Nadie roba/))){gone=true;break;}}
        const dt=Date.now()-t0;
        check(P+' ventana de robo expira sola (~5 s) y avanza (tardó '+dt+' ms)', gone&&dt<9000);
        log.push('t'+turn+': ventana de robo expiró sola en '+dt+' ms'); continue;
      }
      if(wantSteal){
        const before=sc; await steal.click({force:true,timeout:3000}); await sleep(1500);
        const bn=await bodyOf(other), sc2=scoreOf(bn,NM[1-active]), coins2=coinsOf(bn);
        check(P+' t'+turn+': robar gasta 1 ficha y no puntos: fichas '+JSON.stringify(coins)+' → '+JSON.stringify(coins2)+', pts '+before+' → '+sc2, coins&&coins2&&coins2[0]===coins[0]-1&&coins2[1]===coins[1]+1&&sc2===before);
        await shot(host,'steal-grading'); await shot(other,'stealing');
        const approve=turn===3; ctx.stealN++;
        const cardsBefore=(await bodyOf(other)).match(/(\d+)\/\d+ cartas/g);
        await host.getByRole('button',{name:approve?'Aprobar':'Rechazar'}).click(); log.push('t'+turn+': robo '+(approve?'APROBADO':'RECHAZADO'));
        ctx.stealApproved=approve; ctx.thief=1-active; await sleep(1500);
        if(approve){
          // colocación del ladrón: el equipo activo NO coloca
          const bth=await bodyOf(other);
          check(P+' robo aprobado: el ladrón recibe la colocación (Antes/Después)', /Coloca la carta robada/.test(bth));
          check(P+' robo aprobado: el equipo original no coloca', !(await vis(at,'button',/Colocar aquí/))&&/colocando la carta robada/.test(await bodyOf(at)));
        } else {
          const sc3=scoreOf(await bodyOf(other),NM[1-active]);
          check(P+' robo rechazado: ladrón solo pierde la penalización (→ '+sc3+')', sc3!==null&&before!==null&&sc3===before-25);
        }
        continue;
      }
      ctx.stealN++; await host.getByRole('button',{name:/Nadie roba/}).click({timeout:2500}).catch(()=>{}); log.push('t'+turn+': nadie roba'); await sleep(1200); continue;
    }
    // ---- reproducir canción (inicio de turno)
    if(await vis(host,'button','Reproducir canción')){
      const ym=bh.match(/Año: (\d{4})/);
      if(ym) ctx.year=+ym[1];
      if(!T&&!ctx.skipDone&&turn===4){ // el equipo con ficha (ganó "Sí" en t2) usa skip gratis
        const sk=at.getByRole('button',{name:/Skip \(usa 1 ficha\)/});
        if(await sk.isVisible().catch(()=>false)){
          const b0=await bodyOf(at);
          await sk.click(); ctx.skipDone=true; log.push('t4: skip con ficha'); await sleep(1800);
          const b1=await bodyOf(at);
          const c0=coinsOf(b0), c1=coinsOf(b1);
          check(P+' skip con ficha: sin penalización, ficha consumida y contada como usada '+JSON.stringify(c0)+' → '+JSON.stringify(c1), c0&&c1&&c0[0]>0&&c1[0]===c0[0]-1&&c1[1]===c0[1]+1&&scoreOf(b1,NM[active])===scoreOf(b0,NM[active]));
          continue;
        } else { check(P+' t4: el equipo con "Sí" previo tiene ficha de skip', false); ctx.skipDone=true; }
      }
      if(T&&ctx.skipKeep){ // tras el skip el turno sigue siendo del mismo equipo: solo se reproduce y se cierra el audio
        ctx.skipKeep=false; await host.getByRole('button',{name:'Reproducir canción'}).click(); await sleep(1800);
        await startCountdown(host); log.push('trivia: canción nueva tras skip, mismo turno'); continue;
      }
      await host.getByRole('button',{name:'Reproducir canción'}).click(); await sleep(1800);
      if(T){
        ctx.rounds++;
        const both=async()=>(await vis(teams[0],'button',/RESPONDER/))&&(await vis(teams[1],'button',/RESPONDER/));
        if(ctx.rounds===1){ // ronda 1: se pulsa DESPUÉS de cerrar el audio (estado TRIVIA_BUZZ)
          await startCountdown(host);
          check(P+' tras cerrar el audio: ambos ven "¡RESPONDER!" y el host "Nadie responde"', (await both())&&(await vis(host,'button',/Nadie responde/)));
        } else if(ctx.rounds===2){ // ronda 2: nadie pulsa, el host pasa
          await startCountdown(host);
          check(P+' ronda sin respuesta: ambos ven "¡RESPONDER!" tras cerrar el audio', await both());
          await host.getByRole('button',{name:/Nadie responde/}).click(); await sleep(1800);
          check(P+' "Nadie responde" avanza a una ronda nueva sin turno asignado', (await vis(host,'button','Reproducir canción'))&&!/Turno \d+: /.test(await bodyOf(host)));
          continue;
        }
        const [b0,b1]=await Promise.all(teams.map(bodyOf));
        const v0=await vis(teams[0],'button',/RESPONDER/), v1=await vis(teams[1],'button',/RESPONDER/);
        check(P+' ronda '+(ctx.buzzN+1)+': "¡RESPONDER!" visible para ambos equipos', v0&&v1);
        await shot(teams[0],'buzz-t0'); await shot(host,'host-trivia');
        const first=ctx.buzzN%2===0?1:0; // alterna: el primero que pulsa se lleva el turno
        if(ctx.rounds===3) ctx.preScore=scoreOf(await bodyOf(teams[first]),NM[first]); // ronda que se califica No: debe perder 25
        ctx.buzzN++; ctx.buzzer=first;
        await teams[first].getByRole('button',{name:/RESPONDER/}).click({force:true}); await sleep(120);
        await teams[1-first].getByRole('button',{name:/RESPONDER/}).click({force:true,timeout:1500}).catch(()=>{});
        await sleep(1800);
        const hb=await bodyOf(host);
        check(P+' ronda '+ctx.buzzN+': toma el turno el primero en pulsar ('+NM[first]+')', new RegExp('Turno \\d+: '+NM[first]).test(hb));
        check(P+' ronda '+ctx.buzzN+': el otro equipo ve que no es su turno', new RegExp('Turno de '+NM[first]).test(await bodyOf(teams[1-first])));
        check(P+' ronda '+ctx.buzzN+': el modal del host se cierra solo y aparece la calificación', await vis(host,'button','Sí')&&(await host.locator('iframe').count())===0);
        if(ctx.rounds===4){ // quien tiene el turno y una ficha usa skip: conserva el turno y los demás no pueden pulsar
          const sk=teams[first].getByRole('button',{name:/Skip \(usa 1 ficha\)/});
          if(await sk.isVisible().catch(()=>false)){
            await sk.click(); await sleep(1800);
            const hb2=await bodyOf(host);
            check(P+' skip en Trivia conserva el turno de '+NM[first], new RegExp('Turno \\d+: '+NM[first]).test(hb2)&&(await vis(host,'button','Reproducir canción'))&&!(await vis(teams[1-first],'button',/RESPONDER/)));
            ctx.skipKeep=true;
          } else check(P+' skip en Trivia: el equipo con ficha ve "Skip (usa 1 ficha)"', false);
        }
        continue;
      }
      await startCountdown(host);
      check(P+' cerrar modal: iframe destruido (t'+turn+')', (await host.locator('iframe').count())===0);
      continue;
    }
    // ---- calificación del host
    const yesBtn=host.getByRole('button',{name:'Sí',exact:true});
    if(await yesBtn.isVisible().catch(()=>false)&&await yesBtn.isEnabled().catch(()=>false)){
      const g=plan(turn); ctx.grade=g; await shot(host,'grade-btns');
      // Tras "No" se abre la ventana de robo de 5 s: se vuelve rápido al bucle para alcanzar a robar.
      await host.getByRole('button',{name:g,exact:true}).click(); log.push('t'+turn+': host califica '+g); await sleep(g==='No'?100:1500); continue;
    }
    // ---- colocación (turno normal o ladrón)
    const [b0,b1]=await Promise.all(teams.map(bodyOf));
    let placer=-1;
    if(/Coloca la carta robada/.test(b0)) placer=0; else if(/Coloca la carta robada/.test(b1)) placer=1;
    else if(/Elige dónde va/.test(b0)) placer=0; else if(/Elige dónde va/.test(b1)) placer=1;
    if(placer>=0){
      const pt=teams[placer], pb=placer===0?b0:b1, y=ctx.year;
      await shot(pt,'placement');
      check(P+' t'+turn+': el equipo que no coloca no ve "Colocar aquí"', !(await vis(teams[1-placer],'button',/Colocar aquí/)));
      const years=[...pb.matchAll(/\b(19\d\d|20\d\d)\b/g)].map(m=>+m[1]);
      log.push('t'+turn+': colocación '+NM[placer]+' y='+y+' línea='+JSON.stringify(years));
      if(!years.length){ await pt.getByRole('button',{name:/Colocar aquí/}).first().click(); await sleep(1500); continue; }
      const sorted=[...years].sort((a,c)=>a-c);
      let idx=sorted.findIndex(v=>v>=y), side='Antes'; if(idx===-1){idx=sorted.length-1;side='Después';}
      const card=pt.getByRole('button',{name:new RegExp(String(sorted[idx]))}).first();
      await card.click(); await sleep(900);
      if(!shots.has('arrows')){shots.add('arrows');
        const bA=await pt.getByRole('button',{name:/Antes/}).first().boundingBox(), bD=await pt.getByRole('button',{name:/Después/}).first().boundingBox(), bC=await card.boundingBox();
        check(P+' flechas: "Antes" a la izquierda y "Después" a la derecha de la tarjeta', bA&&bD&&bC&&bA.x+bA.width/2<bC.x+bC.width/2&&bD.x+bD.width/2>bC.x+bC.width/2);}
      await burst(pt,P+'1place'+turn,1800,()=>pt.getByRole('button',{name:new RegExp(side)}).first().click()); continue;
    }
    // ---- bono
    const act=teams[active];
    if(await vis(act,'button','Adivinar Álbum')){ await act.getByRole('button',{name:'Adivinar Álbum'}).click(); log.push('bono: intento'); await sleep(1200); continue; }
    if(await vis(host,'button','Aprobar')){ await host.getByRole('button',{name:'Aprobar'}).click(); log.push('bono aprobado'); await sleep(1200); continue; }
    // ---- resumen
    if(await vis(host,'button','Siguiente turno')){
      await shot(host,'summary');
      const sb=await bodyOf(teams[0]);
      if(ctx.grade==='Sí'&&!ctx.tokenMsg&&/ficha de skip/.test(sb+await bodyOf(teams[1]))){ctx.tokenMsg=true; check(P+' resumen tras "Sí" anuncia la ficha de skip', true);
        check(P+' moneda de skip visible en el marcador de todos (host incluido)', /Fichas de skip: 1/.test(await bodyOf(host))&&/Fichas de skip: 1/.test(sb));}
      if(ctx.stealApproved&&/robó/.test(sb)){ ctx.stealApproved=false; check(P+' resumen del robo aprobado indica colocación/carta', /robó y colocó (bien|mal)|robó la canción/.test(sb)); }
      await host.getByRole('button',{name:'Siguiente turno'}).click(); log.push('siguiente'); ctx.buzzer=-1; continue;
    }
  }
  check(P+' la partida terminó (cartas objetivo alcanzadas)', over);
  check(P+' recorrido guiado: host y equipos ven pasos en la 1.ª ronda', ctx.tourHost&&ctx.tourTeam);
  check(P+' recorrido guiado: sin pasos desde la ronda 2', !ctx.tourLate);
  check(P+' recorrido: timer pausado comprobado', !!ctx.pauseChecked);
  if(!T) check(P+' recorrido: los 2 turnos de la 1.ª ronda esperan al host ('+ctx.pausedN+')', (ctx.pausedN||0)>=2);
  if(!T) check(P+' pasar el host: tapa la canción en cada turno ('+ctx.passN+')', (ctx.passN||0)>=4);
  console.log('--- LOG '+mode+'\n'+log.splice(0).join('\n'));
}
if(run('B')) await game('CLASSIC');
if(run('C')) await game('TRIVIA');
}catch(e){console.log('ERR',e.stack||e.message); results.push('FAIL excepción: '+e.message);
  for(const p of pages.slice(-3)){ await p.screenshot({path:'err-'+p.tag+'.png'}).catch(()=>{}); console.log('--- '+p.tag+'\n'+(await bodyOf(p)).slice(0,1500)); }}
check('8 cero errores de consola', errs.length===0);
console.log(results.join('\n'));console.log('ERRS',errs.slice(0,10));
await b.close();process.exit(0);
