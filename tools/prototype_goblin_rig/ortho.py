# blender -b -P ortho.py -- <glb> <out prefix> [marks json]   orthographic front and right-side renders, 2.0 units tall
import bpy,sys,json,math
from mathutils import Vector
a=sys.argv[sys.argv.index("--")+1:]
src,out=a[0],a[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
for o in list(bpy.context.scene.objects):
    if o.type=="MESH" and (len(o.data.vertices)<=8 or o.name.startswith("Icosphere")): bpy.data.objects.remove(o)
sc=bpy.context.scene
sc.render.engine="BLENDER_WORKBENCH"
sc.display.shading.light="STUDIO"; sc.display.shading.color_type="TEXTURE"
sc.render.resolution_x=1300; sc.render.resolution_y=2000
sc.render.film_transparent=False
cam=bpy.data.cameras.new("c"); cam.type="ORTHO"; cam.ortho_scale=2.0
co=bpy.data.objects.new("c",cam); sc.collection.objects.link(co); sc.camera=co
# gltf (x,y,z) -> blender (x,-z,y). front of character = gltf +z = blender -y
views={"front":((0,-5,1.0),(math.radians(90),0,0)),"right":((-5,0,1.0),(math.radians(90),0,math.radians(-90)))}
for n,(loc,rot) in views.items():
    co.location=loc; co.rotation_euler=rot
    sc.render.filepath=f"{out}_{n}.png"; bpy.ops.render.render(write_still=True)
print("ORTHO done")
