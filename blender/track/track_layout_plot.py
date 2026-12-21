# Draws the layout proposal from loop.npy/stats.json written by track_layout.py (needs numpy, scipy, matplotlib).
import json, numpy as np, matplotlib
matplotlib.use("Agg"); import matplotlib.pyplot as plt
S=json.load(open("blender/track/track_survey.json"))
a=np.load("loop.npy"); xy=a[:,:2]; z=a[:,2]; st=json.load(open("stats.json"))
n=len(xy)
# start/finish at the render spot
i0=int(np.argmin(np.linalg.norm(xy-np.array([1.7,0.0]),axis=1)))
xy=np.roll(xy,-i0,0); z=np.roll(z,-i0)
seg=np.linalg.norm(np.diff(np.vstack([xy,xy[:1]]),axis=0),axis=1); s=np.r_[0,np.cumsum(seg)[:-1]]; L=seg.sum()
old_mask=np.roll(np.r_[np.ones(n)],0)
# mark old road points
old=np.array([p[:2] for p in S["centerline"]])
isold=np.array([np.min(np.linalg.norm(old-p,axis=1))<3.0 for p in xy])
def rad(xy):
    p0=np.roll(xy,3,0);p2=np.roll(xy,-3,0)
    a_=np.linalg.norm(xy-p0,axis=1);b=np.linalg.norm(p2-xy,axis=1);c=np.linalg.norm(p2-p0,axis=1)
    cr=((xy[:,0]-p0[:,0])*(p2[:,1]-p0[:,1])-(xy[:,1]-p0[:,1])*(p2[:,0]-p0[:,0]))/2
    return a_*b*c/np.maximum(4*np.abs(cr),1e-9), np.sign(cr)
r,sgn=rad(xy)
corner=r<70
# group corners
corners=[]; i=0
while i<n:
    if corner[i]:
        j=i
        while j+1<n and corner[j+1]: j+=1
        if (j-i)*2>=8:
            k=i+np.argmin(r[i:j+1]); 
            ang=0
            h=np.arctan2(np.diff(xy[i:j+2,1]),np.diff(xy[i:j+2,0])); ang=np.degrees(np.sum(np.angle(np.exp(1j*np.diff(h)))))
            corners.append((k,float(r[k]),"bal" if sgn[k]>0 else "jobb",abs(ang)))
        i=j+1
    else: i+=1
T=S["terrain"]; X,Y=np.meshgrid(T["xs"],T["ys"]); Z=np.array(T["z"],dtype=float)
fig=plt.figure(figsize=(11,13)); ax=fig.add_axes([0.07,0.3,0.86,0.66]); ax2=fig.add_axes([0.07,0.05,0.86,0.18])
cf=ax.contourf(X,Y,Z,levels=np.arange(-40,45,4),cmap="Greens_r",alpha=0.55)
ax.contour(X,Y,Z,levels=np.arange(-40,45,4),colors="k",linewidths=0.3,alpha=0.4)
ax.plot(np.r_[xy[:,0],xy[:1,0]],np.r_[xy[:,1],xy[:1,1]],color="#333",lw=6,solid_capstyle="round",label="új szakasz (tervezett)")
ox=np.where(isold,xy[:,0],np.nan); oy=np.where(isold,xy[:,1],np.nan)
ax.plot(ox,oy,color="#d62728",lw=6,label="meglévő út a renderjelenetből (368 m)")
for q in range(10,n,40):
    d=xy[(q+1)%n]-xy[q]; d=d/np.linalg.norm(d)
    ax.annotate("",xy=xy[q]+d*6,xytext=xy[q],arrowprops=dict(arrowstyle="-|>",color="white",lw=1.5))
ax.plot([xy[0,0]-7,xy[0,0]+7],[xy[0,1],xy[0,1]],color="white",lw=3); ax.plot([xy[0,0]-7,xy[0,0]+7],[xy[0,1],xy[0,1]],"k:",lw=3)
ax.annotate("RAJT / CÉL\n(a renderképek helye)",xy[0]+np.array([12,-6]),fontsize=9,weight="bold")
for idx,(k,rr,side,ang) in enumerate(corners,1):
    p=xy[k]; d=xy[(k+1)%n]-xy[k-1]; nrm=np.array([-d[1],d[0]])/np.linalg.norm(d)
    off=nrm*(-20 if side=="bal" else 20)  # place the label on the outside of the corner
    ax.annotate(f"{idx}",p+off,ha="center",va="center",fontsize=9,weight="bold",bbox=dict(boxstyle="circle,pad=0.25",fc="#ffd400",ec="k",lw=0.6))
ax.set_aspect("equal"); ax.set_xlim(-90,300); ax.set_ylim(-195,430)
ax.set_xlabel("kelet (m)"); ax.set_ylabel("észak (m)"); ax.legend(loc="lower right",fontsize=9)
ax.set_title(f"E30 touge – pályavázlat v2   |   {L:.0f} m, {len(corners)} kanyar, szintkülönbség {z.max()-z.min():.0f} m, menetirány: óramutató szerint",fontsize=11)
plt.colorbar(cf,ax=ax,fraction=0.03,label="terepmagasság (m)")
ax2.fill_between(s,z.min()-2,z,color="#999"); ax2.plot(s,z,"k",lw=1)
for idx,(k,rr,side,ang) in enumerate(corners,1): ax2.annotate(str(idx),(s[k],z[k]+1),ha="center",fontsize=7)
ax2.set_xlim(0,L); ax2.set_xlabel("távolság a rajttól (m)"); ax2.set_ylabel("magasság (m)"); ax2.set_title("Magassági profil",fontsize=10); ax2.grid(alpha=.3)
fig.savefig("E30_track_layout_v2.png",dpi=120)
for idx,(k,rr,side,ang) in enumerate(corners,1): print(idx,int(s[k]),side,round(rr),round(ang))
print("L",round(L),"grade max",round(np.max(np.abs(np.diff(z)/seg[:-1]))*100,1))
