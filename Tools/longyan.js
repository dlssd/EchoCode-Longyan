function Pn(text,voice,speed,language) {
  const origin='http://127.0.0.1:49873', headers={'X-Echo':'AUTH_TOKEN'};
  const ac=new AbortController(), audio=new Audio();
  const opts={headers,signal:ac.signal,redirect:'error',cache:'no-store',credentials:'omit'};
  let resolve,reject,started=false,paused=false,url;
  const finished=new Promise((yes,no)=>{resolve=yes;reject=no});
  // Bound the session-only audio cache by bytes, age and entry count.
  const cache=Pn.recent??=new Map();
  function remember(part,blob){
    cache.set(part,{blob,until:Date.now()+300000});
    let bytes=0;
    for(const entry of cache.values())bytes+=entry.blob.size;
    while(bytes>16*1024*1024||cache.size>24){
      const key=cache.keys().next().value;
      bytes-=cache.get(key).blob.size;
      cache.delete(key);
    }
  }
  const lyStore=Pn.store??{};
  const chars=Array.from(text.trim()),parts=[];
  for(let i=0;i<chars.length;){
    const limit=[34,72,144][parts.length]??240;
    let end=Math.min(i+limit,chars.length);
    if(chars.length-end<(parts.length?18:7))end=chars.length;
    if(end<chars.length){
      for(const punctuation of ['。！？；!?\n','，、：, ']){
        let j=end;
        while(j>i+limit*.55&&!punctuation.includes(chars[j-1]))j--;
        if(j>i+limit*.55){end=j;break}
      }
    }
    const chunk=chars.slice(i,end).join('');
    if(chunk.trim())parts.push(chunk);
    i=end;
  }
  function clear(){audio.pause();audio.removeAttribute('src');if(url) URL.revokeObjectURL(url);url=null}
  function fail(err){if(ac.signal.aborted)return;ac.abort();clear();reject(err)}
  async function synth(part){
    for(const [key,item] of cache)if(item.until<=Date.now())cache.delete(key);
    const hit=cache.get(part);
    if(hit)return hit.blob;
    const check=await fetch(origin+'/ready',opts);
    if(!check.ok||await check.text()!=='PROOF_TOKEN')throw Error('本机语音工具配对失败，请检查 T3Longyan');
    const res=await fetch(origin+'/voice',{...opts,method:'POST',body:part});
    if(!res.ok)throw Error('龙颜合成失败，请检查钥匙串授权、网络或百炼额度');
    const blob=await res.blob();
    if(!ac.signal.aborted&&blob.size>44)remember(part,blob);
    return blob;
  }
  // Offsets use UTF-16, matching T3's Markdown source map.
  let cursor=0,index=0,epoch=0,ready=false,offset=0,last=-1;
  const listeners=new Set(),lengths=[],known=[],starts=[],inflight=new Map();
  const sentences=Array.from(text.matchAll(/[^。！？!?\n]+[。！？!?\n]*|[。！？!?\n]+/gu));
  for(const part of parts){
    const start=text.indexOf(part,cursor);
    starts.push(start);cursor=start+part.length;
    lengths.push(Math.max(1,Array.from(part).length/5));
  }
  const sum=n=>lengths.slice(0,n).reduce((a,b)=>a+b,0);
  const position=()=>ready?Math.max(0,audio.currentTime||0):offset;
  const fraction=()=>Math.min(1,position()/lengths[index]||0);
  function paint(){
    if(ac.signal.aborted||!parts.length)return;
    const at=starts[index]+Math.floor(fraction()*Math.max(0,parts[index].length-1));
    const sentence=sentences.find(m=>m.index+m[0].length>at);
    if(ready&&sentence&&sentence.index!==last){
      last=sentence.index;
      for(const cb of listeners)cb({start:last,end:last+sentence[0].length});
    }
    lyStore.timeline?.show({
      ratio:at/text.length, elapsed:sum(index)+position(), total:sum(parts.length),
      buffered:(starts[index]+(ready?parts[index].length:0)+(cache.has(parts[index+1])?parts[index+1].length:0))/text.length,
      estimated:known.filter(Boolean).length<parts.length,loading:!ready
    });
  }
  function load(n){
    if(!inflight.has(n)){
      const work=synth(parts[n]).then(blob=>{
        if(blob.size>44){lengths[n]=(blob.size-44)/48000;known[n]=true}
        return {blob}
      },error=>({error})).finally(()=>inflight.delete(n));
      inflight.set(n,work);
    }
    return inflight.get(n);
  }
  function prepare(){
    if(!paused&&!ac.signal.aborted&&index+1<parts.length)load(index+1).then(paint);
  }
  async function go(n,ratio=0){
    if(ac.signal.aborted)return;
    const id=++epoch;
    if(n>=parts.length){clear();resolve();return}
    if(n===index&&ready){
      audio.currentTime=ratio*lengths[n];paint();return;
    }
    clear();ready=false;index=n;offset=ratio*lengths[n];paint();
    const item=await load(n);
    if(id!==epoch||ac.signal.aborted)return;
    if(item.error)throw item.error;
    url=URL.createObjectURL(item.blob);audio.src=url;audio.playbackRate=speed;
    offset=ratio*lengths[n];
    if(offset)audio.currentTime=offset;
    ready=true;paint();
    if(!paused){
      try{await audio.play()}catch(e){if(id===epoch&&!paused)throw e}
      if(id===epoch)prepare();
    }
  }
  function jump(value){
    const at=Math.max(0,Math.min(text.length-1,value));
    let n=starts.length-1;
    while(n>0&&starts[n]>at)n--;
    if(n<0)return false;
    go(n,Math.max(0,Math.min(.999,(at-starts[n])/parts[n].length))).catch(fail);
    return true;
  }
  const controls={
    seek:f=>jump(Math.floor(f*text.length)),
    skip:seconds=>{
      let t=Math.max(0,sum(index)+position()+seconds),n=0;
      while(n<lengths.length-1&&t>=lengths[n])t-=lengths[n++];
      go(n,Math.min(.999,t/lengths[n])).catch(fail);
    }
  };
  lyStore.timeline?.attach(controls);
  const release=()=>lyStore.timeline?.detach(controls);
  finished.then(release,release);
  audio.ontimeupdate=paint;
  audio.onended=()=>go(index+1).catch(fail);
  audio.onerror=()=>fail(Error('音频播放失败'));
  return {play:async()=>{paused=false;if(!started){started=true;go(0).catch(fail)}else if(url){await audio.play();prepare()}},
    setSpeed:rate=>{
      if(!Number.isFinite(rate)||rate<=0)return;
      speed=rate;audio.defaultPlaybackRate=rate;audio.playbackRate=rate;
    },
    seek:jump,
    pause:()=>{paused=true;audio.pause()},stop:()=>{ac.abort();clear();resolve()},finished,
    words:cb=>{listeners.add(cb);return ()=>listeners.delete(cb)}};
}
