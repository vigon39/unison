/* Music Portrait — UNISON LAB */
(()=>{
const T={ru:['Главная фотография','Фото','Добавить / заменить','Удалить','Обновить фотографии','До 5 фото. Сначала сохрани анкету. Фото сжимаются перед загрузкой.','Загрузка…','Сохранено','Ошибка операции. Проверь анкету и файл.','Удалить фотографию?','Выбери JPEG, PNG или WebP до 15 МБ.','Подтвердить загрузку','Отмена','Нет фото'],sr:['Glavna fotografija','Fotografija','Dodaj / zameni','Obriši','Osveži fotografije','Do 5 fotografija. Prvo sačuvaj profil. Fotografije se kompresuju pre slanja.','Učitavanje…','Sačuvano','Radnja nije uspela. Proveri profil i datoteku.','Obrisati fotografiju?','Izaberi JPEG, PNG ili WebP do 15 MB.','Potvrdi slanje','Otkaži','Nema fotografije'],en:['Main photo','Photo','Add / replace','Delete','Refresh photos','Up to 5 photos. Save your profile first. Photos are compressed before upload.','Loading…','Saved','Operation failed. Check profile and file.','Delete photo?','Choose JPEG, PNG or WebP up to 15 MB.','Confirm upload','Cancel','No photo']};
const panel=document.getElementById('portraitPanel'),slots=document.getElementById('portraitSlots'),status=document.getElementById('portraitStatus'),reload=document.getElementById('portraitReload');
const dialog=document.getElementById('portraitPreview'),preview=document.getElementById('portraitPreviewImage'),confirm=document.getElementById('portraitConfirm'),cancel=document.getElementById('portraitCancel');
const bucket=()=>client.storage.from('profile-photos'), t=()=>T[lang]||T.en;
let owner=null,epoch=0,seq=0,busy=false,msg=-1,own=new Map(),cards=new Map(),pending=null,previewURL=null;
const current=()=>!recovery&&session?.user?.id||null;
const valid=id=>typeof id==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
function clear(map){for(const u of map.values())if(typeof u==='string')URL.revokeObjectURL(u);map.clear()}
function closePreview(){pending=null;preview.removeAttribute('src');if(previewURL)URL.revokeObjectURL(previewURL);previewURL=null;if(dialog.open)dialog.close()}
function sync(){const id=current();if(id!==owner){owner=id;epoch++;seq++;busy=false;msg=-1;clear(own);clear(cards);closePreview();slots.replaceChildren();document.querySelectorAll('.portrait-card').forEach(n=>n.remove())}panel.hidden=!owner;}
function button(label,fn){const b=document.createElement('button');b.type='button';b.textContent=label;b.disabled=busy;b.onclick=fn;return b}
function image(url,label){const img=document.createElement('img');img.src=url;img.alt=label;img.decoding='async';return img}
function paint(){sync();const l=t();document.getElementById('portraitNote').textContent=l[5];reload.textContent=l[4];reload.disabled=busy;status.textContent=msg<0?'':l[msg];confirm.textContent=l[11];cancel.textContent=l[12];confirm.disabled=busy;slots.replaceChildren();if(!owner)return;for(let i=1;i<=5;i++){const div=document.createElement('div');div.className='portrait-slot';const label=document.createElement('strong');label.textContent=i===1?l[0]:l[1]+' '+i;div.append(label);if(own.has(i))div.append(image(own.get(i),label.textContent));else{const placeholder=document.createElement('div');placeholder.className='portrait-placeholder';placeholder.textContent=l[13];div.append(placeholder)}const input=document.createElement('input');input.type='file';input.accept='image/jpeg,image/png,image/webp';input.hidden=true;input.onchange=()=>{const file=input.files?.[0];input.value='';if(file)prepare(i,file)};div.append(input,button(l[2],()=>input.click()));if(own.has(i))div.append(button(l[3],()=>remove(i)));slots.append(div)}}
async function compress(file){if(!['image/jpeg','image/png','image/webp'].includes(file.type)||file.size>15*1024*1024)throw Error('file');const bitmap=await createImageBitmap(file);try{let scale=Math.min(1,1200/Math.max(bitmap.width,bitmap.height));const canvas=document.createElement('canvas');for(let attempt=0;attempt<5;attempt++){canvas.width=Math.max(1,Math.round(bitmap.width*scale));canvas.height=Math.max(1,Math.round(bitmap.height*scale));const ctx=canvas.getContext('2d');ctx.fillStyle='#fff';ctx.fillRect(0,0,canvas.width,canvas.height);ctx.drawImage(bitmap,0,0,canvas.width,canvas.height);for(const quality of [.85,.72,.6,.48]){const blob=await new Promise(resolve=>canvas.toBlob(resolve,'image/jpeg',quality));if(blob&&blob.size<=300*1024)return blob}scale*=.8}throw Error('compression')}finally{bitmap.close()}}
async function prepare(i,file){sync();if(!owner||busy||!client)return;const e=epoch,id=owner;if(!['image/jpeg','image/png','image/webp'].includes(file.type)||file.size>15*1024*1024){msg=10;paint();return}busy=true;msg=6;paint();try{const blob=await compress(file);if(e!==epoch||current()!==id)return;closePreview();pending={i,blob,id,e};previewURL=URL.createObjectURL(blob);preview.src=previewURL;dialog.showModal();msg=-1}catch(err){if(e===epoch)msg=8}finally{if(e===epoch){busy=false;paint()}}}
async function loadOwn(){sync();if(!owner||!client)return;const id=owner,e=epoch,q=++seq;const result=await bucket().list(id,{limit:10});if(e!==epoch||q!==seq||current()!==id)return;if(result.error){msg=8;paint();return}const next=new Map();await Promise.all((result.data||[]).filter(x=>/^[1-5]\.jpg$/.test(x.name)).map(async x=>{const r=await bucket().download(id+'/'+x.name);if(!r.error&&r.data)next.set(Number(x.name[0]),URL.createObjectURL(r.data))}));if(e!==epoch||q!==seq||current()!==id){clear(next);return}clear(own);own=next;paint()}
async function mutate(i,blob){sync();if(!owner||busy||!client)return;const id=owner,e=epoch;busy=true;msg=6;paint();try{const path=id+'/'+i+'.jpg';const r=blob?await bucket().upload(path,blob,{upsert:true,contentType:'image/jpeg',cacheControl:'0'}):await bucket().remove([path]);if(r.error)throw r.error;if(e!==epoch||current()!==id)return;msg=7;await loadOwn()}catch(err){if(e===epoch)msg=8}finally{if(e===epoch){busy=false;paint()}}}
function remove(i){if(window.confirm(t()[9]))mutate(i,null)}
confirm.onclick=()=>{const p=pending;if(!p||p.e!==epoch||p.id!==current())return;closePreview();mutate(p.i,p.blob)};
cancel.onclick=closePreview;dialog.addEventListener('cancel',ev=>{ev.preventDefault();closePreview()});
reload.onclick=()=>{msg=-1;loadOwn().catch(()=>{msg=8;paint()})};
function decorate(){sync();if(!owner||!client)return;const e=epoch,id=owner;for(const article of document.querySelectorAll('#matches article[data-shield-id]')){const target=article.dataset.shieldId;if(!valid(target)||target===id||article.querySelector('.portrait-card'))continue;const wrap=document.createElement('div');wrap.className='portrait-card';article.prepend(wrap);if(!cards.has(target)){cards.set(target,null);bucket().download(target+'/1.jpg').then(r=>{if(e!==epoch||current()!==id||!cards.has(target)||r.error||!r.data)return;const url=URL.createObjectURL(r.data);cards.set(target,url);for(const a of document.querySelectorAll('#matches article[data-shield-id]'))if(a.dataset.shieldId===target){const w=a.querySelector('.portrait-card');if(w)w.replaceChildren(image(url,t()[0]))}}).catch(()=>{})}else if(cards.get(target))wrap.append(image(cards.get(target),t()[0]))}}
const oldRender=renderPeople;renderPeople=function(){oldRender();paint();decorate()};
const oldRefresh=refreshDiscovery;refreshDiscovery=async function(){clear(cards);document.querySelectorAll('.portrait-card').forEach(n=>n.remove());await oldRefresh();};
document.getElementById('refreshPeople').onclick=refreshDiscovery;
// Track auth independently of sync(), which may already run during another auth listener.
let photoSession=null;
function ensurePhotoSession(){
 const id=current();
 if(id===photoSession)return;
 photoSession=id;
 if(!id)return;
 const e=epoch;
 setTimeout(()=>{if(current()===id&&epoch===e)loadOwn().catch(()=>{if(current()===id&&epoch===e){msg=8;paint()}})},0);
}
if(client)client.auth.onAuthStateChange(()=>{sync();paint();ensurePhotoSession()});
window.addEventListener('pagehide',()=>{clear(own);clear(cards);closePreview()});
paint();decorate();ensurePhotoSession();
})();
