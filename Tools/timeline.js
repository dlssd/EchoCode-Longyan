// The host toolbar supplies the existing play, pause, speed and stop controls.
function longyanTimeline(){
  let player,view,state;
  const clock=t=>Math.floor(t/60)+':'+String(Math.floor(t%60)).padStart(2,'0');
  function render(){
    if(!state||!view||view.dragging)return;
    const {ratio,elapsed,total,buffered,estimated,loading}=state;
    view.slider.value=String(Math.round(ratio*10000));
    const played=ratio*100+'%',loaded=Math.max(ratio,buffered)*100+'%';
    view.slider.style.background='linear-gradient(to right,#0d9488 '+played+',#80c9be '+played+' '+loaded+',#92929250 '+loaded+')';
    view.label.textContent=(loading?'缓冲中':clock(elapsed))+' / '+(estimated?'≈':'')+clock(total);
    view.slider.setAttribute('aria-valuetext',view.label.textContent);
  }
  return {
    attach(p){player=p;state=null},detach(p){if(player===p){player=null;state=null}},
    show(s){state=s;render()},
    mount(el){
      if(!el){view=null;return}
      el.replaceChildren();
      const row=document.createElement('div'),label=document.createElement('span'),slider=document.createElement('input');
      const v=view={label,slider,dragging:false};
      el.style.cssText='display:grid;justify-items:center;gap:2px;min-width:0';
      label.style.cssText='font-size:11px;font-variant-numeric:tabular-nums;white-space:nowrap';
      label.textContent='准备朗读…';
      row.style.cssText='display:flex;gap:5px;align-items:center;';
      slider.type='range';slider.min='0';slider.max='10000';slider.step='1';
      slider.setAttribute('aria-label','朗读进度');slider.title='按文字位置跳转，未合成部分需短暂等待';
      slider.style.cssText='appearance:none;cursor:pointer;height:5px;width:clamp(54px,13vw,180px);border-radius:4px;accent-color:#0d9488;background:#92929250';
      slider.oninput=()=>{v.dragging=true;label.textContent='跳到 '+Math.round(slider.value/100)+'%'};
      slider.onchange=()=>{v.dragging=false;player?.seek(slider.value/10000);render()};
      slider.onpointercancel=slider.onblur=()=>{v.dragging=false;render()};
      function button(n){
        const b=document.createElement('button');
        b.type='button';b.textContent=n<0?'−10':'+10';
        b.title=(n<0?'后退':'快进')+' 10 秒';b.setAttribute('aria-label',b.title);
        b.style.cssText='cursor:pointer;font-size:12px;padding:3px;border-radius:5px;font-weight:600';
        b.onclick=()=>player?.skip(n);return b;
      }
      row.append(button(-10),slider,button(10));el.append(label,row);render();
    }
  }
}
