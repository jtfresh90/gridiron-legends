# Builds claudegodot/editor/index.html: the web game (test98) opened on its own stadium
# editor, with a button that hands the design to the Godot build.
# usage: python3 make_editor.py test98_index.html out.html
import sys
s = open(sys.argv[1]).read()

def cut(a, b, new):
    global s
    i = s.index(a); j = s.index(b, i)
    s = s[:i] + new + s[j:]

def rep(a, new):
    global s
    assert a in s, a
    s = s.replace(a, new, 1)

# assets still come from test98
# before the first script, so every relative path resolves like it does in test98
i = s.index('<script')
s = s[:i] + '<base href="../../test98/">\n' + s[i:]

# replace the .glb download with a full hand-off: structure, seats, fans and field art
# the editor page must not install test98's offline cache
rep('navigator.serviceWorker.register("sw.js")', 'Promise.reject()')
cut('function stadExport(', 'function ribbonCanvas(', r'''function stadExport(t,ru,cb){if(!ok||!T.GLTFExporter)return cb(null,'This device cannot export.');try{
 const d0=detail;detail=2;try{if(FANS&&(!IMPA||!FANS.kinds||FANS.rp!==PPL.names.length))FANS=null;bakeFans();build({home:t,away:t,rules:ru});}finally{detail=d0;}spKey='';
 if(!FANS||!IMPA)return cb(null,'The crowd models are still loading. Try again in a moment.');
 scene.updateMatrixWorld(true);
 const vis=o=>{for(let p=o;p;p=p.parent)if(!p.visible)return false;return true;};
 const skip=new Set();scene.traverse(m=>{if(m.name==='kit'&&m.parent)skip.add(m.parent);});
 const skipped=o=>{for(let p=o;p;p=p.parent)if(skip.has(p))return true;return false;};
 const std=new Map(),conv=m=>{if(std.has(m))return std.get(m);const o=new T.MeshStandardMaterial({color:m.color?m.color.clone():new T.Color(1,1,1),roughness:.85,metalness:0,side:m.side,transparent:m.transparent,opacity:m.opacity,alphaTest:m.alphaTest||0,vertexColors:!!m.vertexColors});
  if(m.map&&m.map.image&&(m.map.image.width||0)>0)o.map=m.map;if(m.isMeshBasicMaterial)o.name='unlit';std.set(m,o);return o;};
 const root=new T.Group(),insts=[];let nin=0;
 scene.traverse(m=>{if(!m.isMesh||m.isSkinnedMesh||!vis(m)||skipped(m))return;const a=m.geometry.attributes;if(!a.position||a.cellO||a.iColA)return;const mats=[].concat(m.material);if(mats.every(q=>q.visible===false||(q.transparent&&q.opacity<.04)))return;if(mats.some(q=>q.isShaderMaterial))return;
  try{const g=new T.BufferGeometry(),src=m.geometry;g.setAttribute('position',a.position);if(a.normal)g.setAttribute('normal',a.normal);if(a.uv)g.setAttribute('uv',a.uv);if(a.color&&mats[0].vertexColors)g.setAttribute('color',a.color);g.setIndex(src.index);for(const q of src.groups)g.addGroup(q.start,q.count,q.materialIndex);if(!a.normal)g.computeVertexNormals();
   let mt=Array.isArray(m.material)&&g.groups.length?mats.map(conv):conv(mats[0]);
   if(a.seatPart){const tc=new T.Color(String(mats[0].customProgramCacheKey()).replace(/^seat(lo)?/,'')),C=new Float32Array(a.position.count*3);for(let i=0;i<a.position.count;i++){const p=a.seatPart.getX(i);C.set([.16+(tc.r-.16)*p,.17+(tc.g-.17)*p,.19+(tc.b-.19)*p],i*3);}g.setAttribute('color',new T.BufferAttribute(C,3));mt=new T.MeshStandardMaterial({color:0xffffff,vertexColors:true,roughness:.7,side:mats[0].side});}
   const add=(mx,k)=>{const c=new T.Mesh(g,k||mt);mx.decompose(c.position,c.quaternion,c.scale);root.add(c);};
   if(!m.isInstancedMesh){add(m.matrixWorld);return;}
   if(!m.count)return;const im=new T.Matrix4(),q=new T.Color();
   if(m.count>60){const list=[],C=[];for(let i=0;i<m.count;i++){m.getMatrixAt(i,im);im.premultiply(m.matrixWorld);list.push(im.elements.map(v=>+v.toFixed(3)));if(m.instanceColor){m.getColorAt(i,q);C.push([+q.r.toFixed(3),+q.g.toFixed(3),+q.b.toFixed(3)]);}}const id='inst_'+(nin++),c=new T.Mesh(g,mt);c.name=id;root.add(c);insts.push({id,m:list,c:C});}
   else for(let i=0;i<m.count;i++){m.getMatrixAt(i,im);const mx=im.clone().premultiply(m.matrixWorld);if(m.instanceColor){m.getColorAt(i,q);const k=Array.isArray(mt)?mt[0].clone():mt.clone();k.color.multiply(q);add(mx,k);}else add(mx);}
  }catch(e){}});
 const F=FANS,cards={};for(let kd=0;kd<F.kinds.length;kd++)for(const ps in F.kinds[kd].near){const g=F.kinds[kd].near[ps];if(!g||!g.attributes.cellO)continue;g.computeBoundingBox();const bb=g.boundingBox,c=g.attributes.cellO;cards[ps+kd]=[bb.min.x,bb.max.x,bb.min.y,bb.max.y,c.getX(0),c.getY(0)].map(v=>+v.toFixed(4));}
 const lv=F.kinds.map(K=>{const u=K.mat&&K.mat.uniforms;return u&&u.uLv?[u.uLv.value.toArray(),u.uLk.value.toArray()]:null;});
 const fans=[],v=new T.Vector3(),hex=c=>c&&c.r!=null?Math.round(c.r*255)*65536+Math.round(c.g*255)*256+Math.round(c.b*255):0;
 for(const g of FAN_GROUPS){g.parent.updateWorldMatrix(true,false);const sc=new T.Vector3().setFromMatrixScale(g.parent.matrixWorld);for(const f of g.fans){if(f.gone)continue;v.set(f.p[0],f.p[1]+(f.pose==='sit'?-.1:0),f.p[2]).applyMatrix4(g.parent.matrixWorld);fans.push([+v.x.toFixed(2),+v.y.toFixed(2),+v.z.toFixed(2),+(f.s*sc.y).toFixed(3),f.kd|0,f.pose,hex(f.shirt),hex(f.pants),hex(f.skin),hex(f.hair)]);}}
 const art=snow=>new Promise(res=>{const c=document.createElement('canvas');c.width=1024;c.height=2048;Art.field(c,t,ru,{away:t,snow});setTimeout(()=>{Art.field(c,t,ru,{away:t,snow});c.toBlob(b=>b.arrayBuffer().then(res),'image/png');},1200);});
 new T.GLTFExporter().parse(root,async glb=>{try{cb({glb,inst:JSON.stringify(insts),fans:JSON.stringify({cards,lv,fans}),field:await art(false),snow:await art(true),
   meta:JSON.stringify({name:t.name+' '+t.mascot,time:t.stad.time||'day',wx:t.stad.wx||'clear',indoor:!!(t.stad.roof&&!t.stad.roofOpen)})});}catch(e){cb(null,String(e));}},
  e=>cb(null,String(e)),{binary:true,onlyVisible:false});
 }catch(e){cb(null,String(e));}}
''')

# the button, and opening straight on the stadium editor
# the crowd is posed from the player rig and the people models: load them before building
s=s.replace('function stadExport(t,ru,cb){if(!ok||!T.GLTFExporter)return cb(null,\'This device cannot export.\');try{',
 'function stadExport(t,ru,cb,tries){if(!ok||!T.GLTFExporter)return cb(null,\'This device cannot export.\');\n tries=tries||0;if(!tries){try{loadChar();}catch(e){}try{loadPeopleAnim();}catch(e){}try{loadProps();}catch(e){}try{loadPeople(()=>{});}catch(e){}}\n if((PPL.st!==2||!CH.obj||!CH.clips||!CH.clips.idle)&&tries<240)return void setTimeout(()=>stadExport(t,ru,cb,tries+1),500);try{')
assert 'tries<240' in s

rep('function go(s){scr=s;view.pid=null;render();}', r'''function go(s){scr=s;view.pid=null;render();}
(function claudegodot(){
 const back=new URL('../',location.href);
 const bar=document.createElement('div');bar.style.cssText='position:fixed;left:0;right:0;bottom:0;z-index:99999;display:flex;gap:8px;padding:8px;background:rgba(6,10,20,.94)';
 const mk=(label,fn)=>{const b=document.createElement('button');b.textContent=label;b.style.cssText='flex:1;padding:14px;font:700 16px sans-serif;border:0;border-radius:8px;background:#e8b53a;color:#101010';b.onclick=fn;bar.appendChild(b);return b;};
 mk('Back to game',()=>{location.href=back.href;}).style.background='#44506a';
 const send=mk('Use this stadium in claudegodot',()=>{send.textContent='Building the stadium...';send.disabled=true;
  const fail=m=>{send.disabled=false;send.textContent='Use this stadium in claudegodot';alert(m||'That did not work.');};
  setTimeout(()=>window.__lazyExporter().catch(()=>false).then(()=>V.stadExport(editTeam(),E.RULES[view.prules||'pro'],(rec,why)=>{if(!rec)return fail(why);
   const q=indexedDB.open('claudegodot',1);q.onupgradeneeded=()=>q.result.createObjectStore('venue');q.onerror=()=>fail('Could not save on this device.');
   q.onsuccess=()=>{const x=q.result.transaction('venue','readwrite');x.objectStore('venue').put(rec,'custom');x.oncomplete=()=>{location.href=back.href+'?custom=1';};x.onerror=()=>fail('Not enough storage on this device.');};})),60);});
 addEventListener('load',()=>{document.body.appendChild(bar);document.body.style.paddingBottom='70px';
  setTimeout(()=>{try{const i=EXT.findIndex(t=>t.abbr==='BUF');view.edfrom='builder';view.bt=i<0?0:i;go('stadium');}catch(e){}},1500);});
})();''')

open(sys.argv[2], 'w').write(s)
