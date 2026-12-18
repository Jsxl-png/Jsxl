/* 鹏の触摸轨迹 · Pgg · browser-only interactive design preview */
(() => {
'use strict';
const $ = id => document.getElementById(id), $$ = selector => [...document.querySelectorAll(selector)];
const labels = {focus:'聚焦',jellyfish:'水母',tiger:'小虎',starlight:'星光'};
const base = {enabled:true, recordOnly:true, capturing:true, paused:false, style:'focus', useGif:false, gifSize:33, gifSpeed:.8, position:'center', captions:false, color:'#7954d4', multiColor:false, duration:.35, width:3.5, opacity:35};
const state = {...base}, diagnostics = {errors:[], loadedImages:0};
const palette = ['#7954d4','#27a48b','#e59a54','#2786dc','#de6396'];
const images = {}, pointers = new Map(), trails = []; let nextSlot = 0, raf = 0, demo = null, captionUntil = 0, toastTimer, customGif = null, gifSource = 'sample', gifEpoch = performance.now();
const canvas = $('pad'), ctx = canvas.getContext('2d'), sheet = new Image(); let cw = 0, ch = 0, dpr = 1;
function toast(message) { $('toast').textContent = message; $('toast').classList.add('visible'); clearTimeout(toastTimer); toastTimer = setTimeout(() => $('toast').classList.remove('visible'), 2700); }
function image(src) { const img = new Image(); img.onload = () => {diagnostics.loadedImages++; requestDraw();}; img.onerror = () => diagnostics.errors.push('图片加载失败: '+src); img.src = src; return img; }
for (const name of Object.keys(labels)) images[name] = image('../assets/styles/'+name+'@3x.png');
sheet.onload = () => {diagnostics.loadedImages++;requestDraw();}; sheet.onerror = () => diagnostics.errors.push('轨道星序列图未加载'); sheet.src = '../assets/gif/orbit-star-spritesheet.png';
function reason() {
  if (!state.enabled) return '触摸轨迹未启用';
  if (state.paused) return '预览已暂停';
  if ($$('.blacklist-choice').some(el => el.checked && el.dataset.app === 'com.example.canvas')) return '当前模拟应用已被过滤';
  if (state.recordOnly && !state.capturing) return '等待模拟录屏或镜像';
  return '';
}
function status() {
  const blocked = reason(); $('blocked').hidden = !blocked; $('blockedTitle').textContent = blocked;
  $('status').textContent = blocked || ('预览运行中 · '+(state.capturing?'模拟录屏已开启':'普通显示模式'));
  $('statusDot').classList.toggle('off', !!blocked);
  $('pause').innerHTML = state.paused ? '<span aria-hidden="true">▷</span> 继续标注' : '<span aria-hidden="true">Ⅱ</span> 暂停标注';
  $('pause').setAttribute('aria-pressed', String(state.paused));
  $('blacklistCount').textContent = $$('.blacklist-choice').filter(el => el.checked).length;
  if (blocked) clear(false);
}
function setCaption(text, until = performance.now()+1100) { if (!state.captions) return; $('gestureText').textContent = text; $('gestureText').classList.add('visible'); captionUntil = until; requestDraw(); }
function activeCount() { let n=0; for (const p of pointers.values()) if (p.down) n++; return n; }
function count() { $('pointerCount').textContent = activeCount()+' 指'; }
function addPointer(id, x, y, now, isDemo=false) {
  if (reason()) return;
  if (!activeCount()) nextSlot=0;
  const p = {id,x,y,startX:x,startY:y,start:now,last:now,slot:nextSlot++,down:true,isDemo,distance:0};
  pointers.set(id,p); addPoint(p, now, true); $('onboarding').classList.add('used'); count(); setCaption(activeCount()>1?activeCount()+' 指 · 触摸':'轻点'); requestDraw();
}
function addPoint(p, now, first=false) {
  const color = state.multiColor ? palette[p.slot % palette.length] : state.color;
  trails.push({id:p.id,x:p.x,y:p.y,t:now,color,first});
}
function movePointer(id,x,y,now) {
  const p = pointers.get(id); if (!p || !p.down) return;
  p.distance+=Math.hypot(x-p.x,y-p.y);p.x=x;p.y=y;p.last=now;addPoint(p,now);
  if (p.distance>8) setCaption(activeCount()>1?activeCount()+' 指 · 拖动':'拖动', now+600);
  requestDraw();
}
function endPointer(id,now,cancelled=false) {
  const p=pointers.get(id);if(!p)return;p.down=false;p.ended=now;
  if (!cancelled) setCaption((p.distance>8?'拖动结束':now-p.start>500?'长按':'轻点')+(activeCount()?' · '+(activeCount()+1)+' 指':''));
  count();requestDraw();
}
function position(event) { const r=canvas.getBoundingClientRect();return {x:event.clientX-r.left,y:event.clientY-r.top}; }
canvas.addEventListener('pointerdown', event => {if(event.pointerType==='mouse'&&event.button!==0)return;event.preventDefault();if(reason())return;demo=null;for(const [id,p]of pointers)if(p.isDemo)pointers.delete(id);const {x,y}=position(event);addPointer(event.pointerId,x,y,performance.now());try{canvas.setPointerCapture(event.pointerId);}catch(_){} });
canvas.addEventListener('pointermove', event => { if(!pointers.get(event.pointerId)?.down)return;event.preventDefault();const samples=event.getCoalescedEvents?.()||[event];for(const e of samples){const {x,y}=position(e);movePointer(event.pointerId,x,y,performance.now());}});
canvas.addEventListener('pointerup', event => endPointer(event.pointerId,performance.now()));
canvas.addEventListener('pointercancel', event => endPointer(event.pointerId,performance.now(),true));
canvas.addEventListener('lostpointercapture', event => {if(pointers.get(event.pointerId)?.down)endPointer(event.pointerId,performance.now(),true);});
canvas.addEventListener('keydown', event => { if(event.key===' '||event.key==='Enter'){event.preventDefault();startDemo();} });
function resize() { const r=canvas.getBoundingClientRect();cw=r.width;ch=r.height;dpr=Math.min(2,window.devicePixelRatio||1);canvas.width=Math.round(cw*dpr);canvas.height=Math.round(ch*dpr);ctx.setTransform(dpr,0,0,dpr,0,0);requestDraw(); }
new ResizeObserver(resize).observe(canvas);
function clear(showHint=true) {demo=null;pointers.clear();trails.length=0;ctx.clearRect(0,0,cw,ch);count();$('gestureText').classList.remove('visible');captionUntil=0;if(showHint)$('onboarding').classList.remove('used');}
function requestDraw() {if(!raf)raf=requestAnimationFrame(draw);}
function startDemo() {
  if(reason()){toast(reason()+'，请先调整开关');return;}
  clear(false);demo={start:performance.now(),fingers:Number($('demoFingers').value),started:false};$('onboarding').classList.add('used');requestDraw();
}
function updateDemo(now) {
  if (!demo)return;
  const d=demo,u=Math.min(1,(now-d.start)/2200),ease=u*u*(3-2*u);
  for(let i=0;i<d.fingers;i++){
    const phase=i*.65,x=cw*(.16+.68*ease),y=ch*(.5-Math.sin(ease*Math.PI*2+phase)*.19)+(i-(d.fingers-1)/2)*24;
    const id='demo-'+i;if(!d.started)addPointer(id,x,y,now,true);else movePointer(id,x,y,now);
  }
  d.started=true;
  if(u>=1){for(let i=0;i<d.fingers;i++)endPointer('demo-'+i,now);demo=null;}
}
function drawSprite(p,now,alpha) {
  const size=state.gifSize, y=p.y-(state.position==='above'?size*.9:0);
  ctx.save();ctx.globalAlpha=alpha;
  const color=state.multiColor?palette[p.slot%palette.length]:state.color;
  ctx.beginPath();ctx.arc(p.x,p.y,5,0,Math.PI*2);ctx.fillStyle=color;ctx.globalAlpha=alpha*.4;ctx.fill();ctx.strokeStyle=color;ctx.lineWidth=1.4;ctx.stroke();ctx.globalAlpha=alpha;
  if(state.useGif){
    const elapsed=(now-gifEpoch)*state.gifSpeed;
    if(gifSource==='custom'&&customGif){const t=elapsed%customGif.total;let frame=customGif.frames[0];for(const f of customGif.frames){if(f.start>t)break;frame=f;}const ratio=customGif.width/customGif.height,w=ratio>=1?size:size*ratio,h=ratio>=1?size/ratio:size;ctx.drawImage(frame.image,p.x-w/2,y-h/2,w,h);}
    else if(sheet.complete&&sheet.naturalWidth){const index=Math.floor(elapsed/80)%16;ctx.drawImage(sheet,index*99,0,99,99,p.x-size/2,y-size/2,size,size);}
  }else{const img=images[state.style];if(img?.complete&&img.naturalWidth)ctx.drawImage(img,p.x-size/2,y-size/2,size,size);}
  ctx.restore();
}
function draw(now) {
  raf=0;ctx.clearRect(0,0,cw,ch);updateDemo(now);
  const life=state.duration*1000;
  while(trails.length&&now-trails[0].t>life)trails.shift();
  ctx.lineCap='round';ctx.lineJoin='round';ctx.lineWidth=state.width;
  const previous=new Map();
  for(const point of trails){const before=previous.get(point.id);if(before&&!point.first){const fade=Math.max(0,1-(now-point.t)/life);ctx.strokeStyle=point.color;ctx.globalAlpha=state.opacity/100*fade;ctx.beginPath();ctx.moveTo(before.x,before.y);ctx.lineTo(point.x,point.y);ctx.stroke();}previous.set(point.id,point);}
  ctx.globalAlpha=1;
  for(const [id,p]of pointers){if(!p.down&&now-p.ended>180){pointers.delete(id);continue;}const alpha=p.down?1:Math.max(0,1-(now-p.ended)/180);drawSprite(p,now,alpha);if(p.down&&now-p.start>500&&p.distance<8)setCaption(activeCount()>1?activeCount()+' 指 · 长按':'长按',now+100);}
  if(captionUntil&&now>captionUntil){$('gestureText').classList.remove('visible');captionUntil=0;}
  if(pointers.size||trails.length||demo||captionUntil)requestDraw();
}
const numeric=['gifSize','gifSpeed','duration','width','opacity'];
const checks=['enabled','recordOnly','capturing','captions','multiColor','useGif'];
function rangeValue(id){const value=state[id];return id==='gifSize'?value+' pt':id==='gifSpeed'?value.toFixed(2).replace(/0$/,'')+'×':id==='duration'?value.toFixed(2)+' s':id==='width'?value.toFixed(1)+' pt':value+'%';}
function selection(selector, attr, current){for(const el of $$(selector)){const selected=el.dataset[attr]===current;el.classList.toggle('selected',selected);el.setAttribute('aria-pressed',String(selected));}}
function updateGifSelection(){const use=state.useGif;$('gifSample').classList.toggle('selected',use&&gifSource==='sample');$('gifSample').setAttribute('aria-pressed',String(use&&gifSource==='sample'));$('gifCustom').classList.toggle('selected',use&&gifSource==='custom');$('gifCustom').setAttribute('aria-pressed',String(use&&gifSource==='custom'));$('styleName').textContent=use?(gifSource==='custom'?'自选 GIF':'轨道星 GIF'):labels[state.style];}
function sync(){
 for(const id of numeric){$(id).value=state[id];$(id+'Value').textContent=rangeValue(id);$(id).style.setProperty('--progress',((state[id]-Number($(id).min))/(Number($(id).max)-Number($(id).min))*100)+'%');}
 for(const id of checks)$(id).checked=state[id];
 selection('[data-style]','style',state.useGif?'':state.style);selection('[data-position]','position',state.position);selection('[data-color]','color',state.color);
 const color=$$('[data-color]').find(el=>el.dataset.color===state.color);$('colorName').textContent=color?.dataset.name||'自定义';
 if(!state.captions){$('gestureText').classList.remove('visible');captionUntil=0;}
 updateGifSelection();status();requestDraw();
}
function customMode(){selection('[data-preset]','preset','');$('presetDescription').textContent='当前：自定义 · '+state.duration.toFixed(2)+'s 拖尾 / '+state.width.toFixed(1)+'pt / '+state.opacity+'%';}
for(const id of numeric)$(id).addEventListener('input',()=>{state[id]=Number($(id).value);customMode();sync();});
for(const id of checks)$(id).addEventListener('change',()=>{state[id]=$(id).checked;if(['multiColor','captions'].includes(id))customMode();sync();});
for(const button of $$('[data-style]'))button.addEventListener('click',()=>{state.style=button.dataset.style;state.useGif=false;customMode();sync();startDemo();});
for(const button of $$('[data-position]'))button.addEventListener('click',()=>{state.position=button.dataset.position;customMode();sync();});
for(const button of $$('[data-color]'))button.addEventListener('click',()=>{state.color=button.dataset.color;customMode();sync();});
const presets={
 tutorial:{style:'focus',useGif:false,duration:.55,width:4.5,opacity:55,captions:true,multiColor:false,gifSize:38,gifSpeed:.8,position:'center'},
 game:{style:'tiger',useGif:false,duration:.25,width:3,opacity:40,captions:false,multiColor:true,gifSize:33,gifSpeed:1,position:'above'},
 minimal:{style:'focus',useGif:false,duration:.15,width:2,opacity:25,captions:false,multiColor:false,gifSize:26,gifSpeed:.8,position:'center'}
};
const presetNames={tutorial:'教程 · 更长拖尾，配上清楚的手势字幕',game:'游戏 · 多指分色，触点上移不遮挡',minimal:'极简 · 更小触点，只留短暂提示'};
for(const button of $$('[data-preset]'))button.addEventListener('click',()=>{const key=button.dataset.preset;Object.assign(state,presets[key]);sync();selection('[data-preset]','preset',key);$('presetDescription').textContent=presetNames[key];toast('已应用「'+button.textContent.trim()+'」预设，仅作用于此预览');startDemo();});
$('pause').addEventListener('click',()=>{state.paused=!state.paused;status();});
$('clear').addEventListener('click',()=>clear());$('demo').addEventListener('click',startDemo);
$('reset').addEventListener('click',()=>{for(const id of ['duration','width','opacity'])state[id]=base[id];customMode();sync();toast('拖尾参数已还原：0.35s / 3.5pt / 35%');});
const dialog=$('blacklistDialog');$('blacklistOpen').addEventListener('click',()=>dialog.showModal());for(const id of ['blacklistClose','blacklistDone'])$(id).addEventListener('click',()=>dialog.close());dialog.addEventListener('click',e=>{if(e.target===dialog){const r=dialog.getBoundingClientRect();if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)dialog.close();}});
for(const choice of $$('.blacklist-choice'))choice.addEventListener('change',status);
$('gifSample').addEventListener('click',()=>{gifSource='sample';state.useGif=true;gifEpoch=performance.now();sync();startDemo();});
$('gifCustom').addEventListener('click',()=>{if(!customGif)return;gifSource='custom';state.useGif=true;gifEpoch=performance.now();sync();startDemo();});
$('gifFile').addEventListener('change',async()=>{
 const file=$('gifFile').files[0];if(!file)return;
 try{
  if(file.size>4*1024*1024)throw new Error('GIF 文件请控制在 4 MB 以内');
  const decoded=window.decodeLocalGIF(await file.arrayBuffer());
  customGif=decoded;gifSource='custom';state.useGif=true;gifEpoch=performance.now();
  $('gifCustom').hidden=false;$('removeGif').hidden=false;$('gifCustomName').textContent=file.name;
  const thumb=$('uploadThumb').getContext('2d');thumb.clearRect(0,0,72,72);const ratio=decoded.width/decoded.height,w=ratio>=1?64:64*ratio,h=ratio>=1?64/ratio:64;thumb.drawImage(decoded.frames[0].image,36-w/2,36-h/2,w,h);
  $('gifInfo').textContent='已在本地解码：'+decoded.width+'×'+decoded.height+' · '+decoded.frames.length+' 帧 · 原速 '+(decoded.total/1000).toFixed(2)+'s。速度滑块会改变逐帧播放节奏，不上传文件。';
  sync();startDemo();toast('GIF 已添加，只保留在当前页面内存');
 }catch(error){toast(error.message||'GIF 无法解码，请换一张试试');}finally{$('gifFile').value='';}
});
$('removeGif').addEventListener('click',()=>{customGif=null;gifSource='sample';$('gifCustom').hidden=true;$('removeGif').hidden=true;$('gifInfo').textContent='已移除上传素材。内置轨道星为原创 16 帧动画，可继续调速。';sync();toast('已从页面内存移除 GIF');});
const storageKey='PggTouchTracePreview.v1';
const savedKeys=['style','useGif','gifSize','gifSpeed','position','captions','color','multiColor','duration','width','opacity'];
$('save').addEventListener('click',()=>{try{const values={};for(const key of savedKeys)values[key]=state[key];values.useGif=state.useGif&&gifSource==='sample';localStorage.setItem(storageKey,JSON.stringify(values));$('restore').hidden=false;toast('样式已保存到本浏览器；上传 GIF 不会保存');}catch(_){toast('此环境不允许本地存储，设置仍可在本页使用');}});
$('restore').addEventListener('click',()=>{try{const saved=JSON.parse(localStorage.getItem(storageKey)||'{}');for(const key of savedKeys){const value=saved[key];if(numeric.includes(key)){const input=$(key);if(typeof value==='number'&&value>=Number(input.min)&&value<=Number(input.max))state[key]=value;}else if(['captions','multiColor','useGif'].includes(key)){if(typeof value==='boolean')state[key]=value;}else if(key==='style'&&labels[value])state[key]=value;else if(key==='position'&&['center','above'].includes(value))state[key]=value;else if(key==='color'&&/^#[0-9a-f]{6}$/i.test(value))state[key]=value;}gifSource='sample';customMode();sync();toast('已恢复本浏览器保存的样式');}catch(_){toast('没有可恢复的有效设置');}});
try{$('restore').hidden=!localStorage.getItem(storageKey);}catch(_){}
window.addEventListener('blur',()=>{for(const [id,p]of pointers)if(p.down&&!p.isDemo)endPointer(id,performance.now(),true);});
window.addEventListener('error',event=>diagnostics.errors.push(event.message||'未分类页面错误'));
window.PggPreview={state,diagnostics,startDemo,clear,snapshot:()=>({state:{...state},blocked:reason(),activePointers:activeCount(),trailPoints:trails.length,canvas:{width:cw,height:ch,dpr},customFrames:customGif?.frames.length||0,diagnostics:{...diagnostics}})};
sync();resize();
})();
