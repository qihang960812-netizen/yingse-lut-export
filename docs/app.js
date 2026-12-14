'use strict';
(()=>{
const $=id=>document.getElementById(id);
const video=$('film'), picture=$('picture');
let screen=$('screen');
const clamp=(v,a=0,b=1)=>Math.min(b,Math.max(a,v));
const safeTitle=s=>s.replace(/[^\p{L}\p{N}_\- ]/gu,'').trim().slice(0,64)||'映色';
function parseTable(item){
  let n=0,lo=[0,0,0],hi=[1,1,1],data,q=0;
  const bad=()=>{throw Error('需要 2 至 65 阶的 3D .cube 色表。')};
  for(let line of item.table.split(/\r\n?|\n/)){
    line=line.split('#',1)[0].trim();
    if(!line)continue;
    const a=line.split(/\s+/);
    switch(a[0].toUpperCase()){
      case 'TITLE':continue;
      case 'DOMAIN_MIN':lo=a.slice(1).map(Number);continue;
      case 'DOMAIN_MAX':hi=a.slice(1).map(Number);continue;
      case 'LUT_3D_INPUT_RANGE':lo=Array(3).fill(+a[1]);hi=Array(3).fill(+a[2]);continue;
      case 'LUT_3D_SIZE':
        n=+a[1];if(!Number.isInteger(n)||n<2||n>65||data)bad();
        data=new Float32Array(n*n*n*4);continue;
    }
    if(!data||q>=data.length||a.length!==3)bad();
    for(let i=0;i<3;i++){let f=+a[i];if(!Number.isFinite(f)||Math.abs(f)>65504)bad();data[q++]=f}
    data[q++]=1;
  }
  if(!data||q!==data.length||lo.length!==3||hi.length!==3||lo.some((v,i)=>!Number.isFinite(hi[i]-v)||hi[i]<=v))bad();
  return {...item,n,lo,hi,data};
}
function mixedTable(lut,a){
  if(a===1)return lut.table;
  const {n,lo,hi,data}=lut;
  let rows=['# Yingse / '+lut.name+' '+Math.round(a*100)+'%','LUT_3D_SIZE '+n,'DOMAIN_MIN '+lo.join(' '),'DOMAIN_MAX '+hi.join(' ')];
  let p=0;
  for(let b=0;b<n;b++)for(let g=0;g<n;g++)for(let r=0;r<n;r++){
    const coords=[r,g,b];
    rows.push(coords.map((i,c)=>((1-a)*(lo[c]+i*(hi[c]-lo[c])/(n-1))+a*data[p+c]).toFixed(6)).join(' '));
    p+=4;
  }
  return rows.join('\n')+'\n';
}
// A 3D texture gives trilinear interpolation of the red-fastest .cube lattice.
function gpu(canvas,gl){
  const program=gl.createProgram();
  function shader(type,src){
    const s=gl.createShader(type);gl.shaderSource(s,src);gl.compileShader(s);
    if(!gl.getShaderParameter(s,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(s));
    gl.attachShader(program,s);gl.deleteShader(s);
  }
  shader(gl.VERTEX_SHADER,'#version 300 es\nout vec2 uv;void main(){vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(p*2.-1.,0.,1.);uv=vec2(p.x,1.-p.y);}');
  shader(gl.FRAGMENT_SHADER,'#version 300 es\nprecision highp float;precision highp sampler3D;in vec2 uv;out vec4 color;uniform sampler2D film;uniform sampler3D cube;uniform float n,a,cut;uniform vec3 lo,hi;void main(){vec3 c=texture(film,uv).rgb;vec3 index=(clamp((c-lo)/(hi-lo),0.,1.)*(n-1.)+.5)/n;vec3 graded=texture(cube,index).rgb;color=vec4(mix(c,graded,uv.x<cut?0.:a),1.);}');
  gl.linkProgram(program);if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program));
  gl.useProgram(program);
  const un=s=>gl.getUniformLocation(program,s);
  const uniform=Object.fromEntries(['n','a','cut','lo','hi'].map(k=>[k,un(k)]));
  [gl.TEXTURE_2D,gl.TEXTURE_3D].forEach((target,i)=>{
    gl.activeTexture(gl.TEXTURE0+i);gl.bindTexture(target,gl.createTexture());
    for(const p of [gl.TEXTURE_MIN_FILTER,gl.TEXTURE_MAG_FILTER])gl.texParameteri(target,p,gl.LINEAR);
    for(const p of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T,...(i?[gl.TEXTURE_WRAP_R]:[])])gl.texParameteri(target,p,gl.CLAMP_TO_EDGE);
    gl.uniform1i(un(i?'cube':'film'),i);
  });
  let last;
  return {hardware:true,draw(img,lut,a=1,cut=0){
    if(gl.isContextLost())throw Error('图形处理被中断，请刷新后重试。');
    if(last!==lut){
      const {n,lo,hi,data}=lut;
      gl.activeTexture(gl.TEXTURE1);gl.texImage3D(gl.TEXTURE_3D,0,gl.RGBA16F,n,n,n,0,gl.RGBA,gl.FLOAT,data);
      gl.uniform1f(uniform.n,n);gl.uniform3fv(uniform.lo,lo);gl.uniform3fv(uniform.hi,hi);last=lut;
    }
    gl.activeTexture(gl.TEXTURE0);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,img);
    gl.uniform1f(uniform.a,a);gl.uniform1f(uniform.cut,cut);
    gl.viewport(0,0,canvas.width,canvas.height);gl.drawArrays(gl.TRIANGLES,0,3);
  },dispose(){gl.getExtension('WEBGL_lose_context')?.loseContext()}};
}
// Fallback uses the same eight-node interpolation without requiring WebGL.
function software(canvas){
  const context=canvas.getContext('2d',{alpha:false,willReadFrequently:true});
  let last,ix,fx;
  return {hardware:false,draw(img,lut,a=1,cut=0){
    const {width:w,height:h}=canvas;
    context.drawImage(img,0,0,w,h);
    if(cut>=1||a===0)return;
    const frame=context.getImageData(0,0,w,h),pixels=frame.data;
    const {data:d,n,lo,hi}=lut;
    if(last!==lut){
      ix=new Uint32Array(768);fx=new Float32Array(768);
      for(let k=0;k<3;k++)for(let v=0;v<256;v++){
        const u=clamp((v/255-lo[k])/(hi[k]-lo[k]))*(n-1),b=Math.min(n-2,Math.floor(u));
        ix[k*256+v]=b*4*n**k;fx[k*256+v]=u-b;
      }
      last=lut;
    }
    const skip=4*Math.round(cut*w),s=n*4,t=n*s;
    for(let y=0;y<h;y++){
      for(let p=y*w*4+skip,end=(y+1)*w*4;p<end;p+=4){
        const r=pixels[p],g=pixels[p+1]+256,b=pixels[p+2]+512;
        const base=ix[r]+ix[g]+ix[b],x=fx[r],u=fx[g],v=fx[b];
        for(let c=0;c<3;c++){
          const i=base+c;
          const m=(d[i]*(1-x)+d[i+4]*x)*(1-u)+(d[i+s]*(1-x)+d[i+s+4]*x)*u;
          const h=(d[i+t]*(1-x)+d[i+t+4]*x)*(1-u)+(d[i+t+s]*(1-x)+d[i+t+s+4]*x)*u;
          pixels[p+c]=pixels[p+c]*(1-a)+(m*(1-v)+h*v)*a*255;
        }
      }
    }
    context.putImageData(frame,0,0);
  },dispose(){}};
}
function renderer(canvas){
  const gl=canvas.getContext('webgl2',{alpha:false,preserveDrawingBuffer:true,antialias:false,premultipliedAlpha:false});
  return gl?gpu(canvas,gl):software(canvas);
}
const items=window.YINGSE_TABLES.map(parseTable);
function asVideo(encoded){
  const raw=atob(encoded),bytes=new Uint8Array(raw.length);
  for(let i=0;i<raw.length;i++)bytes[i]=raw.charCodeAt(i);
  return new Blob([bytes],{type:'video/mp4'});
}
const demo=asVideo(window.YINGSE_LOG);delete window.YINGSE_LOG;delete window.YINGSE_TABLES;
let examplePromise,stateID=0;
async function example(){
  // An ordinary file: link may open the video inside the frame instead of downloading.
  const action=stateID;
  if(!examplePromise)examplePromise=new Promise((ok,fail)=>{
    const script=document.createElement('script');script.src='media/example.js';
    script.onload=()=>{
      $('fallback').href=URL.createObjectURL(asVideo(window.YINGSE_EXAMPLE));
      delete window.YINGSE_EXAMPLE;script.remove();ok();
    };
    script.onerror=()=>{script.remove();fail()};
    document.head.append(script);
  });
  try{await examplePromise;if(action===stateID&&source===demo)$('fallback').hidden=false}
  catch{examplePromise=undefined}
}
let source,objectURL,selected=items[0],amount=1,mode='split',boundary=.35,active=false,busy=false,job,cancelled=false;
let painter=renderer(screen);
const buttons=[];
function select(lut){
  selected=lut;
  for(let i=0;i<buttons.length;i++)buttons[i].setAttribute('aria-pressed',items[i]===lut);
  $('gridSize').textContent=[lut.n,lut.n,lut.n].join(' × ');
  $('rightTag').textContent=lut.name;$('rightTag').title=lut.name;
  if(mode==='raw')view('after');else paint();
  if(!busy)notice('导出完整套色画面，不含分界线。');
}
function buildButtons(){
  buttons.forEach(b=>b.remove());buttons.length=0;
  for(const lut of items){
    const b=document.createElement('button'),pic=document.createElement('canvas'),label=document.createElement('span');
    b.type='button';b.className='look';pic.width=224;pic.height=126;pic.setAttribute('aria-hidden','true');
    label.textContent=lut.name;b.title=lut.name;b.append(pic,label);b.onclick=()=>select(lut);
    b.setAttribute('aria-pressed',lut===selected);$('looks').insertBefore(b,$('custom'));buttons.push(b);
  }
}
const thumbs=document.createElement('canvas');thumbs.width=224;thumbs.height=126;
const thumb=software(thumbs);
function pictures(){
  if(!active)return;
  const still=document.createElement('canvas');still.width=224;still.height=126;
  const factor=Math.max(224/video.videoWidth,126/video.videoHeight);
  const w=video.videoWidth*factor,h=video.videoHeight*factor;
  still.getContext('2d').drawImage(video,(224-w)/2,(126-h)/2,w,h);
  items.forEach((it,i)=>{
    thumb.draw(still,it);buttons[i].querySelector('canvas').getContext('2d').drawImage(thumbs,0,0);
  });
}
function paint(){
  if(!active||video.readyState<2)return;
  const cut=mode==='split'?boundary:mode==='raw'?1:0;
  try{painter.draw(video,selected,amount,cut)}
  catch(e){
    if(!painter.hardware)throw e;
    const replacement=screen.cloneNode(false);
    screen.replaceWith(replacement);screen=replacement;
    painter=software(screen);painter.draw(video,selected,amount,cut);
  }
  $('leftTag').hidden=cut*picture.clientWidth<63;
  $('rightTag').hidden=(1-cut)*picture.clientWidth<92;
}
function view(name){
  mode=name;picture.dataset.view=name;
  for(const b of document.querySelectorAll('button[data-view]'))b.setAttribute('aria-pressed',b.dataset.view===name);
  paint();
}
for(const b of document.querySelectorAll('button[data-view]'))b.onclick=()=>view(b.dataset.view);
function updateRange(el){el.style.setProperty('--value',100*(+el.value-Number(el.min))/(+el.max-Number(el.min))+'%')}
$('strength').oninput=e=>{
  amount=+e.target.value/100;$('amount').textContent=e.target.value+'%';updateRange(e.target);
  if(mode==='raw')view('after');else paint();
  notice('导出完整套色画面，不含分界线。');
};
$('split').oninput=e=>{
  boundary=+e.target.value/100;picture.style.setProperty('--pos',boundary*100+'%');paint();
};
function clock(t){
  const two=n=>String(Math.floor(n)).padStart(2,'0');
  return two(t/60)+':'+two(t%60);
}
function time(){
  $('now').textContent=clock(video.currentTime);$('timeline').value=video.currentTime;updateRange($('timeline'));
}
$('timeline').oninput=e=>{if(active){video.currentTime=+e.target.value;time()}};
function setIcon(id,symbol,title){
  $(id).querySelector('use').setAttribute('href','#'+symbol);$(id).setAttribute('aria-label',title);
}
$('toggle').onclick=()=>{
  if(!active)return;
  if(video.paused)video.play().catch(()=>notice('请点击播放，或换用其他视频。'));
  else video.pause();
};
$('audio').onclick=()=>{
  video.muted=!video.muted;
  setIcon('audio',video.muted?'muted':'sound',video.muted?'取消静音':'静音');
};
let raf=0,prev=-1;
function frame(){
  if(video.currentTime!==prev){time();paint();prev=video.currentTime}
  if(!video.paused)raf=video.requestVideoFrameCallback?video.requestVideoFrameCallback(frame):requestAnimationFrame(frame);
}
function stopFrames(){
  if(video.cancelVideoFrameCallback)video.cancelVideoFrameCallback(raf);else cancelAnimationFrame(raf);
}
video.onplay=()=>{setIcon('toggle','pause','暂停');stopFrames();frame()};
video.onpause=()=>{setIcon('toggle','play','播放');stopFrames();if(active){paint();time()}};
video.onended=()=>{setIcon('toggle','play','重新播放');time()};
video.onseeked=()=>{time();paint()};
video.ontimeupdate=time;
document.addEventListener('visibilitychange',()=>{if(document.hidden)video.pause()});
window.addEventListener('message',e=>{if(e.source===parent&&e.data==='yingse:pause')video.pause()});
function disable(){
  ['toggle','timeline','saveMovie'].forEach(id=>$(id).disabled=busy||!active);
  for(const el of [...buttons,$('add'),$('sample'),$('custom'),$('importNew'),$('strength'),$('saveCube')])if(el)el.disabled=busy;
}
function load(blob){
  active=false;video.pause();disable();source=blob;
  const sample=source===demo;
  if(objectURL)URL.revokeObjectURL(objectURL);
  $('loading').hidden=false;$('loading').textContent=sample?'正在准备索尼 A7M5 样片…':'正在读取视频…';
  $('camera').textContent=sample?'索尼 A7M5':blob.name;
  $('spec').textContent=sample?'S-Log3 / S-Gamut3.Cine':'';
  $('sample').hidden=sample;
  $('res').textContent='';$('now').textContent='00:00';$('end').textContent='--:--';
  video.src=objectURL=URL.createObjectURL(source);
  video.load();
  notice('导出完整套色画面，不含分界线。');
}
video.onloadeddata=()=>{
  if(!video.videoWidth||!video.videoHeight||!Number.isFinite(video.duration))return video.onerror();
  const scale=Math.min(1,(painter.hardware?1600:800)/Math.max(video.videoWidth,video.videoHeight));
  screen.width=Math.round(video.videoWidth*scale);screen.height=Math.round(video.videoHeight*scale);
  $('res').textContent=video.videoWidth+' × '+video.videoHeight+(source===demo?' · 25 fps':'');
  $('timeline').max=video.duration;$('end').textContent=clock(video.duration+.001);
  active=true;time();paint();pictures();$('loading').hidden=true;disable();
};
video.onerror=()=>{active=false;disable();if(source===demo)example();$('loading').hidden=false;$('loading').textContent='浏览器无法读取这个格式，请选择 H.264 MP4 视频。'};
$('add').onclick=()=>$('file').click();
$('file').onchange=e=>{const blob=e.target.files[0];if(blob&&!busy)load(blob);e.target.value=''};
$('sample').onclick=()=>load(demo);
$('custom').onclick=()=>$('cubeInput').click();
$('cubeInput').onchange=async e=>{
  const blob=e.target.files[0];e.target.value='';
  if(!blob||busy)return;
  try{
    if(blob.size>32*1024*1024||!blob.name.toLowerCase().endsWith('.cube'))throw Error('请选择 3D .cube 色表。');
    const item=parseTable({name:safeTitle(blob.name.replace(/\.cube$/i,'')),file:blob.name,table:await blob.text()});
    if(busy)return;
    items[5]=item;buildButtons();pictures();select(item);
    $('custom').hidden=true;
    if(!$('importNew')){
      const b=document.createElement('button');b.id='importNew';b.textContent='更换色表';b.onclick=$('custom').onclick;
      $('gridSize').hidden=true;$('gridSize').after(b);
    }
  }catch(err){notice(err.message)}
};
let downloadURL;
function notice(msg){
  $('notice').textContent=msg;
  stateID++;$('fallback').hidden=true;
  $('saveAgain').hidden=true;
}
function deliver(blob,name,what){
  if(downloadURL)URL.revokeObjectURL(downloadURL);
  const link=$('saveAgain');
  link.href=downloadURL=URL.createObjectURL(blob);link.download=name;
  notice(what+'已生成，'+(blob.size/1048576).toFixed(1)+' MB');
  link.hidden=false;link.click();
}
$('saveCube').onclick=()=>{
  const name=amount===1?selected.file:safeTitle(selected.name)+'-'+Math.round(amount*100)+'.cube';
  deliver(new Blob([mixedTable(selected,amount)],{type:'application/octet-stream'}),name,'LUT ');
};
$('cancel').onclick=async()=>{
  cancelled=true;
  $('cancel').hidden=true;notice('正在取消…');
  if(job?.state==='executing')await job.cancel().catch(()=>{});
};
$('saveMovie').onclick=async()=>{
  if(busy||!active)return;
  if(!window.VideoEncoder||!window.VideoDecoder||!window.Mediabunny){
    notice('请用新版 Chrome 或 Mac 版导出 MP4。');if(source===demo)example();return;
  }
  busy=true;cancelled=false;disable();video.pause();
  const lut=selected,mix=amount,src=source;
  const scale=Math.min(1,1920/Math.max(video.videoWidth,video.videoHeight),1080/Math.min(video.videoWidth,video.videoHeight));
  const even=v=>Math.max(2,Math.round(v*scale/2)*2);
  const outputCanvas=document.createElement('canvas');
  const w=outputCanvas.width=even(video.videoWidth),h=outputCanvas.height=even(video.videoHeight);
  const label=$('saveMovie').querySelector('span');
  label.textContent='准备导出…';$('progress').value=0;$('progress').hidden=$('cancel').hidden=false;
  notice('正在处理 '+w+' × '+h+' 视频…');
  let input,exporter;
  try{
    const {Input,BlobSource,ALL_FORMATS,Output,Mp4OutputFormat,BufferTarget,Conversion}=Mediabunny;
    input=new Input({formats:ALL_FORMATS,source:new BlobSource(src)});
    const aud=await input.getPrimaryAudioTrack();
    const output=new Output({format:new Mp4OutputFormat({fastStart:'in-memory'}),target:new BufferTarget()});
    exporter=painter.hardware?renderer(outputCanvas):software(outputCanvas);
    job=await Conversion.init({input,output,tracks:'primary',tags:{},video:{
      codec:'avc',bitrate:Math.round(clamp(w*h*5.4,1700000,12000000)),width:w,height:h,fit:'contain',forceTranscode:true,
      allowTransformationMetadata:false,keyFrameInterval:1,
      process(sample){
        exporter.draw(sample.toCanvasImageSource(),lut,mix,0);
        return outputCanvas;
      }
    },audio:{codec:'aac'}});
    if(cancelled){notice('已取消导出。');return}
    if(!job.isValid||!job.utilizedTracks.some(t=>t.type==='video')||(aud&&!job.utilizedTracks.some(t=>t.type==='audio'))){
      throw Error('MP4 encoding unavailable for this input.');
    }
    job.onProgress=n=>{
      $('progress').value=n;label.textContent='正在导出 '+Math.min(99,Math.round(n*100))+'%';
    };
    await job.execute();
    if(cancelled){notice('已取消导出。');return}
    const blob=new Blob([output.target.buffer],{type:'video/mp4'});
    const stem=src===demo?'映色-索尼A7M5口播':safeTitle(src.name.replace(/\.[^.]+$/,''));
    deliver(blob,stem+'-'+safeTitle(lut.name)+(mix===1?'':'-'+Math.round(mix*100)) +'.mp4','MP4 ');
  }catch(e){
    if(cancelled)notice('已取消导出。');
    else{
      console.warn('MP4 export',e);
      notice(src===demo?'当前浏览器暂不能编码 MP4，请使用新版 Chrome 或 Mac 版。':'导出失败，请换用较短的 H.264 视频或 Mac 版。');
      if(src===demo)example();
    }
  }finally{
    input?.dispose();exporter?.dispose();job=null;busy=false;
    $('progress').hidden=$('cancel').hidden=true;label.textContent='导出套色视频';disable();
  }
};
buildButtons();select(items[0]);updateRange($('strength'));load(demo);
function sizing(){
  if(parent!==window)parent.postMessage({channel:'yingse',height:Math.ceil($('studio').getBoundingClientRect().height)},'*');
  paint();
}
new ResizeObserver(sizing).observe($('studio'));
window.addEventListener('load',sizing);
})();
