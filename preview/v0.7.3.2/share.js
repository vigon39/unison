/* Music Share — UNISON LAB. Versioned text envelope; no remote artwork. */
const unisonShare=(()=>{
const L={ru:{open:'♫ Поделиться музыкой',close:'Закрыть',artist:'Исполнитель',recording:'Песня', 'release-group':'Альбом',query:'Название или исполнитель',search:'Поиск',loading:'Поиск…',empty:'Ничего не найдено',error:'Поиск недоступен. Попробуй ещё раз.',pick:'Выбрать',comment:'Комментарий (необязательно)',send:'Отправить музыку',cancel:'Убрать музыку',selected:'Выбрано',youtube:'Поиск на YouTube',spotify:'Поиск в Spotify'},sr:{open:'♫ Podeli muziku',close:'Zatvori',artist:'Izvođač',recording:'Pesma','release-group':'Album',query:'Naziv ili izvođač',search:'Pretraži',loading:'Pretraga…',empty:'Nema rezultata',error:'Pretraga nije dostupna. Pokušaj ponovo.',pick:'Izaberi',comment:'Komentar (opciono)',send:'Pošalji muziku',cancel:'Ukloni muziku',selected:'Izabrano',youtube:'Pretraga na YouTube',spotify:'Pretraga na Spotify'},en:{open:'♫ Share music',close:'Close',artist:'Artist',recording:'Song','release-group':'Album',query:'Title or artist',search:'Search',loading:'Searching…',empty:'No results',error:'Search unavailable. Try again.',pick:'Select',comment:'Comment (optional)',send:'Send music',cancel:'Remove music',selected:'Selected',youtube:'Search on YouTube',spotify:'Search on Spotify'}};
const labels={ru:{title:'Название',filter:'Исполнитель (необязательно)'},sr:{title:'Naziv',filter:'Izvođač (opciono)'},en:{title:'Title',filter:'Artist (optional)'}};
const t=()=>L[lang]||L.en, prefix='UNISON_SHARE_V1:',types=['artist','recording','release-group'],uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const el=(tag,txt,cls)=>{const n=document.createElement(tag);if(txt!==undefined)n.textContent=txt;if(cls)n.className=cls;return n};
function valid(x){return x&&types.includes(x.type)&&typeof x.id==='string'&&uuid.test(x.id)&&typeof x.title==='string'&&x.title.trim().length>0&&x.title.length<=250&&typeof x.artist==='string'&&x.artist.length<=250&&typeof x.comment==='string'&&x.comment.length<=1000}
function decode(body){if(typeof body!=='string'||!body.startsWith(prefix)||body.length>4000)return null;try{const x=JSON.parse(body.slice(prefix.length));return valid(x)?x:null}catch{return null}}
function encode(x,comment){const value={type:x.type,id:x.id,title:x.title,artist:x.artist,comment};if(metadata(x)){if(/^\d{4}$/.test(x.year||''))value.year=x.year;if(Number.isInteger(x.length)&&x.length>0&&x.length<86400000)value.length=x.length;}if(!valid(value))return null;const body=prefix+JSON.stringify(value);return Array.from(body).length<=2000?body:null}
function preview(body){const x=decode(body);return x?'♫ '+x.title+(x.artist?' · '+x.artist:''):body}
function render(body){const x=decode(body);if(!x)return el('div',body);const wrap=el('div',undefined,'share-card');if(x.comment)wrap.append(el('p',x.comment,'share-comment'));wrap.append(el('small','♫ MUSIC SHARE · '+t()[x.type]),el('strong',x.title));if(x.artist)wrap.append(el('div',x.artist,'share-artist'));if(metadata(x))wrap.append(el('small',metadata(x)));const q=[x.title,x.artist].filter(Boolean).join(' ');const links=[['MusicBrainz','https://musicbrainz.org/'+x.type+'/'+x.id],[t().youtube,'https://www.youtube.com/results?search_query='+encodeURIComponent(q)],[t().spotify,'https://open.spotify.com/search/'+encodeURIComponent(q)]];const row=el('div',undefined,'share-links');for(const [label,url] of links){const a=el('a',label+' ↗');a.href=url;a.target='_blank';a.rel='noopener noreferrer';row.append(a)}wrap.append(row);return wrap}
const diagnostics={ru:{retry:'MusicBrainz временно недоступен. Повторяем запрос…',network:'Нет ответа от MusicBrainz. Проверь соединение.',timeout:'MusicBrainz не ответил вовремя. Попробуй ещё раз.',server:'MusicBrainz временно недоступен.',http:'Ошибка MusicBrainz',short:'Введи не менее двух символов.',cached:'Результаты из памяти'},sr:{retry:'MusicBrainz je privremeno nedostupan. Ponavljamo zahtev…',network:'Nema odgovora. Proveri vezu.',timeout:'MusicBrainz nije odgovorio na vreme.',server:'MusicBrainz je privremeno nedostupan.',http:'Greška MusicBrainz',short:'Unesi najmanje dva znaka.',cached:'Rezultati iz memorije'},en:{retry:'MusicBrainz temporarily unavailable. Retrying…',network:'No response from MusicBrainz. Check your connection.',timeout:'MusicBrainz timed out. Try again.',server:'MusicBrainz temporarily unavailable.',http:'MusicBrainz error',short:'Enter at least two characters.',cached:'Cached results'}};
const dt=()=>diagnostics[lang]||diagnostics.en;
const searchCache=new Map(),ttl=10*60*1000,maxCache=40;
let errorCode='';
const normalize=v=>String(v||'').normalize('NFKC').trim().replace(/\s+/g,' ').toLowerCase();
function metadata(x){const parts=[];if(typeof x.year==='string'&&/^\d{4}$/.test(x.year))parts.push(x.year);if(Number.isInteger(x.length)&&x.length>0&&x.length<86400000){const sec=Math.round(x.length/1000);parts.push(Math.floor(sec/60)+':'+String(sec%60).padStart(2,'0'))}return parts.join(' · ')}
function parseResults(data,type,q,artist){const rows=data[type==='release-group'?'release-groups':type+'s'];if(!Array.isArray(rows))throw Error('invalid response');return rows.map(r=>({type,id:r.id,title:String(type==='artist'?r.name||'':r.title||'').slice(0,250),artist:type==='artist'?'':(r['artist-credit']||[]).map(a=>(a.name||a.artist?.name||'')+(a.joinphrase||'')).join('').slice(0,250),comment:'',year:String(r['first-release-date']||'').slice(0,4),length:Number.isInteger(r.length)?r.length:null,score:Number(r.score)||0})).filter(valid).sort((a,b)=>rank(b)-rank(a)||b.score-a.score);
function rank(x){return (normalize(x.title)===normalize(q)?4:0)+(artist&&normalize(x.artist)===normalize(artist)?8:0)}}
function delay(ms){return new Promise(r=>setTimeout(r,ms))}

const dialog=document.getElementById('shareDialog'),kind=document.getElementById('shareKind'),query=document.getElementById('shareQuery'),go=document.getElementById('shareSearch'),results=document.getElementById('shareResults'),status=document.getElementById('shareStatus'),close=document.getElementById('shareClose');
const artistFilter=document.getElementById('shareArtistFilter');
function fields(){const l=labels[lang]||labels.en;artistFilter.hidden=kind.value==='artist';artistFilter.placeholder=l.filter;artistFilter.setAttribute('aria-label',l.filter);query.placeholder=kind.value==='artist'?t().artist:l.title;query.setAttribute('aria-label',query.placeholder)}
let callback=null,epoch=0,busy=false,controller=null,found=[],message='';
function paint(){dialog.querySelectorAll('[data-share]').forEach(n=>n.textContent=t()[n.dataset.share]);fields();for(const opt of kind.options)opt.textContent=t()[opt.value];go.disabled=busy;status.textContent=(dt()[message]||t()[message]||'')+(message==='http'&&errorCode?' ('+errorCode+')':'');results.replaceChildren();for(const x of found){const row=el('div',undefined,'share-result');row.append(el('strong',x.title),el('span',[x.artist,metadata(x)].filter(Boolean).join(' · ')));const b=el('button',t().pick);b.type='button';b.onclick=()=>{const fn=callback;dismiss();fn?.(x)};row.append(b);results.append(row)}}
function dismiss(){epoch++;controller?.abort();controller=null;callback=null;busy=false;found=[];message='';if(dialog.open)dialog.close();paint()}
function open(fn){dismiss();callback=fn;query.value='';artistFilter.value='';paint();dialog.showModal();query.focus()}
async function search(){
 if(busy)return;
 const q=query.value.trim(),type=kind.value,artist=type==='artist'?'':artistFilter.value.trim();
 if(q.length<2||!types.includes(type)){message='short';found=[];paint();return}
 const e=++epoch,key=JSON.stringify([type,normalize(q),normalize(artist)]),cached=searchCache.get(key);
 errorCode='';found=[];
 if(cached&&Date.now()-cached.at<ttl){found=cached.rows;message=found.length?'cached':'empty';paint();return}
 busy=true;message='loading';paint();
 const quoted=v=>'"'+v.replace(/[\\"]/g,' ').replace(/[\r\n]/g,' ')+'"';
 const field=type==='release-group'?'releasegroup':type;
 const url=new URL('https://musicbrainz.org/ws/2/'+type+'/');
 url.searchParams.set('query',field+':'+quoted(q)+(artist?' AND artistname:'+quoted(artist):'')+(type==='release-group'?' AND primarytype:album':''));
 url.searchParams.set('fmt','json');url.searchParams.set('limit','30');
 try{
 for(let attempt=0;attempt<3;attempt++){
  if(attempt){message='retry';paint();await delay(attempt===1?2000:4000)}
  if(e!==epoch)return;
  await delay(Math.max(0,1100-(Date.now()-lastRequest)));
  if(e!==epoch)return;
  lastRequest=Date.now();
  const ctrl=new AbortController();controller=ctrl;let timedOut=false;
  const timer=setTimeout(()=>{timedOut=true;ctrl.abort()},10000);
  try{
   const res=await fetch(url,{signal:ctrl.signal});
   if(e!==epoch)return;
   if(!res.ok){errorCode=String(res.status);if([429,502,503,504].includes(res.status)){if(attempt<2){const retryAfter=res.headers.get('Retry-After');if(retryAfter){const seconds=Number(retryAfter);const ms=Number.isFinite(seconds)?seconds*1000:Date.parse(retryAfter)-Date.now();if(ms>10000){message='server';return}if(ms>0)await delay(ms)}continue}message='server';return}message='http';return}
   const data=await res.json();if(e!==epoch)return;
   found=parseResults(data,type,q,artist);
   searchCache.delete(key);searchCache.set(key,{at:Date.now(),rows:found});
   while(searchCache.size>maxCache)searchCache.delete(searchCache.keys().next().value);
   message=found.length?'':'empty';return;
  }catch(err){if(e!==epoch)return;if(attempt===2){message=timedOut?'timeout':err instanceof TypeError?'network':'error';return}}
  finally{clearTimeout(timer);if(controller===ctrl)controller=null}
 }
 }finally{if(e===epoch){busy=false;paint()}}
}

go.onclick=search;kind.onchange=()=>{epoch++;controller?.abort();busy=false;found=[];message='';fields();paint()};for(const field of [query,artistFilter])field.onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();search()}};close.onclick=dismiss;dialog.addEventListener('cancel',e=>{e.preventDefault();dismiss()});return {t,decode,encode,preview,render,open,dismiss,paint};
})();
