"""Render *.dc.html artboards to PNG (strips support.js and the dc script). usage: render.py <srcdir> <outdir>"""
import sys, os, re, asyncio
from playwright.async_api import async_playwright
src, out = sys.argv[1], sys.argv[2]; os.makedirs(out, exist_ok=True)
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch()
        for f in sorted(os.listdir(src)):
            if not f.endswith('.dc.html'): continue
            s = open(os.path.join(src, f)).read()
            s = s.replace('<script src="./support.js"></script>', '')
            s = re.sub(r'<script type="text/x-dc".*?</script>', '', s, flags=re.S)
            m = re.search(r'"\$preview":\{"width":(\d+),"height":(\d+)\}', open(os.path.join(src, f)).read())
            w, h = (int(m.group(1)), int(m.group(2))) if m else (1280, 900)
            pg = await b.new_page(device_scale_factor=2, viewport={'width': w, 'height': h})
            await pg.set_content(s); await pg.wait_for_timeout(300)
            await pg.screenshot(path=os.path.join(out, f.replace('.dc.html', '.png')), full_page=True)
            print('rendered', f); await pg.close()
        await b.close()
asyncio.run(main())
