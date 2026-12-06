"""Inspect the editable Warden and its GLB without rendering either.

Run from the repository root:
  blender -b assets/models/warden_blender/source/warden_source.blend --python-exit-code 1 \
    --python tools/assets/warden_blender/validate_warden.py

AABB contacts are a conservative attachment check, not a watertight union test.
Hero artwork intentionally uses a different texel density from repeated tiles.
"""
import json
import math
import struct
from pathlib import Path

import bpy
from mathutils import Vector

REPO = Path(__file__).resolve().parents[3]
ASSET = REPO / 'assets/models/warden_blender'
REPORT_PATH = ASSET / 'validation_report.json'
HARD_TRIANGLE_LIMIT = 5000
CONTACT_TOLERANCE = 0.035
failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


def finite(values):
    return all(math.isfinite(float(value)) for value in values)


def percentile(values, fraction):
    if not values:
        return None
    ordered = sorted(values)
    index = fraction * (len(ordered)-1)
    lo = int(index)
    return ordered[lo] + (ordered[min(lo+1,len(ordered)-1)]-ordered[lo])*(index-lo)


collection = bpy.data.collections.get('WARDEN / editable assemblies')
check(collection is not None, 'The editable assembly collection is missing')
objects = [obj for obj in collection.all_objects if obj.type == 'MESH'] if collection else []
check(bool(objects), 'The editable source must contain actual mesh assemblies')
triangles = 0
source_materials = set()
geometry_errors = []
normal_errors = []
uv_errors = []
ao_errors = []
uv_densities = []
ordinary_densities = []
ordinary_anisotropy = []
bounds = {}

for obj in objects:
    data = obj.data
    data.calc_loop_triangles()
    triangles += len(data.loop_triangles)
    source_materials.update(material for material in data.materials if material)
    points = [obj.matrix_world @ vertex.co for vertex in data.vertices]
    if not points or not all(finite(p) for p in points):
        geometry_errors.append(obj.name + ': missing/nonfinite vertices')
        continue
    bounds[obj.name] = (
        Vector([min(point[i] for point in points) for i in range(3)]),
        Vector([max(point[i] for point in points) for i in range(3)]),
    )
    for face in data.polygons:
        if not finite(face.normal) or abs(face.normal.length-1.0)>0.001:
            normal_errors.append(obj.name + ': invalid normal ' + str(face.index))
    uv_layer = data.uv_layers.active
    check(uv_layer is not None, obj.name + ': missing UV layer')
    colours = data.color_attributes.get('AO')
    check(colours is not None and colours.domain == 'CORNER', obj.name + ': missing per-corner baked AO')
    if colours:
        if not all(finite(item.color) and all(0 <= c <= 1 for c in item.color) for item in colours.data):
            ao_errors.append(obj.name)
    if uv_layer is None:
        continue
    for loop in uv_layer.data:
        if not finite(loop.uv) or any(c < -1e-6 or c > 1+1e-6 for c in loop.uv):
            uv_errors.append(obj.name + ': invalid/out-of-range UV')
            break
    for tri in data.loop_triangles:
        a,b,c = [points[index] for index in tri.vertices]
        e1,e2 = b-a,c-a
        cross = e1.cross(e2)
        area = cross.length * 0.5
        if not math.isfinite(area) or area < 1e-9:
            geometry_errors.append(obj.name + ': zero-area triangle ' + str(tri.index))
            continue
        ua,ub,uc = [uv_layer.data[index].uv.copy()*256 for index in tri.loops]
        p,q = ub-ua,uc-ua
        uv_area = abs(p.x*q.y-p.y*q.x) * 0.5
        if not math.isfinite(uv_area) or uv_area < 1e-10:
            uv_errors.append(obj.name + ': collapsed UV triangle ' + str(tri.index))
            continue
        density = math.sqrt(uv_area/area)
        uv_densities.append(density)
        # The cockpit pane is painted uniquely into cell 9; other hero panels
        # retain their explicit object metadata. Repeated faces should remain
        # near eight square texels per metre, including bevels and large splits.
        center = (ua+ub+uc)/3
        tile = int(center.x//64) + 4*int((256-center.y)//64)
        hero = bool(obj.get('hero',False)) or tile == 9
        if not hero:
            ordinary_densities.append(density)
            x = e1.length
            wx = e1/x
            wy = cross.normalized().cross(wx)
            d,e = e2.dot(wx),e2.dot(wy)
            if abs(e) > 1e-12:
                j00,j10 = p.x/x,p.y/x
                j01,j11 = (q.x-j00*d)/e,(q.y-j10*d)/e
                aa,bb,cc = j00*j00+j10*j10,j00*j01+j10*j11,j01*j01+j11*j11
                disc = math.sqrt(max(0,(aa-cc)**2+4*bb*bb))
                small,large = max(0,(aa+cc-disc)*.5),max(0,(aa+cc+disc)*.5)
                ordinary_anisotropy.append(math.sqrt(large/max(small,1e-20)))

check(0 < triangles <= HARD_TRIANGLE_LIMIT, 'Source exceeds the 5,000-triangle hard limit or is empty')
check(len(source_materials) == 1, 'Editable assemblies must share one material')
check(not geometry_errors, 'Source contains invalid or degenerate geometry')
check(not normal_errors, 'Source contains invalid normals')
check(not uv_errors, 'Source contains missing, collapsed or invalid UVs')
check(not ao_errors, 'Source contains invalid baked vertex occlusion')

images = set()
for material in source_materials:
    check(material.use_nodes, 'Source material must be node-based')
    if material.use_nodes:
        images.update(node.image for node in material.node_tree.nodes if node.type == 'TEX_IMAGE' and node.image)
check(len(images) == 1, 'Source material must reference one texture atlas')
for image in images:
    check(tuple(image.size) == (256,256), 'Source atlas must be 256 by 256 pixels')
    check(image.alpha_mode == 'CHANNEL_PACKED', 'Atlas alpha must remain a packed light mask')

# An assembly is suspicious if even its expanded bounding box cannot reach the
# rest of the ship. Deliberate shallow decal offsets are permitted by tolerance.
names = list(bounds)
contacts = {name:[] for name in names}
for index,name in enumerate(names):
    alo,ahi = bounds[name]
    for other in names[index+1:]:
        blo,bhi = bounds[other]
        if all(alo[i] <= bhi[i]+CONTACT_TOLERANCE and blo[i] <= ahi[i]+CONTACT_TOLERANCE for i in range(3)):
            contacts[name].append(other)
            contacts[other].append(name)
components = []
unseen = set(names)
while unseen:
    todo = [unseen.pop()]
    component = []
    while todo:
        name = todo.pop()
        component.append(name)
        for other in contacts[name]:
            if other in unseen:
                unseen.remove(other)
                todo.append(other)
    components.append(sorted(component))
components.sort(key=len,reverse=True)
check(len(components) == 1, 'Potential floating assemblies detected by conservative contact graph')


def inspect_glb(path):
    data = path.read_bytes()
    check(len(data) >= 20, 'GLB header is truncated')
    if len(data) < 20:
        return {}
    magic,version,total = struct.unpack_from('<III',data)
    check(magic == 0x46546C67 and version == 2 and total == len(data), 'GLB must have a valid version-2 header')
    chunks = {}
    offset = 12
    while offset+8 <= len(data):
        length,kind = struct.unpack_from('<II',data,offset)
        offset += 8
        check(offset+length <= len(data), 'GLB chunk exceeds the file length')
        chunks[kind] = data[offset:offset+length]
        offset += length
    check(offset == len(data), 'GLB has trailing or truncated chunk data')
    check(0x4E4F534A in chunks, 'GLB JSON chunk is missing')
    if 0x4E4F534A not in chunks:
        return {}
    document = json.loads(chunks[0x4E4F534A])
    meshes = document.get('meshes',[])
    materials = document.get('materials',[])
    exported_images = document.get('images',[])
    check(len(meshes) == 1, 'GLB must contain one joined hull mesh')
    check(len(materials) == 1, 'GLB must contain one material')
    check(len(exported_images) == 1, 'GLB must contain one embedded atlas image')
    exported_triangles = 0
    attributes = set()
    for mesh in meshes:
        for primitive in mesh.get('primitives',[]):
            check(primitive.get('mode',4) == 4, 'GLB primitive must be a triangle list')
            check(primitive.get('material') == 0, 'GLB primitive must use the shared material')
            attrs = primitive.get('attributes',{})
            attributes.update(attrs)
            check({'POSITION','NORMAL','TEXCOORD_0','COLOR_0'} <= set(attrs), 'GLB is missing normals, UVs or baked AO')
            accessor = document['accessors'][primitive.get('indices',attrs['POSITION'])]
            check(accessor['count'] % 3 == 0, 'GLB primitive has incomplete triangles')
            exported_triangles += accessor['count']//3
    check(exported_triangles == triangles, 'GLB triangle count differs from the editable source')
    check(0 < exported_triangles <= HARD_TRIANGLE_LIMIT, 'GLB exceeds the hard triangle budget')
    for material in materials:
        check(material.get('alphaMode','OPAQUE') == 'OPAQUE', 'Packed atlas alpha must not enable transparency')
        check(not material.get('doubleSided',False), 'GLB must cull hidden back faces')
    embedded_dimensions = []
    for image in exported_images:
        check('bufferView' in image, 'GLB atlas must be embedded')
        if 'bufferView' not in image:
            continue
        view = document['bufferViews'][image['bufferView']]
        payload = chunks.get(0x004E4942,b'')[view.get('byteOffset',0):view.get('byteOffset',0)+view['byteLength']]
        check(payload.startswith(b'\x89PNG\r\n\x1a\n') and len(payload)>=24, 'GLB atlas must contain a valid PNG header')
        if payload.startswith(b'\x89PNG\r\n\x1a\n') and len(payload)>=24:
            size = struct.unpack_from('>II',payload,16)
            embedded_dimensions.append(list(size))
            check(size == (256,256), 'Embedded GLB atlas must be 256 by 256')
    return {
        'triangles':exported_triangles,'meshes':len(meshes),'materials':len(materials),
        'images':len(exported_images),'attributes':sorted(attributes),
        'embedded_atlas_dimensions':embedded_dimensions,'bytes':len(data),
    }


glb_path = ASSET/'warden_patrol_fighter.glb'
check(glb_path.exists(), 'The exported GLB is missing')
glb = inspect_glb(glb_path) if glb_path.exists() else {}
manifest_path = ASSET/'manifest.json'
if manifest_path.exists():
    manifest = json.loads(manifest_path.read_text())
    check(manifest.get('triangles') == triangles, 'Manifest triangle count differs from the source')
    check(manifest.get('editable_assemblies') == len(objects), 'Manifest assembly count differs from the source')
    check(manifest.get('materials') == 1 and manifest.get('atlas') == [256,256], 'Manifest material/atlas counts are invalid')

report = {
    'passed':not failures,'source_file':str(Path(bpy.data.filepath).relative_to(REPO)),
    'editable_assemblies':len(objects),'source_triangles':triangles,
    'source_materials':len(source_materials),'source_atlases':len(images),
    'contact_graph':{'tolerance_metres':CONTACT_TOLERANCE,'components':len(components),
                     'detached_components':components[1:]},
    'uv_density':{
        'ordinary_triangle_count':len(ordinary_densities),
        'ordinary_texels_per_metre_min':min(ordinary_densities) if ordinary_densities else None,
        'ordinary_texels_per_metre_median':percentile(ordinary_densities,.5),
        'ordinary_texels_per_metre_max':max(ordinary_densities) if ordinary_densities else None,
        'ordinary_anisotropy_p95':percentile(ordinary_anisotropy,.95),
        'all_texels_per_metre_min':min(uv_densities) if uv_densities else None,
        'all_texels_per_metre_max':max(uv_densities) if uv_densities else None,
        'note':'Ordinary surfaces are metric-mapped; unique glass/heraldry panels are deliberate hero islands.',
    },
    'invalid_geometry':geometry_errors,'invalid_normals':normal_errors,
    'invalid_uvs':uv_errors,'invalid_vertex_ao':ao_errors,
    'glb':glb,'failures':failures,
}
REPORT_PATH.write_text(json.dumps(report,indent=2)+'\n')
print('WARDEN ASSET VALIDATION: '+('PASS' if not failures else 'FAIL'),flush=True)
print(json.dumps(report,indent=2),flush=True)
if failures:
    raise RuntimeError('; '.join(failures))
