/* UNISON Mobile — responsive navigation, no additional network requests */
(()=>{
const nav=document.getElementById('mobileNav'), shortcuts=document.getElementById('mobileShortcuts');
const L={ru:{nav:'Навигация UNISON',home:'Главная',dna:'ДНК',people:'Люди',chat:'Чат',account:'Профиль',live:'Live DNA',portrait:'Фото',friends:'Друзья',wave:'Приветствия',shield:'Безопасность'},sr:{nav:'UNISON navigacija',home:'Početna',dna:'DNK',people:'Ljudi',chat:'Čet',account:'Profil',live:'Live DNK',portrait:'Fotografije',friends:'Prijatelji',wave:'Pozdravi',shield:'Bezbednost'},en:{nav:'UNISON navigation',home:'Home',dna:'DNA',people:'People',chat:'Chat',account:'Profile',live:'Live DNA',portrait:'Photos',friends:'Friends',wave:'Greetings',shield:'Safety'}};
const mobile=matchMedia('(max-width: 760px)'), reduced=matchMedia('(prefers-reduced-motion: reduce)');
const targets={home:'mobileHome',dna:'profile',people:'peoplePanel',chat:'chatPanel',account:'account',live:'liveSection',portrait:'portraitPanel',friends:'friendsPanel',wave:'greetingPanel',shield:'shieldPanel'};
const signed=()=>!!session&&!recovery;
const get=k=>document.getElementById(targets[k]);
let active='home',queued=false;
function paint(){const t=L[lang]||L.en;nav.setAttribute('aria-label',t.nav);shortcuts.setAttribute('aria-label',t.nav);shortcuts.hidden=!signed();document.body.classList.toggle('mobile-signed-in',signed());for(const b of document.querySelectorAll('[data-mobile]')){const k=b.dataset.mobile;b.querySelector('span').textContent=t[k];b.setAttribute('aria-label',t[k]);if(b.closest('#mobileNav')){if(k===active)b.setAttribute('aria-current','location');else b.removeAttribute('aria-current')}}}
function go(k){if(!mobile.matches)return;let target=get(k);if(!target)return;if((target.hidden||k==='chat'&&!signed())&&k!=='account'){k='account';target=get(k)}if(target.closest('[inert]')){k='account';target=get(k)}active=k==='live'?'dna':['portrait','friends','wave','shield'].includes(k)?'account':k;paint();target.scrollIntoView({block:'start',behavior:reduced.matches?'instant':'smooth'});}
for(const b of document.querySelectorAll('[data-mobile]'))b.addEventListener('click',()=>go(b.dataset.mobile));
function update(){queued=false;if(!mobile.matches)return;if(document.body.classList.contains('chat-expanded-body')){if(active!=='chat'){active='chat';paint()}return}const y=Math.min(160,innerHeight*.25);let best='home',bestTop=-Infinity;for(const k of ['home','account','portrait','wave','friends','chat','shield','dna','live','people']){const e=get(k);if(!e||e.hidden||!e.getClientRects().length)continue;const top=e.getBoundingClientRect().top;if(top<=y&&top>=bestTop){bestTop=top;best=k}}const next=best==='live'?'dna':['portrait','friends','wave','shield'].includes(best)?'account':best;if(next!==active){active=next;paint()}}
function schedule(){if(!queued){queued=true;requestAnimationFrame(update)}}
window.addEventListener('scroll',schedule,{passive:true});window.addEventListener('resize',schedule,{passive:true});const prev=renderPeople;renderPeople=function(){prev();paint();schedule()};const oldPaint=window.paint;/* account language already invokes renderPeople */
if(client)client.auth.onAuthStateChange(()=>{paint();schedule()});
if(window.visualViewport){const viewport=()=>{const editing=/^(INPUT|TEXTAREA|SELECT)$/.test(document.activeElement?.tagName||'');document.body.classList.toggle('mobile-keyboard',mobile.matches&&editing&&window.visualViewport.height<window.innerHeight*.78)};window.visualViewport.addEventListener('resize',viewport);document.addEventListener('focusin',viewport);document.addEventListener('focusout',()=>requestAnimationFrame(viewport))}
paint();schedule();
})();
