# Smoke test: build a bevelled pillar, light it moonlit, render a preview PNG (blender -b -P smoke.py -- out.png)
import bpy, sys, math
out = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x, sc.render.resolution_y = 640, 480
bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=1, depth=6, location=(0, 0, 3))
p = bpy.context.object
mod = p.modifiers.new("b", "BEVEL"); mod.width = 0.15; mod.segments = 3
mat = bpy.data.materials.new("stone"); mat.use_nodes = True
mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.55, 0.57, 0.68, 1)
p.data.materials.append(mat)
bpy.ops.mesh.primitive_plane_add(size=20)
bpy.ops.object.light_add(type="SUN", rotation=(math.radians(50), 0, math.radians(30)))
bpy.context.object.data.energy = 3
bpy.ops.object.camera_add(location=(9, -9, 6), rotation=(math.radians(70), 0, math.radians(45)))
sc.camera = bpy.context.object
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.1, 0.12, 0.25, 1)
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
print("RENDERED", out)
