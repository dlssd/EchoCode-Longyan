// T3 0.1.16 stores a maximum of 1.5 in server settings. Keep Longyan rates local.
const timeline=require("fs").readFileSync(__dirname+"/timeline.js","utf8")
const store=`
const lyRates=[0.75,1,1.25,1.5,1.75,2],lyObservers=new Set(),lyKey="longyan.rate.v1";
let lyRate=Number(localStorage.getItem(lyKey));
if(!lyRates.includes(lyRate))lyRate=null;
const lyStore=Rn.longyan={
 timeline:longyanTimeline(),rates:lyRates,get:()=>lyRate,watch:fn=>{lyObservers.add(fn);return ()=>lyObservers.delete(fn)},
 change(value){
   const rate=Number(value);
   if(!lyRates.includes(rate))return;
   lyRate=rate;
   try{localStorage.setItem(lyKey,String(rate))}catch{}
   for(const fn of lyObservers)fn();
 }
};
Pn.store=lyStore;
${timeline}
`
function update(file,s,record){
 function swap(a,b){
   if(record)return record.push([a,b]);
   if(s.split(a).length!==2)throw Error('T3 version mismatch: '+a)
   s=s.replace(a,()=>b)
 }
 if(file==='readAloud-CKQhffdX.js'){
   swap('function Pn(text,voice,speed,language) {','function Pn(text,voice,speed,language) {\n  speed=Pn.store.get()??speed;')
   swap('  const chars=Array.from(text.trim()),parts=[];',`  const unwatchRate=Pn.store.watch(()=>{
    speed=Pn.store.get();
    audio.defaultPlaybackRate=speed;
    audio.playbackRate=speed;
  });
  finished.then(unwatchRate,unwatchRate);
  const chars=Array.from(text.trim()),parts=[];`)
   swap('Ut(P.text.slice(L),c.provider===`system`?void 0:r)','Ut(P.text.slice(L),c.provider===`system`?Infinity:r)')
   swap('export{tn as a',store+'export{tn as a')
 }else if(file==='ChatView-CJEK4jYa.js'){
   swap('children:[b,S]', 'children:[b,a.provider===`system`?(0,$.jsx)(`div`,{ref:fb.longyan.timeline.mount}):S]')
   swap('a=Fc(qT),o=r.status','a=Fc(qT),ly=(0,Z.useSyncExternalStore)(fb.longyan.watch,fb.longyan.get),rate=a.provider===`system`?(ly??a.speed):a.speed,o=r.status')
   swap('let D=String(a.speed),O;','let D=String(rate),O;')
   swap('n.format(a.speed)','n.format(rate)')
   swap('let A=Y3,M=y.map','let A=Y3,M=(a.provider===`system`?fb.longyan.rates:y).map')
   swap('let t=Number(e);I({readAloud:{...a,speed:t}}),fb.setSpeed(t)','if(a.provider===`system`)return fb.longyan.change(e);let t=Number(e);I({readAloud:{...a,speed:t}}),fb.setSpeed(t)')
 }else if(file==='_chat.settings.voice-C1oToO6d.js'){
   swap('r=Oe(Zr),{environments:a}', 'r=Oe(Zr),ly=(0,Q.useSyncExternalStore)(Ut.longyan.watch,Ut.longyan.get),rate=r.provider===`system`?(ly??r.speed):r.speed,{environments:a}')
   swap('value:String(r.speed),onValueChange:e=>{e&&L({speed:Number(e)})}', 'value:String(rate),onValueChange:e=>{if(r.provider===`system`)return Ut.longyan.change(e);e&&L({speed:Number(e)})}')
   swap('n.format(r.speed)','n.format(rate)')
   swap('children:i.map(e=>(0,$.jsxs)($t,{value:String(e),children:[n.format(e)','children:(r.provider===`system`?Ut.longyan.rates:i).map(e=>(0,$.jsxs)($t,{value:String(e),children:[n.format(e)')
 }
 return s
}
module.exports=update
