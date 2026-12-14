(()=>{
'use strict';
const $=s=>document.querySelector(s),all=s=>Array.from(document.querySelectorAll(s));
const viewer=$('#cinema'), player=$('#movie'),studio=$('#studio'),hero=$('#layers');
const reduce=matchMedia('(prefers-reduced-motion: reduce)');
let motion=!reduce.matches,visible=true;
function pauseStudio(){studio.contentWindow?.postMessage('yingse:pause','*')}
window.addEventListener('message',e=>{
 if(e.source!==studio.contentWindow||e.data?.channel!=='yingse')return;
 const h=e.data.height;if(Number.isFinite(h)&&h>200&&h<2400)studio.style.height=Math.ceil(h)+'px';
});
new IntersectionObserver(([entry])=>{if(!entry.isIntersecting)pauseStudio()}).observe(studio);
const motionBtn=$('#motion');
const motionIcon=()=>{
 const label=motion?'暂停色板动画':'播放色板动画';
 motionBtn.setAttribute('aria-label',label);motionBtn.title=label;
 motionBtn.querySelector('use').setAttribute('href',motion?'#pause':'#play');
};
function sync(){
 motionIcon();
 if(motion&&visible&&!document.hidden&&!viewer.open){
  hero.muted=true;
  hero.play().catch(e=>{if(e.name!=='AbortError'){motion=false;motionIcon()}});
 }else hero.pause();
}
motionBtn.onclick=()=>{motion=!motion;sync()};
new IntersectionObserver(([e])=>{visible=e.isIntersecting;sync()}).observe(hero);
reduce.addEventListener('change',()=>{motion=!reduce.matches;sync();draw()});
document.addEventListener('visibilitychange',()=>{
 if(document.hidden){player.pause();pauseStudio()}sync();
});
let focusBack=null,pending=null;
const nav=all('[data-seek]');
function setTime(){
 if(pending!==null&&player.readyState>=1){player.currentTime=pending;pending=null}
}
function update(){
 let chapter=nav.filter(c=>+c.dataset.seek<=player.currentTime+.04).pop();
 nav.forEach(c=>{if(c===chapter)c.setAttribute('aria-current','true');else c.removeAttribute('aria-current')});
}
player.addEventListener('loadedmetadata',setTime);
player.addEventListener('timeupdate',update);
player.addEventListener('seeked',update);
function nativeSubtitles(){
 const ts=Array.from(player.textTracks);
 if(ts.some(t=>['subtitles','captions'].includes(t.kind)))return;
 if(!window.VTTCue||!window.yingseLines)return;
 const sub=player.addTextTrack('subtitles','简体中文','zh');
 for(const [a,b,t] of window.yingseLines)sub.addCue(new VTTCue(a,b,t));
 sub.mode='hidden';
}
player.addEventListener('loadedmetadata',nativeSubtitles,{once:true});
function watch(at,from){
 if(!viewer.open){focusBack=from;pauseStudio();viewer.showModal();hero.pause();$('#exit').focus({preventScroll:true})}
 pending=at;setTime();player.play().catch(()=>{});update();
}
all('[data-film]').forEach(b=>b.onclick=()=>watch(+b.dataset.film,b));
nav.forEach(b=>b.onclick=()=>watch(+b.dataset.seek,b));
viewer.addEventListener('close',()=>{
 player.pause();pending=null;sync();if(focusBack?.isConnected)focusBack.focus({preventScroll:true});
});
$('#exit').onclick=()=>{player.pause();viewer.close()};
viewer.addEventListener('click',e=>{if(e.target!==viewer)return;
 const r=viewer.getBoundingClientRect();
 if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)viewer.close();
});
const opts=all('[data-choice]'),captions=all('.descriptions > div');
function choose(i){
 opts.forEach((b,k)=>b.setAttribute('aria-pressed',String(i===k)));
 captions.forEach((d,k)=>d.hidden=i!==k);
 $('#see-export').dataset.film=i===3?'46.5':'35.5';
 $('#see-export span').textContent=i===3?'看如何保存色表':'看 Mac 版导出步骤';
}
opts.forEach((b,i)=>{
 b.onclick=()=>choose(i);
 b.onkeydown=e=>{
  if(!['ArrowRight','ArrowLeft'].includes(e.key))return;
  e.preventDefault();
  const idx=(i+(e.key==='ArrowLeft'?3:1))%4;
  opts[idx].focus({preventScroll:true});choose(idx)
 };
});
// Sample the grid, project the RGB coordinates and sort back to front.
const grid=$('#grid'),ctx=grid.getContext('2d');
const dots=[];const steps=10;
for(let i=0;i<=steps;i++)for(let j=0;j<=steps;j++)for(let k=0;k<=steps;k++){
 dots.push([i/steps-.5,j/steps-.5,k/steps-.5,
  'rgb('+[i,j,k].map(n=>Math.round(32+n/steps*221)).join(',')+')']);
}
let yaw=.57,pitch=.43,dyaw=.57,dpitch=.43,anim=0;
function draw(){
 const w=grid.width;ctx.clearRect(0,0,w,w);
 const c=Math.cos(yaw),s=Math.sin(yaw),cp=Math.cos(pitch),sp=Math.sin(pitch);
 const projection=dots.map(([x,y,z,color])=>{
  const a=x*c-z*s,b=x*s+z*c,f=b*cp-y*sp,k=4.8/(4.8-f);
  return [w*(.5+a*.511*k),w*(.486+(y*cp+b*sp)*.511*k),f,w*(.0068+f*.0044)*k,color]
 }).sort((a,b)=>a[2]-b[2]);
 for(const [x,y,z,r,color] of projection){
  ctx.fillStyle=color;ctx.globalAlpha=.76+z*.29;
  ctx.beginPath();ctx.arc(x,y,r,0,2*Math.PI);ctx.fill();
  if(z>-.28){
   ctx.globalAlpha=.65;ctx.fillStyle='#fff';ctx.beginPath();ctx.arc(x-r*.24,y-r*.37,r*.215,0,2*Math.PI);ctx.fill()
  }
 }
 ctx.globalAlpha=1;
}
function ease(){
 anim=0;
 yaw+=(dyaw-yaw)*.11;pitch+=(dpitch-pitch)*.11;draw();
 if(!reduce.matches&&(Math.abs(dyaw-yaw)>.002||Math.abs(dpitch-pitch)>.002))anim=requestAnimationFrame(ease)
}
grid.addEventListener('pointermove',e=>{
 if(reduce.matches||e.pointerType==='touch')return;
 const b=grid.getBoundingClientRect();dyaw=.57+1.22*((e.clientX-b.left)/b.width-.5);dpitch=.43+.7*((e.clientY-b.top)/b.height-.5);if(!anim)ease()
});
grid.addEventListener('pointerleave',()=>{dyaw=.57;dpitch=.43;if(!anim)ease()});
draw();sync();

// A link shared from GitHub opens the same chapter player as the hero button.
function openFilmLink(){
  if(location.hash==='#film' && !viewer.open) document.querySelector('.actions [data-film]').click();
}
window.addEventListener('hashchange',openFilmLink);
viewer.addEventListener('close',()=>{
  if(location.hash==='#film') history.replaceState(null,'',location.pathname+location.search);
});
openFilmLink();
})();
