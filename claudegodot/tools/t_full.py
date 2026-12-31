import asyncio, time, sys
sys.path.insert(0,'/tmp/h83')
from playwright.async_api import async_playwright
from site_ import *
async def main():
    async with async_playwright() as p:
        b,pg=await launch(p)
        await pg.goto('https://local.test/claudegodot/editor/index.html',timeout=200000,wait_until='domcontentloaded')
        await pg.wait_for_selector('[data-a=tshp][data-v=horse]',timeout=200000); await pg.wait_for_timeout(8000)
        await pg.evaluate("document.querySelector('[data-a=tshp][data-v=horse]').click()"); await pg.wait_for_timeout(8000)
        await pg.screenshot(path='e2.jpg',timeout=200000)
        t=time.time()
        await pg.get_by_text('Use this stadium in claudegodot').click(timeout=60000,no_wait_after=True)
        await pg.wait_for_url('**?custom=1',timeout=400000,wait_until='commit'); print('sent in',round(time.time()-t),'s')
        await pg.wait_for_timeout(120000)
        await pg.screenshot(path='e3.jpg',timeout=200000)
        await pg.touchscreen.tap(844-60,28); await pg.wait_for_timeout(8000)
        await pg.screenshot(path='e4.jpg',timeout=200000)
        await b.close()
asyncio.run(main())
