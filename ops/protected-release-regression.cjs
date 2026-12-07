const fs=require('node:fs');
const vm=require('node:vm');
const assert=require('node:assert/strict');
const path=require('node:path');
async function run(dir){
 const html=fs.readFileSync(path.join(dir,'index.html'),'utf8');
 const {version}=JSON.parse(fs.readFileSync(path.join(dir,'version.json'),'utf8'));
 const handlers={};
 const origin='https://pos.example.test';
 let offline=false;
 const ctx={URL,Response,fetch:async()=>{if(offline)throw Error('offline');return new Response(html);},self:{location:{origin},addEventListener:(name,fn)=>handlers[name]=fn},caches:{open:async()=>({put:async()=>{}}),match:async()=>new Response(html)}};
 vm.runInNewContext(fs.readFileSync(path.join(dir,'service-worker.js'),'utf8'),ctx);
 async function request(release){
  let response;
  handlers.fetch({request:{method:'GET',mode:'navigate',url:origin+'/index.html?release='+encodeURIComponent(release)},respondWith:p=>{response=p;}});
  assert.ok(response);
  return (await response).status;
 }
 assert.equal(await request(version),200);
 assert.equal(await request('0.0.0'),503);
 assert.equal(await request('invalid'),503);
 offline=true;
 assert.equal(await request(version),503);
 console.log(dir+': release handshake passed');
}
(async()=>{for(const dir of process.argv.slice(2))await run(dir);})().catch(e=>{console.error(e);process.exitCode=1;});
