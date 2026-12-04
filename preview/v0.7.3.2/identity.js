/* Music Identity — UNISON LAB */
(()=>{
const L={ru:['Музыкальный портрет','Закрыть','О себе','Любимые исполнители','Любимая песня','Любимый альбом','Жанры','Фотогалерея','Загрузка…','Анкета недоступна','Не указано','Фотографий нет','Вернуться к действиям','Музыкальная совместимость'],sr:['Muzički portret','Zatvori','O meni','Omiljeni izvođači','Omiljena pesma','Omiljeni album','Žanrovi','Galerija','Učitavanje…','Profil nije dostupan','Nije navedeno','Nema fotografija','Nazad na radnje','Muzička kompatibilnost'],en:['Music identity','Close','About me','Favorite artists','Favorite song','Favorite album','Genres','Photo gallery','Loading…','Profile unavailable','Not specified','No photos','Back to actions','Music compatibility']};
const dialog=document.getElementById('identityDialog'),body=document.getElementById('identityBody'),close=document.getElementById('identityClose');
const t=()=>L[lang]||L.en, current=()=>!recovery&&session?.user?.id||null;
let epoch=0,urls=[],active=null;
function clear(){epoch++;active=null;for(const url of urls)URL.revokeObjectURL(url);urls=[];body.replaceChildren();if(dialog.open)dialog.close()}
function node(tag,txt,cls){const el=document.createElement(tag);if(txt!==undefined)el.textContent=txt;if(cls)el.className=cls;return el}
function section(label,value){body.append(node('h3',label),node('p',value||t()[10]));}
function card(id){return [...document.querySelectorAll('#matches article[data-shield-id]')].find(a=>a.dataset.shieldId===id)}
async function open(id){const user=current();if(!user||!client||!card(id))return;clear();active=id;const q=epoch;const alive=()=>q===epoch&&current()===user&&dialog.open;close.textContent=t()[1];body.append(node('p',t()[8]));dialog.showModal();try{const r=await client.rpc('discover_people');if(!alive())return;const p=!r.error&&(r.data||[]).find(x=>x.user_id===id);if(!p){body.replaceChildren(node('p',t()[9]));return}body.replaceChildren(node('h2',p.display_name+', '+p.age),node('p',[p.city,p.country].filter(Boolean).join(', '),'muted'));
const gallery=node('div',undefined,'identity-gallery');body.append(node('h3',t()[7]),gallery);gallery.append(node('p',t()[8]));
section(t()[2],p.bio);section(t()[3],(p.artists||[]).join(' · '));section(t()[4],p.favorite_song);section(t()[5],p.favorite_album);
const genres=(p.favorite_genres||[]).filter(g=>['rock','pop','folk','other','unknown'].includes(g)).map(g=>translations[lang].genres[['rock','pop','folk','other','unknown'].indexOf(g)]||g);section(t()[6],genres.join(' · '));
const a=card(id);section(t()[13],a?.querySelector('.score')?.textContent);const details=a?.querySelector('.details');if(details)body.append(node('p',details.textContent,'muted'));const bridge=a?.querySelector('.bridge');if(bridge)body.append(bridge.cloneNode(true));
const back=node('button',t()[12]);back.type='button';back.onclick=()=>{clear();const a=card(id);a?.scrollIntoView({block:'center'});a?.querySelector('.wave-action button')?.focus()};body.append(back);
const results=await Promise.allSettled([1,2,3,4,5].map(i=>client.storage.from('profile-photos').download(id+'/'+i+'.jpg')));if(!alive())return;gallery.replaceChildren();for(const result of results){if(result.status!=='fulfilled'||result.value.error||!result.value.data)continue;const url=URL.createObjectURL(result.value.data);urls.push(url);const img=node('img');img.src=url;img.alt=t()[7];gallery.append(img)}if(!gallery.children.length)gallery.append(node('p',t()[11]));
}catch(e){if(alive())body.replaceChildren(node('p',t()[9]))}}
function decorate(){for(const a of document.querySelectorAll('#matches article[data-shield-id]')){if(a.querySelector('.identity-open'))continue;const b=node('button',t()[0],'identity-open');b.type='button';b.onclick=()=>open(a.dataset.shieldId);a.append(b)}}
close.onclick=clear;dialog.addEventListener('cancel',e=>{e.preventDefault();clear()});window.addEventListener('pagehide',clear);if(client)client.auth.onAuthStateChange((event)=>{if(event==='SIGNED_OUT'||event==='PASSWORD_RECOVERY'||active&&!current())clear()});
const oldRender=renderPeople;renderPeople=function(){oldRender();if(active)clear();decorate()};
const oldRefresh=refreshDiscovery;refreshDiscovery=async function(){clear();await oldRefresh()};document.getElementById('refreshPeople').onclick=refreshDiscovery;
decorate();
})();
