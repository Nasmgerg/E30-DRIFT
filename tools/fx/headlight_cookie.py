# Makes godot/assets/fx/headlight_cookie.png, the low-beam texture of car_lights.gd (F6.5).
# Run from the repo root: python tools/fx/headlight_cookie.py   (needs numpy, Pillow)
#
# Ground beam: brightness per pixel is worked out from the distance where that ray meets
# a flat road, so the road gets an even pool of light that fades out with distance.
import numpy as np
from PIL import Image
N=1024; H=0.62; T=np.tan(np.radians(38))
c=(np.arange(N)+0.5)/N*2-1; x,y=np.meshgrid(c,c)
d=H/np.maximum(y*T,1e-4); X=x*T*d          # metres ahead / to the side
def pool(off):
    half=0.9+0.13*d                          # beam half width grows with distance
    return np.exp(-(np.abs((X-off)/half)**2.4))
E=(pool(-0.55)+pool(0.55))/2
E*=1/(1+np.exp(-(d-4.5)/0.9))               # starts a little ahead of the bumper
E*=np.clip(1-d/62,0,1)**1.6                 # fades out by about 60 m
i=E*d/H; i[y<=0]=0
i*=np.clip((1-np.hypot(x,y))/0.15,0,1)
print('peak needed', i.max()); i/=i.max()
s=np.where(i<=.0031308,i*12.92,1.055*i**(1/2.4)-.055)
Image.fromarray((np.stack([s,s*0.975,s*0.92],-1)*255).round().astype('uint8')).save('godot/assets/fx/headlight_cookie.png')
