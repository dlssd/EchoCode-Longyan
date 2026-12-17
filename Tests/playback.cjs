const assert=require('node:assert/strict'),fs=require('fs');
const src=fs.readFileSync('Tools/longyan.js','utf8');
let audio,requests=[],played=[],pending=[];
class Audio{
 constructor(){audio=this}
 pause(){}removeAttribute(){}
 async play(){played.push(this.src)}
}
const fetch=async(url,opts)=>url.endsWith('/ready')?new Response('PROOF_TOKEN'):new Promise(ok=>{
 requests.push(opts.body);pending.push(()=>ok(new Response(opts.body)))
})
const Pn=Function('Audio','fetch','URL',src+';return Pn')(Audio,fetch,{createObjectURL:b=>b.size,revokeObjectURL(){}})
const tick=()=>new Promise(r=>setImmediate(r))
;(async()=>{
 const text=Array.from({length:90},(_,i)=>i+'这是连续播放的测试句子。').join('')
 const p=Pn(text,'',1.5);await p.play();await tick()
 assert.equal(requests.length,1);assert.ok(requests[0].length<=40)
 pending.shift()();await tick();assert.equal(played.length,1);assert.equal(requests.length,2)
 audio.currentTime=3.75
 p.setSpeed(1.25)
 assert.equal(audio.playbackRate,1.25);assert.equal(audio.currentTime,3.75)
 assert.equal(played.length,1);assert.equal(requests.length,2)
 p.pause();p.setSpeed(1);assert.equal(played.length,1);pending.shift()();await tick();assert.equal(requests.length,2);await p.play()
 while(played.length<50){
   audio.onended();await tick();assert.equal(audio.playbackRate,1)
   if(!pending.length){audio.onended();break}
   pending.shift()();await tick()
 }
 await p.finished;assert.equal(requests.join(''),text)
 const repeat=Pn(text,'',1);const before=requests.length
 await repeat.play();await tick();assert.equal(requests.length,before);repeat.stop()
 const q=Pn('全新消息，测试取消。','',1);await q.play();await tick();q.stop();const n=played.length
 pending.shift()();await tick();assert.equal(played.length,n)
 console.log('PASS prefetch, continuity, pause, stop')
})().catch(e=>{console.error(e);process.exitCode=1})
