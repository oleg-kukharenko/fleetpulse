import math
from PIL import Image, ImageDraw
def leaf(d, p0, p1, hw, col, s):
    pts=[]; n=60
    dx,dy=p1[0]-p0[0],p1[1]-p0[1]; L=math.hypot(dx,dy); nx,ny=-dy/L,dx/L
    for side in (1,-1):
        rng = range(n+1) if side==1 else range(n,-1,-1)
        for i in rng:
            t=i/n; w=hw*math.sin(math.pi*t)**0.85*side
            pts.append(((p0[0]+dx*t+nx*w)*s,(p0[1]+dy*t+ny*w)*s))
    d.polygon(pts, fill=col)
def make(size, path):
    s=size*4/48; im=Image.new("RGBA",(size*4,size*4),(0,0,0,0)); d=ImageDraw.Draw(im)
    d.ellipse((2*s,2*s,46*s,46*s), fill=(222,234,246,255))
    leaf(d,(15.0,13.5),(23.5,30.0),3.6,(140,182,224,255),s)
    leaf(d,(22.0,13.5),(34.8,33.8),4.3,(46,116,181,255),s)
    im.resize((size,size),Image.LANCZOS).save(path)
make(512, os.path.join(os.path.dirname(os.path.abspath(__file__)), "fp_logo.png"))
