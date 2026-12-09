"""Render the replay board to frames via window.seek(t), then MP4. usage: frames.py <dc.html> <outdir> [fps] [dur]"""
import sys, os, re, asyncio, subprocess
from playwright.async_api import async_playwright
src, out = sys.argv[1], sys.argv[2]; fps = int(sys.argv[3]) if len(sys.argv) > 3 else 30; dur = float(sys.argv[4]) if len(sys.argv) > 4 else 14.0
os.makedirs(out, exist_ok=True)
async def main():
    s = open(src).read().replace('<script src="./support.js"></script>', '')
    s = re.sub(r'<script type="text/x-dc".*?</script>', '', s, flags=re.S)
    s = s.replace('<head>', '<head><script>window.__nostart=true;</script>', 1)
    async with async_playwright() as p:
        b = await p.chromium.launch(); pg = await b.new_page(viewport={'width': 1080, 'height': 1080}, device_scale_factor=1)
        await pg.set_content(s); await pg.wait_for_timeout(400)
        n = int(fps * dur)
        for k in range(n + 1):
            await pg.evaluate(f'window.seek({k/fps})')
            await pg.screenshot(path=f'{out}/f{k:04d}.png', clip={'x': 0, 'y': 0, 'width': 1080, 'height': 1080})
        await b.close()
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', str(fps), '-i', f'{out}/f%04d.png', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', '-movflags', '+faststart', f'{out}/replay.mp4'], check=True)
    print('done', n)
asyncio.run(main())
