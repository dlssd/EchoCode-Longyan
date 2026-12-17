const fs=require('fs'), assert=require('assert/strict')
const root=process.argv[2],read=f=>fs.readFileSync(root+'/'+f+'.js'+(process.argv[3]||''),'utf8')
const s=read('readAloud-CKQhffdX'),chat=read('ChatView-CJEK4jYa'),settings=read('_chat.settings.voice-C1oToO6d')
const store=s.slice(s.indexOf('const lyRates='),s.indexOf('export{tn as a'))
const player=s.slice(s.indexOf('function Pn('),s.indexOf('var Fn=[',s.indexOf('function Pn(')))
let current,requests=0,plays=0,local=new Map()
class Audio{
 constructor(){current=this}
 pause(){}removeAttribute(){}
 async play(){plays++}
}
const fetch=async(u,o)=>{
 if(!o.body)return new Response(s.match(/check.text\(\)!=='([^']+)'/)[1])
 requests++;return new Response('a'.repeat(100))
}
const load=()=>Function('Rn','localStorage','Audio','fetch','URL',store+player+';return {lyStore,Pn}')({},{getItem:k=>local.get(k),setItem:(k,v)=>local.set(k,v)},Audio,fetch,{createObjectURL:()=>String(requests),revokeObjectURL(){}})
const {lyStore,Pn}=load()
const toolbar=Function('fb','a','return '+chat.match(/O=(e=>\{if\(a.provider===`system`\)return fb.longyan.change\(e\);[^\n]*?fb.setSpeed\(t\)\})/)[1])({longyan:lyStore},{provider:'system'})
const prefs=Function('Ut','r','return '+settings.match(/onValueChange:(e=>\{if\(r.provider===`system`\)return Ut.longyan.change\(e\);e&&L\(\{speed:Number\(e\)\}\)\})/)[1])({longyan:lyStore},{provider:'system'})
const tick=()=>new Promise(r=>setImmediate(r))
;(async()=>{
 const p=Pn('测试变速。'.repeat(40),'',1)
 await p.play();await tick()
 const src=current.src,n=requests
 current.currentTime=3.14
 for(const change of [toolbar,prefs]){
   for(const rate of lyStore.rates){change(String(rate));assert.equal(current.playbackRate,rate);assert.equal(current.currentTime,3.14);assert.equal(current.src,src);assert.equal(plays,1);assert.equal(requests,n)}
 }
 assert.equal(current.playbackRate,2)
 current.onended();await tick();assert.equal(current.playbackRate,2)
 p.pause();toolbar('1.75');assert.equal(plays,2);await p.play();assert.equal(current.playbackRate,1.75)
 p.stop();await tick();assert.equal(load().lyStore.get(),1.75)
 console.log('PASS both compiled menu handlers, same position and URL, no extra requests, pause/resume, next segment, persisted preference')
})().catch(e=>{console.error(e.message.slice(0,70));process.exitCode=1})
