# 이벤트 화면(PetEventsView)의 크리스마스 트리 그림을 Blender로 만든다.
# 층층이 쌓은 원뿔 트리, 장식 공, 전구 줄, 금색 별, 선물 상자를 놓고 배경이 투명한 PNG로 렌더링한다.
# 실행: /Applications/Blender.app/Contents/MacOS/Blender -b -P scripts/render/christmas-tree.py
# 결과: eolla/Assets.xcassets/ChristmasTree.imageset/ChristmasTree.png (2x, 1000x1200 픽셀)
import bpy, bmesh, math, os, random
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "eolla", "Assets.xcassets", "ChristmasTree.imageset", "ChristmasTree.png")
random.seed(7)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def material(name, color, rough=0.5, metal=0.0, emit=0.0, coat=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    p.inputs["Coat Weight"].default_value = coat
    if emit:
        p.inputs["Emission Color"].default_value = (*color, 1)
        p.inputs["Emission Strength"].default_value = emit
    return m


def assign(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)


def smooth(obj):
    for poly in obj.data.polygons:
        poly.use_smooth = True


def bevel(obj, width, segments=3):
    mod = obj.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"


pine = [material(f"pine{i}", c, rough=0.55, coat=0.15) for i, c in enumerate([
    (0.012, 0.11, 0.04), (0.016, 0.14, 0.05), (0.022, 0.18, 0.065), (0.03, 0.22, 0.08)])]
trunk_mat = material("trunk", (0.22, 0.11, 0.05), rough=0.8)
snow_mat = material("snow", (0.92, 0.94, 0.97), rough=0.65)
red = material("red", (0.70, 0.01, 0.02), rough=0.18, coat=1)
gold = material("gold", (1.0, 0.58, 0.14), rough=0.22, metal=1)
silver = material("silver", (0.86, 0.88, 0.93), rough=0.15, metal=1)
bulb = material("bulb", (1.0, 0.72, 0.30), rough=0.3, emit=4)
star_mat = material("star", (1.0, 0.62, 0.12), rough=0.25, metal=1, emit=0.6)
gift_red = material("giftRed", (0.70, 0.04, 0.06), rough=0.45)
gift_green = material("giftGreen", (0.05, 0.30, 0.14), rough=0.45)
gift_white = material("giftWhite", (0.90, 0.90, 0.88), rough=0.5)

# 줄기와 층. 아래 층일수록 넓고 어둡다.
bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.28, depth=0.7, location=(0, 0, 0.35))
trunk = bpy.context.object
assign(trunk, trunk_mat)
smooth(trunk)

tiers = []  # (아래 z, 높이, 아래 반지름)
for i, (radius, base, depth) in enumerate([(1.65, 0.55, 1.55), (1.32, 1.35, 1.40), (0.98, 2.10, 1.25), (0.66, 2.80, 1.10)]):
    bpy.ops.mesh.primitive_cone_add(vertices=64, radius1=radius, radius2=0.02, depth=depth, location=(0, 0, base + depth / 2))
    cone = bpy.context.object
    assign(cone, pine[i])
    smooth(cone)
    bevel(cone, 0.08)
    tiers.append((base, depth, radius))
    # 층 가장자리에 얹힌 눈 띠.
    bpy.ops.mesh.primitive_torus_add(major_radius=radius * 0.93, minor_radius=0.085, major_segments=64, minor_segments=16,
                                     location=(0, 0, base + 0.06))
    rim = bpy.context.object
    rim.scale = (1, 1, 0.55)
    assign(rim, snow_mat)
    smooth(rim)


def surface(z, angle, push):
    # 높이 z에서 가장 바깥 층의 겉면 위 점.
    best = 0
    for base, depth, radius in tiers:
        if base <= z <= base + depth:
            best = max(best, radius * (1 - (z - base) / depth))
    r = best + push
    return Vector((r * math.sin(angle), -r * math.cos(angle), z))


# 장식 공. 카메라 쪽 반면에만 놓는다.
palette = [red, gold, silver, red, gold]
placed = []
for i in range(34):
    for _ in range(40):
        z = random.uniform(0.75, 3.55)
        angle = random.uniform(-1.45, 1.45)
        size = random.uniform(0.09, 0.15)
        p = surface(z, angle, size * 0.45)
        if all((p - q).length > 0.34 for q in placed):
            break
    placed.append(p)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=size, location=p)
    ball = bpy.context.object
    assign(ball, palette[i % len(palette)])
    smooth(ball)

# 트리를 감는 전구 줄.
steps = 70
for i in range(steps):
    t = i / (steps - 1)
    z = 0.8 + t * 2.75
    angle = t * math.pi * 7 - math.pi * 0.6
    if math.cos(angle) < -0.15:
        continue
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.045, location=surface(z, angle, 0.04))
    assign(bpy.context.object, bulb)

# 꼭대기 별. 다섯 꼭짓점 별을 앞뒤로 두께를 주고 모서리를 굴린다.
mesh = bpy.data.meshes.new("star")
bm = bmesh.new()
points = []
for k in range(10):
    a = math.pi / 2 + k * math.pi / 5
    r = 0.42 if k % 2 == 0 else 0.18
    points.append(bm.verts.new((r * math.cos(a), 0, r * math.sin(a))))
face = bm.faces.new(points)
ext = bmesh.ops.extrude_face_region(bm, geom=[face])
bmesh.ops.translate(bm, verts=[v for v in ext["geom"] if isinstance(v, bmesh.types.BMVert)], vec=(0, 0.16, 0))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(mesh)
bm.free()
star = bpy.data.objects.new("star", mesh)
scene.collection.objects.link(star)
star.location = (0, -0.08, 4.12)
assign(star, star_mat)
bevel(star, 0.04, 4)

# 선물 상자 셋과 리본.
def gift(x, y, w, d, h, body, ribbon, turn):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, h / 2))
    box = bpy.context.object
    box.scale = (w, d, h)
    box.rotation_euler.z = turn
    assign(box, body)
    bevel(box, 0.03)
    for sx, sy in [(0.16, 1.02), (1.02, 0.16)]:
        bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, h / 2))
        band = bpy.context.object
        band.scale = (w * sx, d * sy, h * 1.02)
        band.rotation_euler.z = turn
        assign(band, ribbon)
    for side in (-1, 1):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.08, minor_radius=0.028, location=(x + side * 0.07, y, h + 0.04),
                                         rotation=(math.pi / 2, side * 0.6, turn))
        bow = bpy.context.object
        assign(bow, ribbon)
        smooth(bow)


gift(-1.35, -1.75, 0.70, 0.70, 0.56, gift_red, gold, 0.25)
gift(1.30, -1.80, 0.58, 0.58, 0.46, gift_white, red, -0.3)
gift(-0.55, -2.25, 0.44, 0.44, 0.34, gift_green, gold, -0.15)

# 바닥은 그리지 않는다. 그림자 받는 바닥은 앱의 눈 언덕 위에 회색 사각형으로 남아서, 발밑 그림자는 앱이 그린다.

# 빛. 따뜻한 주광, 차가운 테두리 빛, 옅은 주변광.
def area(name, location, energy, size, color):
    data = bpy.data.lights.new(name, "AREA")
    data.energy = energy
    data.size = size
    data.color = color
    obj = bpy.data.objects.new(name, data)
    obj.location = location
    obj.rotation_euler = (Vector((0, 0, 2)) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(obj)


area("key", (-4, -6, 7), 900, 5, (1.0, 0.92, 0.82))
area("rim", (5, 4, 5), 700, 4, (0.85, 0.9, 1.0))
area("fill", (5, -6, 2), 200, 6, (1.0, 0.85, 0.85))
scene.world = bpy.data.worlds.new("world")
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.35, 0.25, 0.25, 1)
scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.35

# 정면에서 살짝 내려다보는 직교 카메라.
cam_data = bpy.data.cameras.new("cam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = 5.4
cam = bpy.data.objects.new("cam", cam_data)
cam.location = (0, -14, 4.6)
cam.rotation_euler = (Vector((0, 0, 2.25)) - cam.location).to_track_quat("-Z", "Y").to_euler()
scene.collection.objects.link(cam)
scene.camera = cam

scene.render.engine = "CYCLES"
scene.cycles.samples = 160
scene.cycles.use_denoising = True
scene.cycles.device = "CPU"
scene.render.film_transparent = True
scene.render.resolution_x = 1000
scene.render.resolution_y = 1200
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
os.makedirs(os.path.dirname(OUT), exist_ok=True)
scene.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("saved", OUT)
