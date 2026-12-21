# PROTOTYPE. blender -b -P dump.py -- <glb> <mesh.npz>: the largest mesh's vertices (glTF axes), edges, triangles
import bpy,sys,numpy as np
src,out=sys.argv[sys.argv.index("--")+1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
m=max([o for o in bpy.context.scene.objects if o.type=="MESH"], key=lambda o: len(o.data.vertices))
me=m.data
P=np.empty(len(me.vertices)*3); me.vertices.foreach_get("co",P); P=P.reshape(-1,3)
P=(np.array(m.matrix_world)[:3,:3]@P.T).T+np.array(m.matrix_world)[:3,3]
C3=np.array([[1,0,0],[0,0,-1],[0,1,0]],float)
G=P@C3   # blender -> gltf
E=np.empty(len(me.edges)*2,int); me.edges.foreach_get("vertices",E)
T=np.empty(sum(len(p.vertices) for p in me.polygons),int); me.polygons.foreach_get("vertices",T)
np.savez(out,P=G,E=E.reshape(-1,2),T=T.reshape(-1,3))
print("DUMP",G.shape, G.min(0), G.max(0))
