"""Rebuild the Warden in Blender 4.3+. No third-party Python packages needed.

Blender axes: X port, Y aft, Z up. Export rotation gives -Z forward, +Y up.
Run: blender -b --python tools/assets/warden_blender/build_warden.py -- --stage final
"""
import argparse
import json
import math
import sys
import tempfile
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

REPO = Path(__file__).resolve().parents[3]
parser = argparse.ArgumentParser()
parser.add_argument('--stage', choices=['blockout', 'final'], default='final')
parser.add_argument('--renders', default=str(Path(tempfile.gettempdir())/'lancerunner-warden-review'))
parser.add_argument('--skip-render', action='store_true')
parser.add_argument('--samples', type=int, default=64)
args = parser.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [])
OUT = REPO / 'assets/models/warden_blender'
REVIEW = Path(args.renders)
OUT.mkdir(parents=True, exist_ok=True)
(OUT/'source').mkdir(exist_ok=True)
REVIEW.mkdir(parents=True, exist_ok=True)
FINAL = args.stage == 'final'
TILES = {
    'ivory': 0, 'brick': 1, 'slate': 2, 'iron': 3,
    'red': 4, 'brass': 5, 'timber': 6, 'mechanical': 7,
    'lancet': 8, 'cockpit': 9, 'heraldry': 10, 'cyan': 11,
    'hull_side': 12, 'deck': 13, 'engine': 14, 'windows': 15,
}
DENSITY = 8.0
PARTS = []
REMOVED = 0

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
for data in list(bpy.data.materials):
    bpy.data.materials.remove(data)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1.0
scene.render.image_settings.file_format = 'PNG'
bpy.context.preferences.filepaths.save_version = 0
assemblies = bpy.data.collections.new('WARDEN / editable assemblies')
scene.collection.children.link(assemblies)


def mesh(name, vertices, faces, tile='ivory', hero=False, convex=True, tiles=None):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    data.update()
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(data)
    bm.free()
    obj = bpy.data.objects.new(name, data)
    assemblies.objects.link(obj)
    obj['tile'] = TILES[tile]
    obj['hero'] = hero
    obj['convex'] = convex
    if tiles:
        attr = data.attributes.new('tile_id', 'INT', 'FACE')
        for index, item in enumerate(attr.data):
            item.value = TILES[tiles.get(index, tile)]
    PARTS.append(obj)
    return obj


def box(name, center, size, tile='ivory', bevel=0.0, segments=1):
    c = Vector(center)
    h = Vector(size) * 0.5
    vertices = [c + Vector((sx*h.x, sy*h.y, sz*h.z)) for sx, sy, sz in
                [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),
                 (-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
    faces = [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
    obj = mesh(name, vertices, faces, tile)
    if bevel:
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new('Large silhouette edge chamfer', 'BEVEL')
        mod.width = min(bevel, min(size)*0.2)
        mod.segments = segments
        mod.affect = 'EDGES'
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def prism(name, profile, a, b, axis='Y', tile='ivory', hero=False, convex=True, cap_tile=None):
    vertices = []
    for d in [a, b]:
        for u, v in profile:
            vertices.append((u,d,v) if axis == 'Y' else (u,v,d))
    n = len(profile)
    faces = [tuple(reversed(range(n))), tuple(range(n,2*n))]
    faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    tiles = {0: cap_tile, 1: cap_tile} if cap_tile else None
    return mesh(name, vertices, faces, tile, hero, convex, tiles)


def barrel(name, x, z, a, b, radius, tile='iron', sides=12):
    profile = [(x+math.cos(i*math.tau/sides)*radius,
                z+math.sin(i*math.tau/sides)*radius) for i in range(sides)]
    return prism(name, profile, a, b, tile=tile)


def ring(name, x, z, a, b, outer, inner, tile='brass', sides=12, inner_back=None):
    inner_back = inner if inner_back is None else inner_back
    vertices = []
    for y, radius in [(a,outer),(b,outer),(a,inner_back),(b,inner)]:
        vertices += [(x+math.cos(i*math.tau/sides)*radius,y,
                      z+math.sin(i*math.tau/sides)*radius) for i in range(sides)]
    faces = []
    for i in range(sides):
        j = (i+1)%sides
        faces += [(i,j,sides+j,sides+i),
                  (sides+i,sides+j,3*sides+j,3*sides+i),
                  (3*sides+i,3*sides+j,2*sides+j,2*sides+i),
                  (2*sides+i,2*sides+j,j,i)]
    return mesh(name, vertices, faces, tile, convex=False)


def panel(name, points, tile, hero=False, normal=(0,0,1)):
    obj = mesh(name, points, [tuple(range(len(points)))], tile, hero, convex=False)
    if obj.data.polygons[0].normal.dot(Vector(normal)) < 0:
        obj.data.polygons[0].flip()
        obj.data.update()
    return obj


def sloped_plate(name, outline, lift, tile='heraldry', hero=True):
    def top(y): return 0.3 + (y+10.6)*(1.9/5.2)
    vertices = [(x,y,top(y)+lift) for x,y in outline]
    return panel(name, vertices, tile, hero)


# Prow and keel: the long top slope is deliberate, with a thick truncated bow.
sections = [(-10.6,1.8,-0.85,0.3),(-8.5,3.25,-1.5,1.0673),
            (-5.4,4.25,-1.8,2.2),(1.8,4.15,-1.8,2.2),
            (5.2,3.8,-1.5,1.85),(7.1,2.9,-1.15,1.3)]
vertices = []
for y, w, bottom, top in sections:
    c = 0.42
    vertices += [(-w+c,y,bottom),(w-c,y,bottom),(w,y,bottom+c),
                 (w,y,top-c),(w-c,y,top),(-w+c,y,top),(-w,y,top-c),(-w,y,bottom+c)]
faces = [tuple(reversed(range(8)))]
for row in range(len(sections)-1):
    for side in range(8):
        faces.append((row*8+side,row*8+(side+1)%8,(row+1)*8+(side+1)%8,(row+1)*8+side))
faces.append(tuple(range(len(vertices)-8,len(vertices))))
tiles = {i: ('iron' if (i-1)%8 in [0,1,7] else 'ivory') for i in range(1,len(faces)-1)}
mesh('01 / broad chamfered prow and keel', vertices, faces, tiles=tiles, convex=False)

# A broad, shield-shaped inset follows the prow instead of floating above it.
outline = [(-2.95,-6.35),(2.95,-6.35),(2.6,-8.65),(0,-10.35),(-2.6,-8.65)]
sloped_plate('02 / prow escutcheon worn brass border', outline,0.045,'brass',False)
inset = [(x*.9, -8.1+(y+8.1)*.9) for x,y in outline]
sloped_plate('03 / red heraldic prow armour', inset,0.065,'heraldry',True)

# Keep is squat and broad, not a cathedral nave. The pitched cockpit stands forward.
box('04 / fortress keep', (0,1.35,3.25),(6.5,6.5,2.9),'brick',.18,2)
box('05 / dark timber under-keep sill',(0,1.2,1.95),(6.95,7.0,.52),'timber',.1)
box('06 / parapet deck',(0,1.35,4.78),(6.85,6.8,.4),'deck',.14,2)

outer = [(-2.5,2.13),(2.5,2.13),(2.5,4.0),(1.55,5.13),
         (0,5.9),(-1.55,5.13),(-2.5,4.0)]
inner = [(-1.97,2.58),(1.97,2.58),(1.97,3.88),(1.21,4.74),
         (0,5.36),(-1.21,4.74),(-1.97,3.88)]
front_y = lambda z: -6.05 + (z-2.13)*.40
n = len(outer)
vertices = [(x,front_y(z),z) for x,z in outer]
vertices += [(x,-1.45,z) for x,z in outer]
vertices += [(x,front_y(z),z) for x,z in inner]
vertices += [(x,front_y(z)+.16,z) for x,z in inner]
faces = []
roof_tiles = {}
for i in range(n):
    j = (i+1)%n
    faces.append((i,j,n+j,n+i))
    if i in [2,3,4,5]: roof_tiles[len(faces)-1] = 'slate'
    faces.append((i,2*n+i,2*n+j,j))
    faces.append((2*n+i,3*n+i,3*n+j,2*n+j))
    roof_tiles[len(faces)-1] = 'brass'
faces += [tuple(range(n,2*n)), tuple(reversed(range(3*n,4*n)))]
roof_tiles[len(faces)-1] = 'cockpit'
cockpit = mesh('07 / pitched stone cockpit with recessed glazing',vertices,faces,'ivory',False,False,roof_tiles)
hero_flags = cockpit.data.attributes.new('hero_face', 'INT', 'FACE')
hero_flags.data[len(faces)-1].value = 1

# Side shoulders are substantial armoured pods with attached flying buttresses.
for sign, label in [(-1,'Starboard'),(1,'Port')]:
    x = sign*6.15
    box(label+' / broad shoulder pod',(x,-.15,.65),(4.55,9.15,2.6),'hull_side',.24,2)
    box(label+' / slate armour deck',(x,.1,2.08),(4.75,8.5,.65),'slate',.16)
    # Painted heraldic panels cover actual top surfaces; no cross geometry.
    panel(label+' / shoulder field',[(x-1.55,-2.0,2.416),(x+1.55,-2.0,2.416),
                                    (x+1.55,.45,2.416),(x-1.55,.45,2.416)],'heraldry',True)
    for y in [-3.1,1.1,3.65]:
        box(label+' / structural deck rib '+str(y),(x,y,2.45),(4.85,.65,.5),'ivory',.1)
    for y in [-.8,2.55]:
        profile = [(sign*2.95,2.1),(sign*5.62,2.1),(sign*5.62,2.65),
                   (sign*3.65,4.56),(sign*2.95,4.56)]
        if sign < 0: profile.reverse()
        prism(label+' / attached flying buttress '+str(y),profile,y-.39,y+.39,'Y','ivory')
    # Mounted into the keep walls, with bevelled lintel/sill framing.
    side_x = sign*3.258
    window_strip = panel(label+' / warm keep window strip',[(side_x,-.95,2.5),(side_x,3.95,2.5),
                                            (side_x,3.95,3.96),(side_x,-.95,3.96)],'windows',True,(sign,0,0))
    window_strip['hero_crop_v'] = [19.0,41.0]
    box(label+' / keep lower sill',(sign*3.38,1.5,2.39),(.38,5.3,.25),'brass',.045)
    # Major merlons are part of the outline. Brick courses remain texture work.
    for y in [-1.15,1.45,4.0]:
        box(label+' / crenel '+str(y),(sign*2.93,y,5.37),(1.2,1.2,1.15),'brick',.12)
        box(label+' / crenel cap '+str(y),(sign*2.93,y,5.93),(1.32,1.3,.2),'ivory',.045)
    # Twin engine pods are deliberately heavier than the wing platforms.
    ex = sign*4.28
    barrel(label+' / twelve sided engine casing',ex,.15,3.05,9.7,1.96,'engine')
    for y in [4.15,7.35]:
        ring(label+' / brass engine band '+str(y),ex,.15,y-.2,y+.2,2.055,1.89,'brass')
    box(label+' / engine upper mantle',(ex,5.52,2.02),(2.8,4.45,.64),'ivory',.18)
    box(label+' / red mantle inset',(ex,5.52,2.351),(1.15,3.1,.04),'red')
    ring(label+' / nozzle outer rolled collar',ex,.15,9.45,10.3,2.07,1.45,'iron',12,1.24)
    ring(label+' / worn nozzle lip',ex,.15,10.13,10.34,2.085,1.45,'brass')
    ring(label+' / deep nozzle throat',ex,.15,9.86,10.28,1.45,.99,'iron',12,.99)
    # Actual recessed disc, one atlas texture. No transparent exhaust cards.
    points = [(ex+math.cos(i*math.tau/12)*.99,9.875,.15+math.sin(i*math.tau/12)*.99) for i in range(12)]
    panel(label+' / cyan recessed drive aperture',points,'cyan',True,(0,1,0))
    # Forward firepower: double octagonal barrels with real hollow muzzle rings.
    box(label+' / gun mount',(sign*6.43,-4.72,.27),(2.45,2.25,1.7),'iron',.20)
    box(label+' / mount armour brow',(sign*6.43,-4.5,1.25),(2.7,2.1,.5),'ivory',.12)
    for gun, dx in [('inner',-.51),('outer',.51)]:
        gx = sign*(6.43+dx)
        barrel(label+' / '+gun+' cannon',gx,.3,-10.55,-4.65,.33,'iron',10)
        for y in [-9.15,-6.55]:
            ring(label+' / '+gun+' barrel collar '+str(y),gx,.3,y-.19,y+.19,.43,.32,'brass',10)
        ring(label+' / '+gun+' open muzzle',gx,.3,-10.95,-10.50,.46,.24,'iron',10)
        ring(label+' / '+gun+' muzzle brass rim',gx,.3,-10.98,-10.84,.465,.255,'brass',10)
        cap = [(gx+math.cos(i*math.tau/10)*.235,-10.65,.3+math.sin(i*math.tau/10)*.235) for i in range(10)]
        panel(label+' / '+gun+' bore shadow',cap,'iron',False,(0,-1,0))

# Rear tower and compact defensive silhouette, with structural lower ribs.
box('Dorsal / rear keep tower',(0,3.35,5.60),(2.6,2.55,1.5),'brick',.16)
box('Dorsal / tower slate neck',(0,3.35,6.34),(2.85,2.8,.32),'slate',.08)
for x in [-.93,.93]:
    box('Dorsal / tower battlement '+str(x),(x,3.35,6.80),(.82,2.55,.65),'brick',.09)
box('Dorsal / service roof',(0,.1,5.04),(2.9,3.05,.27),'slate',.07)
for y in [-.9,1.2]:
    box('Dorsal / brass roof beam '+str(y),(0,y,5.20),(4.3,.28,.24),'brass',.035)
box('Stern / central engine machinery',(0,5.9,.55),(3.55,2.2,1.9),'mechanical',.2)
box('Stern / dark radiator',(0,7.015,.55),(2.5,.08,1.25),'mechanical')
for y in [-5.25,-.6,4.0]:
    box('Keel / broad armour strap '+str(y),(0,y,-1.79),(5.75,.65,.45),'iron',.09)
for sign in [-1,1]:
    box('Keel / timber longitudinal '+str(sign),(sign*3.25,.5,-1.38),(.65,9.4,.62),'timber',.08)


def remove_buried_faces():
    global REMOVED
    solids = []
    for obj in PARTS:
        if not obj['convex']: continue
        coords = [v.co for v in obj.data.vertices]
        lo = Vector([min(v[i] for v in coords) for i in range(3)])
        hi = Vector([max(v[i] for v in coords) for i in range(3)])
        planes = [(p.normal.copy(),obj.data.vertices[p.vertices[0]].co.copy()) for p in obj.data.polygons]
        solids.append((obj,lo,hi,planes))
    for obj in PARTS:
        data = obj.data
        bm = bmesh.new()
        bm.from_mesh(data)
        bm.faces.ensure_lookup_table()
        kills = []
        for face in bm.faces:
            center = face.calc_center_median()
            samples = [center] + [v.co.lerp(center,.02) for v in face.verts]
            for other,lo,hi,planes in solids:
                if obj == other: continue
                if not all(all(lo[i]+.002 < p[i] < hi[i]-.002 for i in range(3)) for p in samples): continue
                if all(all(n.dot(p-at) < -.002 for n,at in planes) for p in samples):
                    kills.append(face)
                    break
        REMOVED += len(kills)
        bmesh.ops.delete(bm,geom=kills,context='FACES')
        bm.to_mesh(data)
        bm.free()
        data.update()


if FINAL: remove_buried_faces()


def clip_polygon(points, axis, bound, keep_greater):
    result = []
    if not points: return result
    previous = points[-1]
    p_dot = previous.dot(axis)-bound
    p_inside = p_dot >= -1e-7 if keep_greater else p_dot <= 1e-7
    for current in points:
        c_dot = current.dot(axis)-bound
        c_inside = c_dot >= -1e-7 if keep_greater else c_dot <= 1e-7
        if c_inside != p_inside:
            t = p_dot / (p_dot-c_dot)
            result.append(previous.lerp(current,t))
        if c_inside: result.append(current)
        previous,p_dot,p_inside = current,c_dot,c_inside
    # Adjacent equal points create degenerate triangles at exact grid boundaries.
    clean = []
    for p in result:
        if not clean or (p-clean[-1]).length > 1e-6: clean.append(p)
    if len(clean)>1 and (clean[0]-clean[-1]).length < 1e-6: clean.pop()
    return clean


UV_STATS = []
def map_uvs(obj):
    """Real planar metric UVs, split at tile repeats, never clamped/stretched."""
    source = obj.data
    verts,faces,uvs = [],[],[]
    face_tiles = source.attributes.get('tile_id')
    hero_flags = source.attributes.get('hero_face')
    for face in source.polygons:
        normal = face.normal
        pts = [source.vertices[i].co.copy() for i in face.vertices]
        # Keep horizontal atlas details horizontal on side/front panels.
        if abs(normal.z) < .85:
            u = Vector((0,0,1)).cross(normal).normalized()
            if u.dot(Vector((1,0,0))) < -.01: u = -u
            v = normal.cross(u).normalized()
            if v.z < 0: v = -v
        else:
            u = Vector((1,0,0))
            u = (u-normal*u.dot(normal)).normalized()
            v = normal.cross(u).normalized()
            if v.y < 0: v = -v
        lo_u,hi_u = min(p.dot(u) for p in pts),max(p.dot(u) for p in pts)
        lo_v,hi_v = min(p.dot(v) for p in pts),max(p.dot(v) for p in pts)
        tile = face_tiles.data[face.index].value if face_tiles else int(obj['tile'])
        hero = bool(obj['hero']) or (hero_flags is not None and hero_flags.data[face.index].value == 1)
        tx,ty = (tile%4)*64,(tile//4)*64
        if hero:
            # Hero islands deliberately occupy their authored artwork region.
            cells = [(pts,lo_u,lo_v,60/max(hi_u-lo_u,.001),60/max(hi_v-lo_v,.001))]
        else:
            step = 60/DENSITY
            cells = []
            for i in range(max(1,math.ceil((hi_u-lo_u)/step-1e-7))):
                for j in range(max(1,math.ceil((hi_v-lo_v)/step-1e-7))):
                    a,b = lo_u+i*step,lo_v+j*step
                    clipped = clip_polygon(pts,u,a,True)
                    clipped = clip_polygon(clipped,u,a+step,False)
                    clipped = clip_polygon(clipped,v,b,True)
                    clipped = clip_polygon(clipped,v,b+step,False)
                    if len(clipped)>=3: cells.append((clipped,a,b,DENSITY,DENSITY))
        for points,a,b,du,dv in cells:
            offset = len(verts)
            verts.extend(points)
            faces.append(tuple(range(offset,offset+len(points))))
            for p in points:
                pu = min(60,max(0,(p.dot(u)-a)*du))
                pv = min(60,max(0,(p.dot(v)-b)*dv))
                if hero and 'hero_crop_v' in obj:
                    crop = obj['hero_crop_v']
                    image_y = float(crop[1]) - pv/60.0*(float(crop[1])-float(crop[0]))
                    uvs.append(((tx+2+pu)/256,1-(ty+2+image_y)/256))
                else:
                    uvs.append(((tx+2+pu)/256,1-(ty+62-pv)/256))
            UV_STATS.append({'hero':hero,'density_u':du,'density_v':dv,'tile':tile})
    data = bpy.data.meshes.new(source.name+' / metric UVs')
    data.from_pydata(verts,[],faces)
    data.update()
    uv = data.uv_layers.new(name='AtlasUV')
    for loop in data.loops: uv.data[loop.index].uv = uvs[loop.vertex_index]
    obj.data = data
    bpy.data.meshes.remove(source)
    for p in data.polygons: p.use_smooth = False


for obj in PARTS: map_uvs(obj)

# Baked vertex contact occlusion is independent of the repeated atlas. It adds
# readable depth around the keep, wing braces and recessed engines at no runtime
# AO cost. Flat split normals and UV seams remain intact in the exported mesh.
all_vertices,all_triangles = [],[]
for obj in PARTS:
    obj.data.calc_loop_triangles()
    offset = len(all_vertices)
    all_vertices.extend([v.co.copy() for v in obj.data.vertices])
    all_triangles.extend([tuple(offset+i for i in tri.vertices) for tri in obj.data.loop_triangles])
bvh = BVHTree.FromPolygons(all_vertices,all_triangles,all_triangles=True)
for obj in PARTS:
    ao = obj.data.color_attributes.new(name='AO',type='FLOAT_COLOR',domain='CORNER')
    for face in obj.data.polygons:
        n = face.normal.normalized()
        helper = Vector((0,0,1)) if abs(n.z)<.9 else Vector((1,0,0))
        tangent = n.cross(helper).normalized()
        bitangent = n.cross(tangent)
        for loop_index in face.loop_indices:
            vertex = obj.data.vertices[obj.data.loops[loop_index].vertex_index].co
            origin = vertex.lerp(face.center,.04) + n*.035
            blocked = 0.0
            for sample in range(10):
                angle = sample*2.3999632297
                z = .15 + .80*(sample+.5)/10
                radius = math.sqrt(1-z*z)
                direction = tangent*(math.cos(angle)*radius)+bitangent*(math.sin(angle)*radius)+n*z
                hit,_,_,distance = bvh.ray_cast(origin,direction,2.1)
                if hit is not None: blocked += .55+.45*(1-distance/2.1)
            value = 1-.42*(blocked/10) if FINAL else 1.0
            ao.data[loop_index].color = (value,value,value,1)
    obj.data.color_attributes.active_color = ao

# One material and one 256px image; alpha is an emission mask, NOT transparency.
mat = bpy.data.materials.new('Warden / single pixel atlas')
mat.use_nodes = True
mat.use_backface_culling = True
nodes,links = mat.node_tree.nodes,mat.node_tree.links
bsdf = nodes.get('Principled BSDF')
bsdf.inputs['Roughness'].default_value = .85
bsdf.inputs['Metallic'].default_value = .08
bsdf.inputs['Specular IOR Level'].default_value = .20
bsdf.inputs['Alpha'].default_value = 1
emission_links = []
if FINAL:
    image_path = OUT/'warden_atlas.png'
    if not image_path.exists(): raise RuntimeError('Run make_atlas.py before final build')
    image = bpy.data.images.load(str(image_path),check_existing=True)
    image.alpha_mode = 'CHANNEL_PACKED'
    image.pack()
    tex = nodes.new('ShaderNodeTexImage')
    tex.name = 'ONE 256x256 ATLAS / A is emission'
    tex.image = image
    tex.interpolation = 'Closest'
    tex.extension = 'EXTEND'
    links.new(tex.outputs['Color'],bsdf.inputs['Base Color'])
    vertex_color = nodes.new('ShaderNodeVertexColor')
    vertex_color.layer_name = 'AO'
    multiply = nodes.new('ShaderNodeMixRGB')
    multiply.blend_type = 'MULTIPLY'
    multiply.inputs[0].default_value = 1.0
    links.new(tex.outputs['Color'],multiply.inputs[1])
    links.new(vertex_color.outputs['Color'],multiply.inputs[2])
    links.new(multiply.outputs[0],bsdf.inputs['Base Color'])
    emission_links.append(links.new(tex.outputs['Color'],bsdf.inputs['Emission Color']))
    strength = nodes.new('ShaderNodeMath')
    strength.operation = 'MULTIPLY'
    strength.inputs[1].default_value = .8
    links.new(tex.outputs['Alpha'],strength.inputs[0])
    emission_links.append(links.new(strength.outputs[0],bsdf.inputs['Emission Strength']))
else:
    bsdf.inputs['Base Color'].default_value = (.32,.35,.39,1)

for obj in PARTS: obj.data.materials.append(mat)

# Keep separately named, editable assemblies in the .blend. Export a joined copy.
for obj in PARTS: obj['assembly'] = obj.name
triangle_count = 0
for obj in PARTS:
    obj.data.calc_loop_triangles()
    triangle_count += len(obj.data.loop_triangles)
print('WARDEN_GEOMETRY',args.stage,'triangles',triangle_count,'parts',len(PARTS),'hidden_faces_removed',REMOVED,flush=True)
if FINAL and triangle_count>5000: raise RuntimeError('Hard triangle budget exceeded: '+str(triangle_count))


def setup_studio():
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = max(1,args.samples)
    # Debian's Blender build has no OpenImageDenoise. Render true samples rather
    # than relying on a denoiser that may be unavailable on the build machine.
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 4
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 2
    scene.render.resolution_x = 1000
    scene.render.resolution_y = 800
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    scene.view_settings.view_transform = 'Standard'
    scene.view_settings.look = 'Medium High Contrast'
    scene.world.use_nodes = True
    scene.world.node_tree.nodes['Background'].inputs[0].default_value = (.065,.087,.12,1)
    scene.world.node_tree.nodes['Background'].inputs[1].default_value = .45
    for name,location,power,size,color in [
            ('Warm studio key',(-13,-20,28),2800,16,(1,.87,.70)),
            ('Cool studio fill',(22,-3,13),1900,18,(.69,.82,1)),
            ('Rear rim',(-6,24,20),3600,12,(1,.72,.40))]:
        light = bpy.data.lights.new(name,'AREA')
        light.energy,light.shape,light.size,light.color = power,'DISK',size,color
        node = bpy.data.objects.new(name,light)
        scene.collection.objects.link(node)
        node.location = location
        node.rotation_euler = (Vector((0,0,1.8))-node.location).to_track_quat('-Z','Y').to_euler()
    camera_data = bpy.data.cameras.new('Review camera')
    camera = bpy.data.objects.new('Review camera',camera_data)
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera_data.type = 'ORTHO'
    camera_data.ortho_scale = 30.0
    camera_data.lens = 50
    return camera


camera = setup_studio()
VIEWS = [('three_quarter',(29,-35,25)),('front',(0,-40,5)),
         ('side',(40,0,5)),('rear',(0,40,5)),('top',(0,0,45)),
         ('rear_quarter',(-28,34,22))]
def set_camera(location):
    camera.location = location
    camera.rotation_euler = (Vector((0,-.3,2.2))-camera.location).to_track_quat('-Z','Y').to_euler()
set_camera(VIEWS[0][1])
anchors = []
for name,location in [
    ('Gun_Port_Inner',(5.92,-11.0,.3)),('Gun_Port_Outer',(6.94,-11.0,.3)),
    ('Gun_Starboard_Inner',(-5.92,-11.0,.3)),('Gun_Starboard_Outer',(-6.94,-11.0,.3)),
    ('Engine_Port',(4.28,10.35,.15)),('Engine_Starboard',(-4.28,10.35,.15))]:
    anchor = bpy.data.objects.new(name,None)
    scene.collection.objects.link(anchor)
    anchor.location = location
    anchor.empty_display_type = 'ARROWS'
    anchor.empty_display_size = .5
    anchors.append(anchor)
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == 'VIEW_3D':
            space = area.spaces.active
            space.region_3d.view_location = Vector((0,0,2.2))
            space.region_3d.view_distance = 32
            space.region_3d.view_rotation = camera.rotation_euler.to_quaternion()
            space.shading.type = 'MATERIAL'

source_path = OUT/'source/warden_source.blend' if FINAL else REVIEW/'warden_blockout.blend'
bpy.ops.wm.save_as_mainfile(filepath=str(source_path))
if not args.skip_render:
    for view,location in VIEWS:
        set_camera(location)
        scene.render.filepath = str(REVIEW/f'{args.stage}_{view}.png')
        bpy.ops.render.render(write_still=True)

# Export only a prepared joined copy, never the studio. Anchors share its origin.
bpy.ops.object.select_all(action='DESELECT')
exports = []
for obj in PARTS:
    copy = obj.copy()
    copy.data = obj.data.copy()
    scene.collection.objects.link(copy)
    copy.select_set(True)
    exports.append(copy)
bpy.context.view_layer.objects.active = exports[0]
bpy.ops.object.join()
hull = bpy.context.object
hull.name = 'WardenHull'
# Blender's -Y nose would become +Z with glTF's Y-up conversion. Bake a proper
# half-turn into the exported copy and anchors; no negative scale or root shim.
for vertex in hull.data.vertices:
    vertex.co.x = -vertex.co.x
    vertex.co.y = -vertex.co.y
for anchor in anchors:
    anchor.location.x = -anchor.location.x
    anchor.location.y = -anchor.location.y
# Remove duplicate positions only where UV/flat normals are still stored per loop.
bm = bmesh.new()
bm.from_mesh(hull.data)
bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00001)
bm.to_mesh(hull.data)
bm.free()
hull.data.update()
hull.data.calc_loop_triangles()
degenerate = [t.index for t in hull.data.loop_triangles if t.area < 1e-9]
if degenerate: raise RuntimeError('Degenerate export triangles: '+str(degenerate[:10]))
for anchor in anchors: anchor.select_set(True)
glb_path = OUT/'warden_patrol_fighter.glb' if FINAL else REVIEW/'warden_blockout.glb'
if FINAL:
    # glTF PBR cannot express packed-alpha emission. The portable fallback is
    # opaque painted PBR; the shipped Godot material decodes the same atlas alpha.
    for link in emission_links: links.remove(link)
    bsdf.inputs['Emission Color'].default_value = (0,0,0,1)
    bsdf.inputs['Emission Strength'].default_value = 0
bpy.ops.export_scene.gltf(filepath=str(glb_path),export_format='GLB',use_selection=True,
                          export_yup=True,export_materials='EXPORT',export_texcoords=True,
                          export_normals=True,export_vertex_color='ACTIVE',
                          export_cameras=False,export_lights=False)

lo = [min(v.co[i] for v in hull.data.vertices) for i in range(3)]
hi = [max(v.co[i] for v in hull.data.vertices) for i in range(3)]
manifest = {
    'name':'Warden Patrol Fighter','stage':args.stage,
    'triangles':len(hull.data.loop_triangles),'materials':1,'atlas':[256,256],
    'editable_assemblies':len(PARTS),'buried_faces_removed':REMOVED,
    'blender_dimensions_xyz':[round(hi[i]-lo[i],4) for i in range(3)],
    'godot_dimensions_xyz':[round(hi[i]-lo[i],4) for i in [0,2,1]],
    'forward':'-Z','up':'+Y','ordinary_surface_texels_per_metre':DENSITY,
    'hero_islands':sum(1 for item in UV_STATS if item['hero']),
    'emission':'Packed atlas alpha, opaque material; native Godot shader supplied',
    'source':'source/warden_source.blend' if FINAL else source_path.name,'export':str(glb_path.name),
}
manifest_path = OUT/'manifest.json' if FINAL else REVIEW/'manifest_blockout.json'
manifest_path.write_text(json.dumps(manifest,indent=2)+'\n')
print('WARDEN_MANIFEST',json.dumps(manifest),flush=True)
