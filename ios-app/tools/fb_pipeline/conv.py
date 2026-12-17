import asyncio,sys,json,base64
from playwright.async_api import async_playwright
JS=r"""async()=>{const T=THREE;const log=[];
 const g=await new Promise((r,j)=>new T.GLTFLoader().load('file:///tmp/fv/player.glb',r,undefined,j));const pl=g.scene;pl.updateMatrixWorld(true);
 let ref=null;const src=[];pl.traverse(m=>{if(m.isSkinnedMesh){if(!ref)ref=m;src.push(m);}});
 // source verts in world rest space + weights
 const P=[],SI=[],SW=[],SN=[];let bad=0;for(const m of src){const pa=m.geometry.attributes.position,si=m.geometry.attributes.skinIndex,sw=m.geometry.attributes.skinWeight;if(!si)continue;
   // map this mesh's joint indices to the reference skeleton's bone order
   const map=m.skeleton.bones.map(b=>ref.skeleton.bones.indexOf(b));
   const nmA=m.geometry.attributes.normal,nmat=new T.Matrix3().getNormalMatrix(m.matrixWorld);const v=new T.Vector3(),nv=new T.Vector3();for(let i=0;i<pa.count;i++){v.fromBufferAttribute(pa,i).applyMatrix4(m.matrixWorld);P.push(v.x,v.y,v.z);if(nmA){nv.fromBufferAttribute(nmA,i).applyMatrix3(nmat).normalize();SN.push(nv.x,nv.y,nv.z);}else SN.push(0,0,0);const ii=[si.getX(i),si.getY(i),si.getZ(i),si.getW(i)].map(q=>map[q]),ww=[sw.getX(i),sw.getY(i),sw.getZ(i),sw.getW(i)];for(let q=0;q<4;q++){if(ii[q]<0){ii[q]=0;ww[q]=0;bad++;}}SI.push(...ii);SW.push(...ww);}}log.push('bad joint refs '+bad);
 const NP=P.length/3;log.push('src verts '+NP);
 const CS=2;const grid=new Map();const key=(x,y,z)=>(Math.floor(x/CS)+512)+','+(Math.floor(y/CS)+512)+','+(Math.floor(z/CS)+512);
 for(let i=0;i<NP;i++){const k=key(P[i*3],P[i*3+1],P[i*3+2]);let a=grid.get(k);if(!a){a=[];grid.set(k,a);}a.push(i);}
 const K=4;
 function weightsFor(x,y,z,nx,ny,nz){const cx=Math.floor(x/CS),cy=Math.floor(y/CS),cz=Math.floor(z/CS);let best=[];for(let r=1;r<=40;r++){best=[];for(let dx=-r;dx<=r;dx++)for(let dy=-r;dy<=r;dy++)for(let dz=-r;dz<=r;dz++){const a=grid.get((cx+dx+512)+','+(cy+dy+512)+','+(cz+dz+512));if(!a)continue;for(const i of a){let d=(P[i*3]-x)**2+(P[i*3+1]-y)**2+(P[i*3+2]-z)**2;const dn=SN[i*3]*nx+SN[i*3+1]*ny+SN[i*3+2]*nz;if(dn<0.2)d=d*(1+(0.2-dn)*30)+4;best.push([d,i]);}}if(best.length>=K*3)break;}
   best.sort((a,b)=>a[0]-b[0]);best=best.slice(0,K);const acc={};let tot=0;for(const [d,i] of best){const w0=1/(Math.sqrt(d)+.3);for(let q=0;q<4;q++){const j=SI[i*4+q],w=SW[i*4+q]*w0;if(w>0){acc[j]=(acc[j]||0)+w;tot+=w;}}}
   const e=Object.entries(acc).sort((a,b)=>b[1]-a[1]).slice(0,4);let s=0;for(const [,w] of e)s+=w;const idx=[0,0,0,0],wt=[0,0,0,0];e.forEach(([j,w],q)=>{idx[q]=+j;wt[q]=w/s;});return [idx,wt];}
 // alignment: mannequin frame -> player world rest
 const S=0.006351145067397072; // measured: mannequin height -> player height
 const pb=new T.Box3();for(const m of src){if(/shirt|covers|shoes|Eyes/.test(m.name))continue;pb.expandByObject(m);}
 const items=JSON.parse(window.__ITEMS);
 const outMeshes=[];let ox=null,oy=null,oz=null;
 // alignment offset from mannequin feet/centre to player feet/centre
 const mfoot=window.__MFOOT; // [cx,minY,cz] of mannequin in raw units
 const plBoxAll=new T.Box3();for(const m of src){if(/Eyes/.test(m.name))continue;plBoxAll.expandByObject(m);}
 const pfoot=[(plBoxAll.min.x+plBoxAll.max.x)/2,plBoxAll.min.y,(plBoxAll.min.z+plBoxAll.max.z)/2];
 const inv=new T.Matrix4().copy(ref.matrixWorld).invert();
 for(const it of items){const url='file:///tmp/fv/m/'+it.f;let o;if(it.f.endsWith('.fbx'))o=await new Promise((r,j)=>new T.FBXLoader().load(url,r,undefined,j));else o=await new Promise((r,j)=>new T.OBJLoader().load(url,r,undefined,j));
  let mm=null;o.traverse(m=>{if(m.isMesh&&!mm)mm=m;});o.updateMatrixWorld(true);
  const geo=mm.geometry.clone();geo.applyMatrix4(mm.matrixWorld);
  const pa=geo.attributes.position,n=pa.count;const si=new Uint16Array(n*4),sw=new Float32Array(n*4);
  const na=geo.attributes.normal;const v=new T.Vector3();for(let i=0;i<n;i++){v.fromBufferAttribute(pa,i);const nx=na?na.getX(i):0,ny=na?na.getY(i):0,nz=na?na.getZ(i):0;let x=(v.x-mfoot[0])*S+pfoot[0],y=(v.y-mfoot[1])*S+pfoot[1],z=(v.z-mfoot[2])*S+pfoot[2];const [idx,wt]=weightsFor(x,y,z,nx,ny,nz);for(let q=0;q<4;q++){si[i*4+q]=idx[q];sw[i*4+q]=wt[q];}v.set(x,y,z).applyMatrix4(inv);pa.setXYZ(i,v.x,v.y,v.z);}
  geo.setAttribute('skinIndex',new T.Uint16BufferAttribute(si,4));geo.setAttribute('skinWeight',new T.Float32BufferAttribute(sw,4));
  for(const a of Object.keys(geo.attributes)){if(!['position','normal','uv','skinIndex','skinWeight'].includes(a))geo.deleteAttribute(a);}
  if(!geo.attributes.normal)geo.computeVertexNormals();geo.groups=[];
  const geo2=T.BufferGeometryUtils.mergeVertices(geo,1e-3);log.push(it.n+' merged '+geo2.attributes.position.count);const sm=new T.SkinnedMesh(geo2,new T.MeshStandardMaterial({name:it.n}));sm.name=it.n;sm.bind(ref.skeleton,ref.bindMatrix);outMeshes.push(sm);log.push(it.n+' '+n+' verts, uv '+!!geo.attributes.uv);}
 // new scene: armature (clone of root) + new meshes
 const root=new T.Group();const armature=ref.skeleton.bones[0];let top=armature;while(top.parent&&top.parent!==pl)top=top.parent;
 pl.children.slice().forEach(c=>{if(c!==top)pl.remove(c);});
 // remove old skinned meshes from tree
 src.forEach(m=>{if(m.parent)m.parent.remove(m);});
 const holder=ref.parent||pl;for(const m of outMeshes){pl.add(m);m.matrix.copy(ref.matrix);m.matrixAutoUpdate=false;m.matrixWorld.copy(ref.matrixWorld);}
 pl.updateMatrixWorld(true);
 const ex=await new Promise((r,j)=>new T.GLTFExporter().parse(pl,r,{binary:true,onlyVisible:false,includeCustomExtensions:false}));
 const u8=new Uint8Array(ex);let s='';for(let i=0;i<u8.length;i+=32768)s+=String.fromCharCode.apply(null,u8.subarray(i,i+32768));
 return {log,b64:btoa(s)};}"""
async def main(items,out,mfoot):
    async with async_playwright() as p:
        b=await p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox','--allow-file-access-from-files','--use-gl=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist'])
        pg=await b.new_page()
        pg.on('console',lambda m:print('C',m.text[:300]) if 'rror' in m.text else None)
        pg.on('pageerror',lambda e:print('PE',str(e)[:300]))
        await pg.goto('file:///tmp/fv/v.html')
        for f in ['GLTFLoader.js','GLTFExporter.js','BufferGeometryUtils.js']:await pg.add_script_tag(path='/tmp/fv/'+f)
        await pg.evaluate("(a)=>{window.__ITEMS=a[0];window.__MFOOT=a[1];}",[json.dumps(items),mfoot])
        r=await pg.evaluate(JS)
        print('\n'.join(r['log']))
        open(out,'wb').write(base64.b64decode(r['b64']));print(out)
        await b.close()
items=json.load(open(sys.argv[1]));mfoot=json.loads(sys.argv[3])
asyncio.run(main(items,sys.argv[2],mfoot))
