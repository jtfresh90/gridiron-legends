# fake copy of the published site for headless checks
import subprocess, os, asyncio
REPO='/home/claude/gridiron-legends'
TYPES={'.js':'text/javascript','.mjs':'text/javascript','.html':'text/html','.json':'application/json','.wasm':'application/wasm','.png':'image/png'}
async def route(r):
    u=r.request.url
    if not u.startswith('https://local.test/'): return await r.abort()
    p=u[len('https://local.test/'):].split('?')[0]
    if p.endswith('/') or p=='': p+='index.html'
    ct=TYPES.get(os.path.splitext(p)[1],'application/octet-stream')
    if p=='test98/exp.html': f='/tmp/h83/ex/exp.html'
    elif p.startswith('claudegodot/editor/'): f='/tmp/h83/ed/'+p.split('editor/')[1]
    elif p.startswith('claudegodot/stadiums/'): f='/tmp/godotgame/'+p[len('claudegodot/'):]
    elif p.startswith('claudegodot/'): f='/tmp/godotgame/web/'+p[len('claudegodot/'):]
    else:
        x=subprocess.run(['git','-C',REPO,'show','origin/gh-pages:'+p],capture_output=True)
        if x.returncode: return await r.fulfill(status=404,body='')
        return await r.fulfill(body=x.stdout,content_type=ct)
    if not os.path.exists(f): return await r.fulfill(status=404,body='')
    await r.fulfill(path=f,content_type=ct)
async def launch(p,w=844,h=390,mobile=True):
    b=await p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox','--use-gl=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist'])
    cx=await b.new_context(viewport={'width':w,'height':h},has_touch=mobile,is_mobile=mobile,service_workers='block')
    await cx.route('**/*',route)
    pg=await cx.new_page()
    pg.on('pageerror',lambda e: print('ERR',str(e)[:300],flush=True))
    pg.on('response',lambda r: print('404',r.url,flush=True) if r.status==404 else None)
    pg.on('dialog',lambda d: (print('DIALOG',d.message,flush=True), asyncio.ensure_future(d.dismiss())))
    return b,pg
