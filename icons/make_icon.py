# Draws the app icon: two account circles with swap arrows. Run: python make_icon.py
from PIL import Image, ImageDraw
S = 1024; k = 4; W = S * k
im = Image.new('RGBA', (W, W), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
d.rounded_rectangle((40*k, 40*k, (S-40)*k, (S-40)*k), radius=220*k, fill=(24, 24, 27))
OR, CR = (245, 110, 50), (250, 246, 240)
# two "accounts": head + shoulders
def person(cx, cy, col):
    d.ellipse(((cx-70)*k, (cy-150)*k, (cx+70)*k, (cy-10)*k), fill=col)
    d.pieslice(((cx-130)*k, (cy+20)*k, (cx+130)*k, (cy+280)*k), 180, 360, fill=col)
person(330, 470, CR); person(694, 470, OR)
# swap arrows above and below
def arrow(y, x0, x1, col):
    d.line((x0*k, y*k, x1*k, y*k), fill=col, width=44*k)
    s = 1 if x1 > x0 else -1
    d.polygon([((x1+s*40)*k, y*k), ((x1-s*30)*k, (y-62)*k), ((x1-s*30)*k, (y+62)*k)], fill=col)
arrow(250, 360, 640, OR); arrow(800, 664, 384, CR)
im = im.resize((S, S), Image.LANCZOS)
im.save('icon.png')
im.save('icon.ico', sizes=[(16,16),(24,24),(32,32),(48,48),(64,64),(128,128),(256,256)])
im.save('icon.icns')
