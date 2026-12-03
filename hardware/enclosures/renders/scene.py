import bpy, json, math, sys, os
from mathutils import Vector, Matrix
from bpy_extras.object_utils import world_to_camera_view

argv = sys.argv[sys.argv.index("--") + 1:]
OUT = argv[0]; SAMPLES = int(argv[1]); RES = (int(argv[2]), int(argv[3]))
R = os.environ.get("FP_RENDER_WORK", "build/render") + "/"  # exported part STLs + anchors_mm.json

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

# ---------------- materials ----------------
def mat(name, base, rough=0.5, metal=0.0, emit=None, strength=0.0, coat=0.0, layer=False, sss=False, trans=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; p = nt.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*base, 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    if coat: p.inputs["Coat Weight"].default_value = coat
    if trans: p.inputs["Transmission Weight"].default_value = trans
    if emit:
        p.inputs["Emission Color"].default_value = (*emit, 1)
        p.inputs["Emission Strength"].default_value = strength
    if layer:   # FDM layer lines: 0.2 mm period along object Z (object is in mm, scaled 0.001)
        tc = nt.nodes.new("ShaderNodeTexCoord")
        wv = nt.nodes.new("ShaderNodeTexWave"); wv.wave_type = "BANDS"; wv.bands_direction = "Z"
        wv.inputs["Scale"].default_value = 5.0 / (2 * math.pi) * 2 * math.pi  # set below
        wv.inputs["Scale"].default_value = 1.0
        mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (5.0, 5.0, 5.0)  # 1/0.2mm
        nt.links.new(tc.outputs["Object"], mp.inputs["Vector"]); nt.links.new(mp.outputs["Vector"], wv.inputs["Vector"])
        wv.inputs["Distortion"].default_value = 0.0; wv.inputs["Detail"].default_value = 0.0
        bm = nt.nodes.new("ShaderNodeBump"); bm.inputs["Strength"].default_value = 0.08; bm.inputs["Distance"].default_value = 0.00004
        nt.links.new(wv.outputs["Fac"], bm.inputs["Height"]); nt.links.new(bm.outputs["Normal"], p.inputs["Normal"])
        # fine noise for matte variation
        nz = nt.nodes.new("ShaderNodeTexNoise"); nz.inputs["Scale"].default_value = 40.0
        nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
        mr = nt.nodes.new("ShaderNodeMapRange"); mr.inputs["To Min"].default_value = rough - 0.06; mr.inputs["To Max"].default_value = rough + 0.06
        nt.links.new(nz.outputs["Fac"], mr.inputs["Value"]); nt.links.new(mr.outputs["Result"], p.inputs["Roughness"])
    return m

M = {
    "grey":   mat("grey_pla", (0.11, 0.12, 0.13), 0.55, layer=True),
    "grey2":  mat("grey_lid", (0.12, 0.13, 0.14), 0.5, layer=True),
    "gold":   mat("gold", (1.0, 0.76, 0.33), 0.22, 1.0),
    "chrome": mat("chrome", (0.92, 0.92, 0.93), 0.1, 1.0),
    "rubber": mat("rubber", (0.018, 0.018, 0.02), 0.65),
    "bplast": mat("black_pa", (0.025, 0.025, 0.028), 0.38),
    "ptfe":   mat("ptfe", (0.9, 0.9, 0.88), 0.45),
    "red":    mat("button_red", (0.55, 0.015, 0.01), 0.28, coat=0.6),
    "ledg":   mat("led_green", (0.2, 1.0, 0.3), 0.1, emit=(0.15, 1.0, 0.25), strength=8.0),
    "ledb":   mat("led_blue", (0.2, 0.5, 1.0), 0.1, emit=(0.1, 0.45, 1.0), strength=3.5),
    "floor":  mat("floor", (0.42, 0.43, 0.45), 0.5),
}

def imp(path, m, parent=None):
    bpy.ops.wm.stl_import(filepath=path) if hasattr(bpy.ops.wm, "stl_import") else bpy.ops.import_mesh.stl(filepath=path)
    o = bpy.context.selected_objects[0]
    o.scale = (0.001, 0.001, 0.001)
    o.data.materials.clear(); o.data.materials.append(m)
    # smooth shading with auto-smooth so filleted surfaces look continuous
    for poly in o.data.polygons: poly.use_smooth = True
    o.data.use_auto_smooth = True; o.data.auto_smooth_angle = math.radians(35)
    if parent: o.parent = parent
    return o

VIEW = argv[4] if len(argv) > 4 else "hero"
AM = json.load(open(R + "anchors_mm.json"))
def glow(loc, col, power, parent=None):
    l = bpy.data.lights.new("glow", "POINT"); l.color = col; l.energy = power; l.shadow_soft_size = 0.002
    o = bpy.data.objects.new("glow", l); sc.collection.objects.link(o); o.location = loc
    if parent: o.parent = parent
def mm(v, dz=0): return Vector((v[0] * 0.001, v[1] * 0.001, (v[2] + dz) * 0.001))

LOGGER = [("base", "grey"), ("lid", "grey2"), ("dip", "grey2"), ("gold", "gold"), ("ptfe", "ptfe"),
          ("rubber", "rubber"), ("chrome", "chrome"), ("button", "red"), ("led", "ledg")]
DIRECT = [("d_base", "grey"), ("d_lid", "grey2"), ("d_plug", "bplast"), ("d_pins", "gold"), ("d_chrome", "chrome"), ("d_led", "ledb")]
CABLE = [("c_base", "grey"), ("c_lid", "grey2"), ("c_plug", "bplast"), ("c_pins", "gold"), ("c_chrome", "chrome"),
         ("c_cable", "rubber"), ("c_led", "ledb")]
ad = None
if VIEW in ("hero", "logger"):
    for n, m in LOGGER: imp(R + f"L_{n}.stl", M[m])
    glow(mm(AM["L"]["led"], 2), (0.2, 1.0, 0.3), 0.04)
if VIEW in ("hero", "under"):
    ad = bpy.data.objects.new("adapter", None); sc.collection.objects.link(ad)
    if VIEW == "hero":   # lying on its side: lid (LED) towards the camera, plug pointing back
        ad.location = (-0.035, -0.108, 0); ad.rotation_euler = (math.radians(90), 0, math.radians(38))
    else:                # upside down: plug up
        ad.location = (0, 0, 0.0263); ad.rotation_euler = (math.radians(180), 0, math.radians(-25))
    for n, m in DIRECT: imp(R + f"A_{n}.stl", M[m], ad)
    glow(mm(AM["A"]["dA_led"], 2), (0.15, 0.45, 1.0), 0.04, ad)
if VIEW == "cable":
    for n, m in CABLE: imp(R + f"A_{n}.stl", M[m])
    glow(mm(AM["A"]["cB_led"], 2), (0.15, 0.45, 1.0), 0.04)

# ---------------- floor, world, lights ----------------
bpy.ops.mesh.primitive_plane_add(size=4, location=(0.06, 0.0, 0))
fl = bpy.context.object; fl.data.materials.append(M["floor"])
# soft backdrop sweep
bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=4, location=(0.06, 0.62, 0.5), rotation=(0, math.radians(90), 0))
bd = bpy.context.object; bd.data.materials.append(M["floor"])
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.80, 0.82, 0.85, 1)
w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.08

def area(loc, rot, size, power, col=(1, 1, 1)):
    l = bpy.data.lights.new("a", "AREA"); l.size = size; l.energy = power; l.color = col
    o = bpy.data.objects.new("a", l); sc.collection.objects.link(o); o.location = loc; o.rotation_euler = rot
area((-0.25, -0.35, 0.55), (math.radians(40), 0, math.radians(-35)), 0.6, 9, (1.0, 0.97, 0.93))   # key
area((0.55, -0.25, 0.25), (math.radians(70), 0, math.radians(60)), 0.5, 2.5, (0.9, 0.95, 1.0))       # fill
area((0.1, 0.45, 0.40), (math.radians(-55), 0, 0), 0.6, 10)                                          # rim

# ---------------- camera ----------------
cam = bpy.data.cameras.new("cam"); cam.lens = 68; cam.sensor_width = 36
co = bpy.data.objects.new("cam", cam); sc.collection.objects.link(co); sc.camera = co
target = Vector((0.06, -0.04, 0.05))
co.location = Vector((-0.16, -0.62, 0.40))
if VIEW == "logger":
    cam.lens = 70; target = Vector((0.095, 0.03, 0.035)); co.location = Vector((0.36, -0.31, 0.26))
elif VIEW == "under":
    cam.lens = 72; target = Vector((0.065, -0.03, 0.02)); co.location = Vector((-0.19, -0.33, 0.25))
elif VIEW == "cable":
    cam.lens = 62; target = Vector((-0.02, -0.01, 0.01)); co.location = Vector((-0.20, -0.42, 0.30))
d = target - co.location
co.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
cam.dof.use_dof = True; cam.dof.focus_distance = d.length; cam.dof.aperture_fstop = 11

# ---------------- render settings ----------------
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = SAMPLES
sc.cycles.use_denoising = False
try: sc.cycles.denoiser = "OPENIMAGEDENOISE"
except Exception: pass
sc.render.resolution_x, sc.render.resolution_y = RES; sc.render.resolution_percentage = 100
sc.view_settings.view_transform = "AgX" if "AgX" in [v.identifier for v in type(sc.view_settings).bl_rna.properties["view_transform"].enum_items] else "Filmic"
sc.view_settings.look = "None"
sc.render.film_transparent = False
# glare for lit LEDs
sc.use_nodes = True; nt = sc.node_tree
rl = nt.nodes["Render Layers"]; comp = nt.nodes["Composite"]
g = nt.nodes.new("CompositorNodeGlare"); g.glare_type = "FOG_GLOW"; g.threshold = 2.0; g.size = 6; g.mix = -0.6
nt.links.new(rl.outputs["Image"], g.inputs["Image"]); nt.links.new(g.outputs["Image"], comp.inputs["Image"])
sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)

# ---------------- anchors -> pixels ----------------
anch = {}
def proj(name, mm, parent=None):
    v = Vector(mm) * 0.001
    if parent: v = parent.matrix_world @ v
    p = world_to_camera_view(sc, co, v)
    anch[name] = [round(p.x * RES[0]), round((1 - p.y) * RES[1])]
bpy.context.view_layer.update()
if VIEW in ("hero", "logger"):
    for k, v in AM["L"].items(): proj(k, v)
if ad is not None:
    for k, v in AM["A"].items():
        if k.startswith("dA_"): proj(k, v, ad)
if VIEW == "cable":
    for k, v in AM["A"].items():
        if k.startswith("cB_") or k.startswith("sS_"): proj(k, v)
json.dump(anch, open(OUT.rsplit(".", 1)[0] + "_anchors.json", "w"), indent=1)
print("ANCHORS", anch)
