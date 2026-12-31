import asyncio, sys
sys.path.insert(0,'/tmp/h83')
from playwright.async_api import async_playwright
from site_ import *
async def main():
    async with async_playwright() as p:
        b,pg=await launch(p)
        pg.on('console',lambda m: print('CON',m.text[:200],flush=True) if 'SCRIPT' in m.text else None)
        await pg.goto('https://local.test/claudegodot/index.html',timeout=200000,wait_until='domcontentloaded')
        await pg.wait_for_timeout(60000)
        await pg.screenshot(path='w1.jpg',timeout=200000)
        await pg.touchscreen.tap(844-70,30); await pg.wait_for_timeout(10000)   # SKIP INTRO
        await pg.screenshot(path='w2.jpg',timeout=200000)
        await b.close()
asyncio.run(main())
