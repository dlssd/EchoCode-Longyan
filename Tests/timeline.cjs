const fs=require('fs'),assert=require('assert/strict')
const src=fs.readFileSync('Tools/longyan.js','utf8')
const tick=()=>new Promise(r=>setImmediate(r))
let controls,frame,audio,plays=0,high,delayed,requests=[]
class Audio{
 constructor(){audio=this}
 set src(v){this.currentTime=0}
 pause(){}removeAttribute(){}
 async play(){plays++}
}
const fetch=async(url,opts)=>{
 if(url.endsWith('/ready'))return new Response('PROOF_TOKEN')
 requests.push(opts.body)
 if(requests.length===2)await new Promise(r=>delayed=r)
 return new Response(new Uint8Array(480044))
}
const Pn=Function('Audio','fetch','URL',src+';return Pn')(Audio,fetch,{createObjectURL:()=>1,revokeObjectURL(){}})
Pn.store={timeline:{attach(c){controls=c},show(s){frame=s},detach(){controls=null}}}
;(async()=>{
 const text=Array.from({length:150},(_,i)=>'第'+i+'个句子。').join('')
 const p=Pn(text,'',1.5)
 p.words(h=>high=h)
 await p.play();await tick()
 assert.equal(frame.elapsed,0);assert.equal(high.start,0)
 audio.currentTime=6;audio.ontimeupdate();assert.ok(high.start>0)
 p.pause();controls.skip(10);await tick();assert.equal(plays,1)
 controls.seek(.94);await tick();assert.ok(frame.ratio>.93)
 assert.equal(plays,1);assert.equal(requests.length,3)
 delayed();await tick();assert.ok(frame.ratio>.93);assert.equal(plays,1)
 await p.play();await tick();assert.equal(plays,2)
 controls.seek(0);await tick();assert.equal(frame.ratio,0)
 assert.equal(requests.length,3)
 audio.currentTime=3;controls.skip(-10);assert.equal(audio.currentTime,0)
 controls.skip(10);await tick();assert.equal(frame.elapsed,10)
 p.stop();await tick();assert.equal(controls,null)
 console.log('PASS skip ±10, highlights, seek while paused, stale request isolation, cached rewind')
})().catch(e=>{console.error(e);process.exitCode=1})
