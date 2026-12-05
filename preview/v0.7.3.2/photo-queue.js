/* Photo requests: authenticated private storage, bounded concurrency. */
const unisonPhotoQueue=(()=>{
let running=0;const queue=[];
function pump(){while(running<4&&queue.length){const job=queue.shift();if(!job.alive()){job.resolve(null);continue}running++;Promise.resolve().then(()=>job.alive()?job.fn():null).then(v=>job.resolve(job.alive()?v:null),()=>job.resolve(null)).finally(()=>{running--;pump()})}}
function run(fn,alive){return new Promise(resolve=>{queue.push({fn,alive,resolve});pump()})}
const bucket=()=>client.storage.from('profile-photos');
async function list(id,alive){const r=await run(()=>bucket().list(id,{limit:10}),alive);if(!r||r.error)return null;return (r.data||[]).map(x=>x.name).filter(x=>/^[1-5]\.jpg$/.test(x)).sort()}
async function download(id,name,alive){if(!/^[1-5]\.jpg$/.test(name))return null;const r=await run(()=>bucket().download(id+'/'+name),alive);return r&&!r.error&&r.data?r.data:null}
return {list,download};
})();
