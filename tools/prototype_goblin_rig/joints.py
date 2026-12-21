# PROTOTYPE. python joints.py <mesh.npz> <eye.json> <joints.json>: each joint read by eye ('eye') is kept;
# each marked 'slab' is moved to the middle of the mesh's 5-95% spread in a thin slice at its height.
import numpy as np,sys,json
d=np.load(sys.argv[1]); P=d["P"]
def centre(g, half=0.02, rx=0.10, rz=0.14, axis=1):
    """midpoint of the 5-95% spread of the vertices in a slab about g (normal to the given axis) near g"""
    g=np.array(g,float)
    for _ in range(4):
        m=(np.abs(P[:,axis]-g[axis])<half)
        o=[a for a in range(3) if a!=axis]
        m&=(np.abs(P[:,o[0]]-g[o[0]])<(rx if o[0]==0 else rz))&(np.abs(P[:,o[1]]-g[o[1]])<(rz if o[1]==2 else rx))
        if m.sum()<5: return g,0
        lo=np.percentile(P[m],5,axis=0); hi=np.percentile(P[m],95,axis=0)
        c=(lo+hi)/2; c[axis]=g[axis]; g=c
    return g,int(m.sum())
J={}
eye=json.load(open(sys.argv[2]))
for k,(g,how) in eye.items():
    if how=="slab":
        c,n=centre(g); J[k]=c.round(3).tolist(); print(f"{k:14s} eye {g} -> {J[k]} ({n})")
    else:
        J[k]=g; print(f"{k:14s} eye {g} (kept)")
json.dump(J,open(sys.argv[3],"w"),indent=1)
