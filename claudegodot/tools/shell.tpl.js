async()=>{const b64=ab=>{const u=new Uint8Array(ab);let s='';for(let i=0;i<u.length;i+=32768)s+=String.fromCharCode.apply(null,u.subarray(i,i+32768));return btoa(s);};
 const txt=o=>b64(new TextEncoder().encode(JSON.stringify(o)).buffer);
 const out={info:{}};const click=async(q)=>{const x=document.querySelector(q);x&&x.click();await new Promise(r=>setTimeout(r,2500));};
 const bt=__g.EXT.find(t=>t.abbr==='BUF');Object.assign(bt.stad,__PRESET__);
 const x=[...document.querySelectorAll('[data-a]')].find(e=>/exhibition|play now/i.test(e.textContent));x&&x.click();await new Promise(r=>setTimeout(r,3000));
 await click('[data-a=exstart]'); await new Promise(r=>setTimeout(r,100000));
 await window.__lazyExporter();const T=window.THREE,D=__V()._dbg2();D.scene.updateMatrixWorld(true);
 const vis=o=>{for(let p=o;p;p=p.parent)if(!p.visible)return false;return true;};
 const skip=new Set();D.scene.traverse(m=>{if(m.name==='kit'&&m.parent){skip.add(m.parent);}});
 const skipped=o=>{for(let p=o;p;p=p.parent)if(skip.has(p))return true;return false;};
 const std=new Map(),conv=m=>{if(std.has(m))return std.get(m);const o=new T.MeshStandardMaterial({color:m.color?m.color.clone():new T.Color(1,1,1),roughness:.85,metalness:0,side:m.side,transparent:m.transparent,opacity:m.opacity,alphaTest:m.alphaTest||0,vertexColors:!!m.vertexColors});
  if(m.map&&m.map.image&&(m.map.image.width||0)>0){o.map=m.map;}if(m.isMeshBasicMaterial){o.name='unlit';}std.set(m,o);return o;};
 const root=new T.Group(),insts=[];let nm=0,nsk=0,nin=0,fail=0;
 D.scene.traverse(m=>{if(!m.isMesh||__SKIN__||!vis(m)||skipped(m))return;let g=m.geometry;const a=g.attributes;if(!a.position||a.cellO||a.iColA)return;const mats=[].concat(m.material);if(mats.every(q=>q.visible===false||(q.transparent&&q.opacity<.04)))return;if(mats.some(q=>q.isShaderMaterial))return;
  try{const ng=new T.BufferGeometry();
   if(m.isSkinnedMesh){const P=new Float32Array(a.position.count*3),v=new T.Vector3();m.skeleton.update();for(let i=0;i<a.position.count;i++){v.fromBufferAttribute(a.position,i);m.applyBoneTransform(i,v);P.set([v.x,v.y,v.z],i*3);}ng.setAttribute('position',new T.BufferAttribute(P,3));if(a.uv)ng.setAttribute('uv',a.uv);ng.setIndex(g.index);for(const q of g.groups)ng.addGroup(q.start,q.count,q.materialIndex);ng.computeVertexNormals();nsk++;g=ng;}
   else{ng.setAttribute('position',a.position);if(a.normal)ng.setAttribute('normal',a.normal);if(a.uv)ng.setAttribute('uv',a.uv);if(a.color&&mats[0].vertexColors)ng.setAttribute('color',a.color);ng.setIndex(g.index);for(const q of g.groups)ng.addGroup(q.start,q.count,q.materialIndex);if(!a.normal)ng.computeVertexNormals();g=ng;}
   let mt=Array.isArray(m.material)&&g.groups.length?mats.map(conv):conv(mats[0]);if(a.seatPart){const tc=new T.Color(String(mats[0].customProgramCacheKey()).replace(/^seat(lo)?/,'')),C=new Float32Array(a.position.count*3);for(let i=0;i<a.position.count;i++){const p=a.seatPart.getX(i);C.set([.16+(tc.r-.16)*p,.17+(tc.g-.17)*p,.19+(tc.b-.19)*p],i*3);}g.setAttribute('color',new T.BufferAttribute(C,3));mt=new T.MeshStandardMaterial({color:0xffffff,vertexColors:true,roughness:.7,side:mats[0].side});}
   const add=(mx)=>{const c=new T.Mesh(g,mt);mx.decompose(c.position,c.quaternion,c.scale);root.add(c);nm++;};
   if(m.isInstancedMesh){if(!m.count)return;const im=new T.Matrix4();if(m.count>60){const L=[];for(let i=0;i<m.count;i++){m.getMatrixAt(i,im);im.premultiply(m.matrixWorld);L.push(im.elements.map(v=>+v.toFixed(3)));}const id='inst_'+(nin++);const c=new T.Mesh(g,mt);c.name=id;root.add(c);const C=[];if(m.instanceColor){const q=new T.Color();for(let i=0;i<m.count;i++){m.getColorAt(i,q);C.push([+q.r.toFixed(3),+q.g.toFixed(3),+q.b.toFixed(3)]);}}insts.push({id,m:L,c:C});}else for(let i=0;i<m.count;i++){m.getMatrixAt(i,im);if(m.instanceColor){const q=new T.Color();m.getColorAt(i,q);const k=Array.isArray(mt)?mt[0].clone():mt.clone();k.color.multiply(q);const c=new T.Mesh(g,k);im.clone().premultiply(m.matrixWorld).decompose(c.position,c.quaternion,c.scale);root.add(c);nm++;}else add(im.clone().premultiply(m.matrixWorld));}}
   else add(m.matrixWorld);}catch(e){fail++;out.info.err=String(e);}});
 out.info.n={nm,nsk,nin,fail};
 out['env.glb']=await new Promise(res=>new T.GLTFExporter().parse(root,r=>res(b64(r)),e=>{out.info.gltf=String(e);res(null)},{binary:true,onlyVisible:false}));
 out['inst.json']=txt(insts);
 const I=window.__impa(),ren=I.ren,F=I.FANS,AW=2048,AH=2048;
 for(const [k,rt] of [['fan_col',I.IMPA.col],['fan_msk',I.IMPA.msk]]){const buf=new Uint8Array(AW*AH*4);ren.readRenderTargetPixels(rt,0,0,AW,AH,buf);const c=document.createElement('canvas');c.width=AW;c.height=AH;const cx=c.getContext('2d'),id=cx.createImageData(AW,AH);
  for(let y=0;y<AH;y++){const row=buf.subarray((AH-1-y)*AW*4,(AH-y)*AW*4);id.data.set(row,y*AW*4);}cx.putImageData(id,0,0);out[k+'.png']=c.toDataURL().split(',')[1];}
 const cards={};for(let kd=0;kd<F.kinds.length;kd++)for(const ps in F.kinds[kd].near){const key=ps+kd,g=F.kinds[kd].near[ps];if(!g||!g.attributes.cellO)continue;g.computeBoundingBox();const bb=g.boundingBox,c=g.attributes.cellO;cards[key]=[bb.min.x,bb.max.x,bb.min.y,bb.max.y,c.getX(0),c.getY(0)].map(v=>+v.toFixed(4));}
 const lv=[],G=window.__fg;for(const K of F.kinds){const u=K.mat&&K.mat.uniforms;lv.push(u&&u.uLv?[u.uLv.value.toArray(),u.uLk.value.toArray()]:null);}
 const fans=[],v=new T.Vector3(),hex=c=>c&&c.r!=null?Math.round(c.r*255)*65536+Math.round(c.g*255)*256+Math.round(c.b*255):0;
 for(const g of G){g.parent.updateWorldMatrix(true,false);const sc0=new T.Vector3().setFromMatrixScale(g.parent.matrixWorld);for(const f of g.fans){if(f.gone)continue;v.set(f.p[0],f.p[1]+(f.pose==='sit'?-.1:0),f.p[2]).applyMatrix4(g.parent.matrixWorld);fans.push([+v.x.toFixed(2),+v.y.toFixed(2),+v.z.toFixed(2),+(f.s*sc0.y).toFixed(3),f.kd|0,f.pose,hex(f.shirt),hex(f.pants),hex(f.skin),hex(f.hair)]);}}
 out.info.nf=fans.length;
 out['fans.json']=txt({cards,lv,fans});
 return out;}
