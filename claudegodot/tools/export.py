# python3 export.py name...   re-exports stadiums, crowd and field art into the Godot project
import asyncio, sys, base64
from playwright.async_api import async_playwright
sys.path.insert(0,'/tmp/h83'); import site_
NONE='{up:{e:false,w:false,n:false,s:false},up3:{e:false,w:false,n:false,s:false},suite:{e:false,w:false,n:false,s:false}}'
ALL='{e:true,w:true,n:true,s:true}'
PRE={'home':'{}','people':'{}',
 'small':"Object.assign({size:1,shape:'sides',roof:0,bleach:'all',track:1,press:'w',board:'end'},%s)"%NONE,
 'horseshoe':"{size:2,shape:'horse',roof:0,track:2,bleach:'none',press:'w',board:'endmid'}",
 'tiers':"{size:4,shape:'bowl',roof:0,up:%s,up3:%s,suite:%s,press:'both',track:0,board:'corners'}"%(ALL,ALL,ALL),
 'dome':"{size:3,shape:'bowl',roof:1,roofStyle:0,roofOpen:0}",
 'retract':"{size:3,shape:'bowl',roof:1,roofStyle:3,roofOpen:1,board:'halo',track:0}",
 'glass':"{size:3,shape:'bowl',roof:1,roofStyle:2,board:'center',track:0}"}
A='/tmp/godotgame/assets/'; S='/tmp/godotgame/stadiums/'
def dest(n,k):
    if n=='field': return A+k
    if n=='home': return A+k
    if n=='people': return A+'people.glb' if k=='env.glb' else None
    return {'env.glb':S+n+'.glb','inst.json':S+n+'_inst.json','fans.json':S+n+'_fans.json'}.get(k)
async def one(p,n):
    b,pg=await site_.launch(p,640,360,False)
    await pg.goto('https://local.test/test98/exp.html',timeout=180000); await pg.wait_for_function('window.__g',timeout=180000); await pg.wait_for_timeout(8000)
    if n=='field': js=open('/tmp/h83/field.js').read()
    else: js=open('/tmp/h83/shell.tpl.js').read().replace('__PRESET__',PRE[n]).replace('__SKIN__','!m.isSkinnedMesh' if n=='people' else 'm.isSkinnedMesh')
    r=await asyncio.wait_for(pg.evaluate(js),500)
    for k,v in r.items():
        if k=='info': print(n,str(v)[:300],flush=True); continue
        d=dest(n,k)
        if d and v: open(d,'wb').write(base64.b64decode(v))
    await b.close()
async def main():
    async with async_playwright() as p:
        sem=asyncio.Semaphore(2)
        async def g(n):
            async with sem:
                try: await one(p,n)
                except Exception as e: print('FAIL',n,str(e)[:400],flush=True)
        await asyncio.gather(*[g(n) for n in sys.argv[1:]])
asyncio.run(main())
