'use strict';
/* Catalogue source: theBowja/genshin-db-dist, MIT library. Pinned revision.
   The compressed data is decoded as JSON; upstream JavaScript is never executed. */
(() => {
const revision='db37a96e1dac3f56d0e6f015c4ff4f87c25577cd';
const version='5.2.15';
const cacheName='teyvat-catalog-'+revision;
const roots=[`https://cdn.jsdelivr.net/gh/theBowja/genshin-db-dist@${revision}/data/scripts/`,`https://raw.githubusercontent.com/theBowja/genshin-db-dist/${revision}/data/scripts/`];
const folders=['characters','weapons','artifacts','materials','talents','constellations','domains','foods','geographies'];
const known=Object.keys(catalog);
const pending=new Map();
const datasets=new Map();
const specialIds={aether:'traveler',lumine:'traveler',yunjin:'yun_jin',kukishinobu:'kuki_shinobu'};
const elementNames=['Pyro','Hydro','Cryo','Electro','Anemo','Geo','Dendro'];
const states={};
const rootsByFolder={characters:'characterCatalog',weapons:'weaponCatalog',artifacts:'artifactCatalog',materials:'materialCatalog'};
const create=(tag,txt,cls)=>{const n=document.createElement(tag);if(txt!==undefined)n.textContent=String(txt);if(cls)n.className=cls;return n};
const normalize=s=>String(s??'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().trim();
const personalId=k=>specialIds[k]||k;
const spoiler=()=>profile?.spoiler_mode!==false;
const owned=id=>rows.some(r=>r.character_id===id);
function action(text,fn,cls='secondary'){const b=create('button',text,cls);b.type='button';b.addEventListener('click',fn);return b}
function urlFor(folder,root){return root+'spanish-'+folder+'.js'}
async function decode(text,folder){
  const match=text.match(/["'](H4sI[A-Za-z0-9+/=]+)["']/);
  if(!match)throw new Error('El archivo no contiene el catálogo comprimido esperado.');
  if(typeof DecompressionStream!=='function')throw new Error('Este navegador necesita una versión más reciente para descomprimir el catálogo.');
  const bytes=Uint8Array.from(atob(match[1]),c=>c.charCodeAt(0));
  const json=await new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))).json();
  const language=Object.keys(json.data||{}).find(k=>k.toLowerCase()==='spanish');
  const data=json.data?.[language]?.[folder];
  if(!data||typeof data!=='object'||!Object.keys(data).length)throw new Error('No se encontraron los datos en español.');
  return {data,images:json.image?.[folder]||{},stats:json.stats?.[folder]||{},curve:json.curve?.[folder]||{}};
}
async function load(folder){
  if(!folders.includes(folder))throw new Error('Catálogo desconocido');
  if(datasets.has(folder))return datasets.get(folder);
  if(pending.has(folder))return pending.get(folder);
  const task=(async()=>{
    let cache=null;try{if('caches'in window)cache=await caches.open(cacheName)}catch{}
    for(const root of roots){const url=urlFor(folder,root);try{const hit=await cache?.match(url);if(hit){const result=await decode(await hit.text(),folder);datasets.set(folder,result);return result}}catch{try{await cache?.delete(url)}catch{}}}
    let last;
    for(const root of roots){const url=urlFor(folder,root);try{
      const res=await fetch(url,{credentials:'omit',referrerPolicy:'no-referrer',signal:typeof AbortSignal.timeout==='function'?AbortSignal.timeout(25000):undefined});
      if(!res.ok)throw new Error('HTTP '+res.status);
      const text=await res.text();const result=await decode(text,folder);
      try{await cache?.put(url,new Response(text,{headers:{'Content-Type':'text/plain'}}))}catch{}
      datasets.set(folder,result);return result;
    }catch(e){last=e}}
    throw new Error('No se pudo cargar el catálogo. '+(last?.message||'Comprueba tu conexión.'));
  })();pending.set(folder,task);try{return await task}finally{pending.delete(folder)}
}
function records(folder,ds){return Object.entries(ds.data).filter(([k,v])=>v&&typeof v.name==='string').map(([key,v])=>({key,...v,images:v.images||ds.images[key]||{}})).sort((a,b)=>a.name.localeCompare(b.name,'es'))}
function imageFor(r,folder){
  const im=r.images||{};let uri=im.mihoyo_icon||im['hoyowiki_icon']||im['hoyolab-avatar']||im.image||im.icon||im.mihoyo_flower||im.mihoyo_plume||im.flower;
  if(folder==='characters'&&typeof uri!=='string'&&im.filename_icon)uri='https://upload-os-bbs.mihoyo.com/game_record/genshin/character_icon/'+im.filename_icon+'.png';
  if(typeof uri!=='string'||!/^https:\/\//i.test(uri))return null;
  try{const u=new URL(uri);if(!/(^|\.)(mihoyo\.com|hoyolab\.com|hoyoverse\.com|wikia\.nocookie\.net)$/.test(u.hostname))return null;return u.href}catch{return null}
}
function picture(r,folder){const url=imageFor(r,folder);if(!url)return null;const im=create('img');im.src=url;im.alt='';im.loading='lazy';im.referrerPolicy='no-referrer';im.addEventListener('error',()=>im.remove(),{once:true});return im}
function stars(r){return Array.isArray(r.rarityList)?r.rarityList.map(n=>n+'★').join(' / '):Number.isInteger(+r.rarity)&&+r.rarity>0&&+r.rarity<=5?'★'.repeat(+r.rarity):''}
function category(r,folder){return folder==='characters'?r.elementText||'Sin elemento fijo':folder==='weapons'?r.weaponText||'':folder==='materials'?r.typeText||'':Array.isArray(r.rarityList)?r.rarityList.map(n=>n+'★').join(' / '):''}
function sourceNote(host){const p=create('p',undefined,'catalog-source');p.append('Fuente: ');const a=create('a','genshin-db '+version);a.href='https://github.com/theBowja/genshin-db-dist/tree/'+revision;a.target='_blank';a.rel='noopener noreferrer';p.append(a,' · Datos de juego e imágenes de sus titulares.');host.append(p)}
function populateSelect(reveal=false,includeId=null){
  const sel=cf.elements.character_id,previous=sel.value;
  const entries=Object.entries(catalog).filter(([id])=>!spoiler()||reveal||known.includes(id)||owned(id)||id===previous||id===includeId);
  sel.replaceChildren();option(sel,'','Seleccionar…');
  entries.sort((a,b)=>a[1][0].localeCompare(b[1][0],'es')).forEach(([id,[name]])=>option(sel,id,name));
  if(previous&&!Array.from(sel.options).some(o=>o.value===previous))option(sel,previous,catalog[previous]?.[0]||previous);
  sel.value=previous;
  if($('characterDialog').open)paintCharacterMatches();
}
function integrateCharacters(list){
  for(const r of list){const id=personalId(r.key);if(id==='traveler')continue;if(!Object.hasOwn(catalog,id))catalog[id]=[r.name,r.elementText||''];}
  populateSelect(false);
}
function chooseCharacter(r){
  if(!user||!loaded||busy)return;
  if(cDirty&&!confirm('¿Descartar los cambios sin guardar de la ficha actual?'))return;
  const id=personalId(r.key),row=rows.find(x=>x.character_id===id);
  if(!Object.hasOwn(catalog,id))catalog[id]=[r.name,r.elementText||''];
  switchCharacters(false);fillCharacter(row||null);populateSelect(false,id);cf.elements.character_id.value=id;
  if(!row){cf.elements.element.value=id==='traveler'?'Geo':r.elementText||'';if(id==='traveler')cf.elements.nickname.value='Haru';cDirty=true}
  showCharacterEditor();
}
function switchCharacters(all){$('ownedPanel').hidden=all;$('characterCatalog').hidden=!all;$('showOwned').className=all?'secondary':'';$('showCatalog').className=all?'':'secondary';$('showOwned').setAttribute('aria-pressed',String(!all));$('showCatalog').setAttribute('aria-pressed',String(all));if(all)openFolder('characters');else populateSelect(false)}
function addField(parent,title,value){if(value===undefined||value===null||value==='')return;const p=create('p');const b=create('strong',title+': ');p.append(b,String(value));parent.append(p)}
function expandable(parent,title){const d=create('details');d.append(create('summary',title));parent.append(d);return d}
function costs(parent,c){if(!c||typeof c!=='object')return;const entries=Object.entries(c).filter(([k,v])=>Array.isArray(v)&&v.some(x=>x&&typeof x.name==='string'));if(!entries.length)return;const d=expandable(parent,'Materiales y cantidades');for(const [k,v]of entries){const n=k.match(/\d+/)?.[0]||'';d.append(create('h4',k.startsWith('ascend')?'Ascensión '+n:k.startsWith('lvl')?'Nivel '+n:k));const ul=create('ul');for(const m of v){if(m?.name)ul.append(create('li',`${m.name} × ${Number(m.count).toLocaleString('es')}`))}d.append(ul)}}
function characterDetails(parent,r){
  const controls=create('div',undefined,'actions');parent.append(controls);
  const target=create('div');let element=null;
  if(personalId(r.key)==='traveler'){
    element=create('select');const current=rows.find(x=>x.character_id==='traveler')?.element||'Geo';
    const available=spoiler()?[...new Set(['Anemo','Geo','Dendro',current])]:elementNames;
    available.filter(e=>elementNames.includes(e)).forEach(e=>option(element,e,e));element.value=current;
    const l=create('label','Elemento del Viajero');l.append(element);controls.append(l);
  }
  const button=action('Consultar talentos y constelaciones',async()=>{
    button.disabled=true;if(element)element.disabled=true;target.replaceChildren(create('p','Cargando…'));
    try{const [t,c]=await Promise.all([load('talents'),load('constellations')]);
      const key=element?'traveler'+element.value.toLowerCase():r.key;target.replaceChildren();
      for(const [data,title]of [[t.data[key],'Talentos'],[c.data[key],'Constelaciones']]){
        const d=expandable(target,title);d.open=true;
        if(!data){d.append(create('p','No hay datos para esta variante.'));continue;}
        for(const [k,v]of Object.entries(data)){if(v&&typeof v==='object'&&v.name&&v.description){d.append(create('h4',(/^c\d$/.test(k)?k.toUpperCase()+' · ':'')+v.name),create('p',v.description))}}
        costs(d,data.costs);
      }
      button.textContent='Volver a consultar';
    }catch(e){target.replaceChildren(create('p',e.message))}finally{button.disabled=false;if(element)element.disabled=false}
  });
  if(element)element.addEventListener('change',()=>{target.replaceChildren();button.textContent='Consultar talentos y constelaciones'});
  controls.append(button);parent.append(target);
}
function detail(host,folder,r,state){
  host.replaceChildren();const top=create('div',undefined,'catalog-hero');const im=picture(r,folder);if(im)top.append(im);const title=create('div');title.append(create('h3',r.name),create('p',[stars(r),category(r,folder)].filter(Boolean).join(' · ')));top.append(title);host.append(top,action('Cerrar ficha',()=>{host.hidden=true;host.replaceChildren()}));
  if(folder==='characters'){addField(host,'Arma',r.weaponText);if(personalId(r.key)==='traveler')host.append(create('p','El Viajero utiliza una sola ficha personal; sus variantes elementales se consultan por separado.'));host.append(action(owned(personalId(r.key))?'Editar mi personaje':'+ Registrar personaje',()=>chooseCharacter(r),''));}
  const revealBody=()=>{
    if(folder==='characters'){addField(host,'Región',r.region);addField(host,'Estadística de ascensión',r.substatText);costs(host,r.costs);characterDetails(host,r)}
    if(folder==='weapons'){addField(host,'ATQ base (nivel 1)',r.baseAtkValue!==undefined?Math.round(r.baseAtkValue):null);addField(host,'Estadística secundaria',[r.mainStatText,r.baseStatText].filter(Boolean).join(' '));if(r.effectName){const l=create('label','Refinamiento de la pasiva');const s=create('select');for(let i=1;i<=5;i++)if(r['r'+i])option(s,i,'R'+i);const p=create('p',r.r1?.description||'');s.addEventListener('change',()=>p.textContent=r['r'+s.value]?.description||'');l.append(s);host.append(create('h4',r.effectName),l,p)}costs(host,r.costs)}
    if(folder==='artifacts'){addField(host,'1 pieza',r.effect1Pc);addField(host,'2 piezas',r.effect2Pc);addField(host,'4 piezas',r.effect4Pc);const d=expandable(host,'Piezas del conjunto');for(const key of ['flower','plume','sands','goblet','circlet'])if(r[key])addField(d,r[key].relicText||key,r[key].name);const p=create('p','Estadísticas principales posibles: flor = Vida fija; pluma = ATQ fijo; reloj = Vida %, ATQ %, DEF %, Maestría o Recarga; cáliz = Vida %, ATQ %, DEF %, Maestría o Bono de Daño elemental/físico; corona = Vida %, ATQ %, DEF %, Maestría, Prob./Daño CRIT o Bono de Curación.','catalog-note');host.append(p)}
    if(folder==='materials'){addField(host,'Tipo',r.typeText);if(Array.isArray(r.sources)&&r.sources.length){host.append(create('h4','Dónde conseguirlo'));const ul=create('ul');r.sources.forEach(s=>ul.append(create('li',s)));host.append(ul)}else host.append(create('p','La fuente no incluye un método de obtención para este objeto.'))}
  };
  if(spoiler()&&['characters','weapons','materials'].includes(folder)){const b=action('Mostrar detalles y materiales (puede contener spoilers)',()=>{b.remove();revealBody()});host.append(b)}else revealBody();host.hidden=false;host.scrollIntoView({behavior:'smooth',block:'start'});
}
function visibleRecords(folder,state){let list=state.list;const q=normalize(state.search);if(spoiler()&&!state.reveal){if(folder==='characters')list=list.filter(r=>r.key!=='lumine'&&(known.includes(personalId(r.key))||owned(personalId(r.key))));else list=q.length>=2?list.filter(r=>normalize(r.name).includes(q)):[]}if(q)list=list.filter(r=>normalize(r.name).includes(q));if(state.category)list=list.filter(r=>category(r,folder)===state.category);if(state.rarity)list=list.filter(r=>Array.isArray(r.rarityList)?r.rarityList.includes(+state.rarity):+r.rarity===+state.rarity);if(folder==='characters'&&state.weapon)list=list.filter(r=>r.weaponText===state.weapon);return list}
function paint(folder){const state=states[folder];if(!state)return;const list=visibleRecords(folder,state),max=Math.max(1,Math.ceil(list.length/30));state.page=Math.min(state.page,max);state.grid.replaceChildren();state.count.textContent=list.length+' resultados';if(!list.length)state.grid.append(create('p',spoiler()&&!state.reveal&&folder!=='characters'?'Escribe al menos dos letras o habilita la lista completa.':'Sin resultados.'));
  for(const r of list.slice((state.page-1)*30,state.page*30)){const b=action('',()=>detail(state.detail,folder,r,state),'catalog-item');const im=picture(r,folder);if(im)b.append(im);b.append(create('span',r.name,'catalog-name'));const ss=stars(r);if(ss)b.append(create('span',ss,'stars'));const cat=category(r,folder);if(cat)b.append(create('small',cat));if(folder==='characters'){const mine=rows.find(x=>x.character_id===personalId(r.key));if(mine)b.append(create('small',`En mi colección · Nv. ${mine.level}`));}state.grid.append(b)}state.prev.disabled=state.page<=1;state.next.disabled=state.page>=max;state.pageLabel.textContent=`Página ${state.page} / ${max}`;
}
function initFolder(folder,list){const host=$(rootsByFolder[folder]);host.replaceChildren();const state={list,page:1,search:'',category:'',rarity:'',weapon:'',reveal:false};states[folder]=state;
  if(spoiler()){const warning=create('div',undefined,'catalog-warning');warning.append(create('p',folder==='characters'?'Modo sin spoilers: se muestran tus personajes conocidos y registrados.':'Modo sin spoilers: escribe al menos dos letras. Las coincidencias pueden incluir nombres de objetos futuros; sus detalles siguen ocultos.'));const toggle=action('Mostrar catálogo completo',()=>{state.reveal=!state.reveal;toggle.textContent=state.reveal?'Volver a ocultar contenido futuro':'Mostrar catálogo completo';state.page=1;state.detail.hidden=true;state.detail.replaceChildren();paint(folder)});warning.append(toggle);host.append(warning)}
  const ctl=create('div',undefined,'catalog-controls');function field(label,input){const l=create('label',label);l.append(input);ctl.append(l)}const input=create('input');input.type='search';input.placeholder='Buscar por nombre';input.addEventListener('input',()=>{state.search=input.value;state.page=1;paint(folder)});field('Buscar',input);
  const select=create('select');option(select,'','Todos');[...new Set(list.map(r=>category(r,folder)).filter(Boolean))].sort((a,b)=>a.localeCompare(b,'es')).forEach(x=>option(select,x,x));select.addEventListener('change',()=>{state.category=select.value;state.page=1;paint(folder)});field(folder==='characters'?'Elemento':'Tipo',select);
  const rarity=create('select');option(rarity,'','Todas');for(let i=1;i<=5;i++)option(rarity,i,i+'★');rarity.addEventListener('change',()=>{state.rarity=rarity.value;state.page=1;paint(folder)});field('Rareza',rarity);
  if(folder==='characters'){const weapon=create('select');option(weapon,'','Todas');[...new Set(list.map(r=>r.weaponText).filter(Boolean))].sort().forEach(x=>option(weapon,x,x));weapon.addEventListener('change',()=>{state.weapon=weapon.value;state.page=1;paint(folder)});field('Arma',weapon)}
  host.append(ctl);state.count=create('p',undefined,'catalog-note');state.detail=create('div',undefined,'catalog-detail');state.detail.hidden=true;state.grid=create('div',undefined,'catalog-grid');const pager=create('div',undefined,'catalog-pager');state.prev=action('Anterior',()=>{state.page--;paint(folder)});state.next=action('Siguiente',()=>{state.page++;paint(folder)});state.pageLabel=create('small');pager.append(state.prev,state.pageLabel,state.next);host.append(state.count,state.detail,state.grid,pager);sourceNote(host);paint(folder);
}
async function openFolder(folder){const host=$(rootsByFolder[folder]);if(states[folder]){paint(folder);return}if(host.dataset.loading==='yes')return;host.dataset.loading='yes';host.replaceChildren(create('p','Cargando catálogo en español…'));try{const ds=await load(folder);const list=records(folder,ds);if(folder==='characters')integrateCharacters(list);initFolder(folder,list)}catch(e){host.replaceChildren(create('p',e.message),action('Reintentar',()=>openFolder(folder)));sourceNote(host)}finally{delete host.dataset.loading}}
$('showOwned').addEventListener('click',()=>switchCharacters(false));$('showCatalog').addEventListener('click',()=>switchCharacters(true));
for(const b of document.querySelectorAll('[data-tab]'))b.addEventListener('click',()=>{if(['weapons','artifacts','materials'].includes(b.dataset.tab))openFolder(b.dataset.tab)});
let previousSpoiler=null,previousUser=null;
document.addEventListener('teyvat:updated',()=>{if(!user||!loaded)return;const changed=previousSpoiler!==spoiler()||previousUser!==user.id;previousSpoiler=spoiler();previousUser=user.id;if(changed){for(const folder of Object.keys(states)){const list=states[folder].list;initFolder(folder,list)}populateSelect(false)}else if(states.characters)paint('characters')});
$('cacheCatalog').addEventListener('click',async()=>{
  const b=$('cacheCatalog'),msg=$('cacheStatus');b.disabled=true;let ok=0,errors=[];
  try{
    for(const f of folders){msg.textContent=`Descargando datos… ${ok}/${folders.length}`;try{const ds=await load(f);if(f==='characters')integrateCharacters(records(f,ds));ok++}catch(e){errors.push(f)}}
    let cached=0;try{const cache=await caches.open(cacheName);for(const f of folders){for(const root of roots){if(await cache.match(urlFor(f,root))){cached++;break}}}}catch{}
    msg.textContent=`${ok}/${folders.length} secciones cargadas; ${cached}/${folders.length} guardadas en este navegador.`+(errors.length?' No se pudieron cargar: '+errors.join(', ')+'. Puedes reintentar.':'')+(cached<ok?' El navegador no permitió guardar todos los datos de forma persistente.':' Los datos se conservan mientras el navegador no borre su almacenamiento.');
  }finally{b.disabled=false}
});
// Resolve names of previously registered characters after a fresh sign-in.
let resolvingNames=false;
document.addEventListener('teyvat:updated',async()=>{if(!user||!loaded||resolvingNames||!rows.some(r=>!Object.hasOwn(catalog,r.character_id)))return;resolvingNames=true;const id=user.id;try{const ds=await load('characters');integrateCharacters(records('characters',ds));if(user?.id===id)render()}catch{}finally{resolvingNames=false}});
// Shared read-only catalogue interface for equipment.
window.TeyvatCatalog=Object.freeze({load,records,personalId,picture,normalize});
// Load the catalogue on demand; the 14 original entries work without it.
})();
