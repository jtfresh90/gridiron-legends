import asyncio,sys,json,base64,os
from playwright.async_api import async_playwright
JS=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'conv4.js')).read()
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
