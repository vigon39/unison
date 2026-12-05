/* Music Emoji — local picker, no network or account storage */
const unisonEmoji=(()=>{
const input=document.getElementById('chatInput'),button=document.getElementById('chatEmoji'),panel=document.getElementById('emojiPanel'),cats=document.getElementById('emojiCats'),grid=document.getElementById('emojiGrid');
const sets={music:'🎵 🎶 🎸 🎹 🎷 🎺 🎻 🥁 🎤 🎧 💿 🎼 🎙️ 🎚️ 🤘 🕺 💃 🎫 🎪 🔥 🔊'.split(' '),faces:'😀 😃 😊 😂 🤣 😉 😍 🥰 😘 😎 🤔 😇 🙃 😢 😜 🥳 😴 😮 🤩 😅 🤗'.split(' '),hearts:'❤️ 💜 💛 💙 💚 🖤 🤍 💕 💞 💓 💗 💖 💘 💝 🫶 🌹 🥀 💐 ✨ 💫 💌'.split(' '),hands:'👍 👎 👏 🙌 🤝 ✌️ 🤘 👌 🙏 👋 💪 🤟 🫰 ✊ 🤞 🖖 🤙 🎉 🏆 💯 🔺'.split(' ')};
const L={ru:['Эмодзи','Музыка','Лица','Сердца','Жесты','Недавние','Закрыть'],sr:['Emodžiji','Muzika','Lica','Srca','Gestovi','Nedavni','Zatvori'],en:['Emoji','Music','Faces','Hearts','Gestures','Recent','Close']};
let category='music',recent=[],owner=null,start=0,end=0;
const t=()=>L[lang]||L.en;
function close(){panel.hidden=true;button.setAttribute('aria-expanded','false')}
function reset(){close();start=end=0;const id=!recovery&&session?.user?.id||null;if(id!==owner){owner=id;recent=[];category='music'}}
function remember(){start=input.selectionStart??input.value.length;end=input.selectionEnd??start}
function make(label,fn){const b=document.createElement('button');b.type='button';b.textContent=label;b.onclick=fn;return b}
function draw(){const labels=t();button.setAttribute('aria-label',labels[0]);button.title=labels[0];document.getElementById('emojiClose').textContent=labels[6];cats.replaceChildren();grid.replaceChildren();for(const [i,k] of ['music','faces','hearts','hands','recent'].entries()){const b=make(labels[i+1],()=>{category=k;draw()});b.setAttribute('aria-pressed',String(k===category));cats.append(b)}for(const e of category==='recent'?recent:sets[category]){const b=make(e,()=>{if(input.disabled)return;const a=Math.min(start,input.value.length),z=Math.min(end,input.value.length);if(input.value.length-(z-a)+e.length>input.maxLength)return;input.setRangeText(e,a,z,'end');remember();recent=[e,...recent.filter(x=>x!==e)].slice(0,24);input.dispatchEvent(new Event('input',{bubbles:true}));if(category==='recent')draw()});b.setAttribute('aria-label',e);grid.append(b)}}
function paint(){button.disabled=input.disabled;button.setAttribute('aria-label',t()[0]);button.title=t()[0];if(input.disabled)close();if(!panel.hidden)draw()}
button.addEventListener('pointerdown',remember);button.onclick=()=>{if(input.disabled)return;if(!panel.hidden){close();return}remember();draw();panel.hidden=false;button.setAttribute('aria-expanded','true')};document.getElementById('emojiClose').onclick=close;input.addEventListener('select',remember);input.addEventListener('input',remember);input.addEventListener('click',remember);document.addEventListener('keydown',e=>{if(e.key==='Escape'&&!panel.hidden){close();e.stopPropagation()}});reset();return {paint,reset,close};
})();
