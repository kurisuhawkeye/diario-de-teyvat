'use strict';
(() => {
const nav=$('sideMenu'),toggle=$('menuToggle'),shade=$('menuShade'),close=$('menuClose'),label=$('currentSection'),cloud=$('quickCloud'),quick=$('quickEnka'),uidInput=$('enkaUid');
const navButtons=[...nav.querySelectorAll('[data-tab]')];let lastUser=null;
function showMenu(open,restore=true){nav.hidden=!open;shade.hidden=!open;toggle.setAttribute('aria-expanded',String(open));document.body.classList.toggle('drawer-open',open);if(open){(nav.querySelector('[aria-selected=true]')||close).focus()}else if(restore&&!$('workspace').hidden)toggle.focus();}
toggle.addEventListener('click',()=>showMenu(nav.hidden));close.addEventListener('click',()=>showMenu(false));shade.addEventListener('click',()=>showMenu(false));
for(const b of navButtons)b.addEventListener('click',()=>{label.textContent=b.textContent.trim();if(!nav.hidden)showMenu(false);window.scrollTo({top:0,behavior:'instant'});});
document.addEventListener('keydown',e=>{if(nav.hidden)return;if(e.key==='Escape'){e.preventDefault();showMenu(false);return}if(e.key==='Tab'){const buttons=[close,...navButtons];if(e.shiftKey&&(document.activeElement===buttons[0]||!nav.contains(document.activeElement))){e.preventDefault();buttons.at(-1).focus()}else if(!e.shiftKey&&(document.activeElement===buttons.at(-1)||!nav.contains(document.activeElement))){e.preventDefault();buttons[0].focus()}}});
// Remember the public UID only on this device, partitioned by authenticated account.
const key=id=>'teyvat-enka-uid:'+id;
function getSaved(id){try{return localStorage.getItem(key(id))||''}catch{return ''}}
function remember(){if(!user)return;const u=uidInput.value.trim();try{if(/^\d{9,10}$/.test(u))localStorage.setItem(key(user.id),u);else if(!u)localStorage.removeItem(key(user.id))}catch{}}
const note=document.createElement('p');note.className='catalog-note';note.textContent='El UID se recuerda solo en este navegador. Enka consulta la exhibición; revisa y confirma antes de guardar.';
const forget=document.createElement('button');forget.type='button';forget.className='secondary';forget.textContent='Olvidar UID en este dispositivo';forget.onclick=()=>{uidInput.value='';remember();uidInput.focus()};uidInput.closest('label')?.after(note,forget);
uidInput.addEventListener('change',remember);$('enkaFetch').addEventListener('click',remember);
function sessionChanged(){const id=user?.id||null;if(id!==lastUser){lastUser=id;uidInput.value=id?getSaved(id):'';if(!id)showMenu(false,false);}cloud.disabled=!id;quick.disabled=!id;const current=nav.querySelector('[aria-selected=true]');if(current)label.textContent=current.textContent.trim();}
document.addEventListener('teyvat:updated',sessionChanged);sessionChanged();
cloud.addEventListener('click',async()=>{if(!user)return;if(busy||reading||window.TeyvatPlanner?.hasDraft()||window.TeyvatBuilds?.hasDraft()||pDirty||cDirty){status('Guarda o descarta los cambios pendientes antes de actualizar el diario.',true);return}cloud.disabled=true;status('Actualizando datos guardados…');try{await refresh()}finally{cloud.disabled=!user}});
quick.addEventListener('click',()=>{if(!user)return;if(busy||pDirty||cDirty||window.TeyvatPlanner?.hasDraft()||window.TeyvatBuilds?.hasDraft()){status('Guarda o descarta los cambios pendientes antes de consultar Genshin.',true);return}nav.querySelector('[data-tab="import"]').click();if(!uidInput.value.trim())uidInput.value=getSaved(user.id);if(!/^\d{9,10}$/.test(uidInput.value.trim())){uidInput.focus();return}if(!$('enkaApply').disabled){$('enkaStatus').textContent='Ya hay una vista previa pendiente. Revísala antes de volver a consultar.';return}if(!$('enkaFetch').disabled)$('enkaFetch').click();});
})();
