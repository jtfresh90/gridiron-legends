import asyncio,sys,json,base64
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox','--allow-file-access-from-files','--use-gl=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist'])
        pg=await b.new_page(viewport={'width':1600,'height':700})
        pg.on('console',lambda m:print('C',m.text[:200]) if 'rror' in m.text else None)
        await pg.goto('file:///tmp/fv/v.html')
        await pg.add_script_tag(path='/tmp/fv/GLTFLoader.js')
        js="""async()=>{const T=THREE;const sc=new T.Scene();sc.background=new T.Color(0x4a505c);sc.add(new T.HemisphereLight(0xffffff,0x555555,1.0));const dl=new T.DirectionalLight(0xffffff,.8);dl.position.set(100,200,300);sc.add(dl);
 const cv=document.querySelector('canvas');const R=new T.WebGLRenderer({canvas:cv,preserveDrawingBuffer:true,antialias:true});R.setSize(1600,700,false);
 const g=await new Promise((r,j)=>new T.GLTFLoader().load('file:///tmp/fv/'+window.__F,r,undefined,j));const pl=g.scene;sc.add(pl);
 const cols={m_body:0xd9a37e,m_head:0xd9a37e,m_legs:0xd9a37e,m_shoes:0xf0f0f0,jersey:0x2a56c8,pants:0xf2f2f2,socks:0x2a56c8,undersocks:0xffffff};
 const SH=window.__SHOW;pl.traverse(m=>{if(m.isMesh){const base=m.name.replace(/_.*/,'');if(SH&&!SH.includes(m.name)&&!/^m_/.test(m.name))m.visible=false;m.material=new T.MeshStandardMaterial({color:cols[m.name]||cols[base]||(m.name.startsWith('jersey')?0xc83a2a:m.name.startsWith('pants')?0xf2f2f2:m.name.startsWith('socks')?0x2a56c8:0xdddddd),roughness:.7,skinning:!!m.isSkinnedMesh,side:T.DoubleSide});}});
 const mix=new T.AnimationMixer(pl);const out=[];
 const info={clips:g.animations.map(c=>c.name+':'+c.duration.toFixed(1))};
 const cam=new T.PerspectiveCamera(28,1600/700,1,5000);
 const shots=[[0,0],[1,.5]];
 const acts=g.animations.slice(0,1);
 const bn={};pl.traverse(o=>{if(o.isBone)bn[o.name.replace('mixamorig','')]=o;});const P=[[],[['LeftUpLeg','x',-1.0],['RightUpLeg','x',.5],['LeftLeg','x',1.3],['LeftArm','z',.6],['RightArm','x',-1.2],['Spine1','x',.5]],[['Spine','x',.9],['Spine1','x',.5],['LeftArm','x',-1.6],['RightArm','x',-1.6],['Head','x',.3],['LeftUpLeg','z',.5]]];const rest={};for(const k in bn)rest[k]=bn[k].quaternion.clone();
 for(const [ci,t] of [[0,0],[1,0],[2,0]]){for(const k in bn)bn[k].quaternion.copy(rest[k]);for(const [n,ax,an] of P[ci]){const q=new T.Quaternion().setFromAxisAngle(new T.Vector3(ax=='x'?1:0,0,ax=='z'?1:0),an);bn[n].quaternion.multiply(q);}
   
   pl.updateMatrixWorld(true);cam.position.set(0,100,380);cam.lookAt(0,95,0);R.render(sc,cam);out.push(cv.toDataURL('image/jpeg',.85));}
 return {info,out};}"""
        await pg.evaluate('window.__SHOW='+sys.argv[2]);await pg.evaluate('window.__F="%s"'%sys.argv[1]);r=await pg.evaluate(js);print(json.dumps(r['info']))
        [open('/tmp/fv/pose%d.jpg'%i,'wb').write(base64.b64decode(d.split(',')[1])) for i,d in enumerate(r['out'])]
        await b.close()
asyncio.run(main())
