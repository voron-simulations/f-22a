"""Minimal reader for DCS .EDM v10 models: enough to find render nodes and connectors.

Format as reverse engineered by Blender_ioEDM (https://github.com/ndevenish/Blender_ioEDM); v10
differs from what it documents in that the root node has no byte before its bounding boxes.

Coordinates are the model's: x forward, y up, z right, in metres.

Usage: uv run edm.py MODEL.EDM    lists connectors with their positions
"""
import struct
import sys

ANIMATED = ('model::ArgAnimationNode', 'model::ArgPositionNode', 'model::ArgRotationNode',
            'model::ArgScaleNode', 'model::ArgAnimatedBone')


class _Reader:
    def __init__(self, data):
        self.data, self.pos, self.strings = data, 0, []

    def take(self, fmt):
        values = struct.unpack_from(fmt, self.data, self.pos)
        self.pos += struct.calcsize(fmt)
        return values

    def u8(self): return self.take('<B')[0]
    def u32(self): return self.take('<I')[0]
    def i32(self): return self.take('<i')[0]
    def f32(self, n): return self.take('<%df' % n)
    def f64(self, n): return self.take('<%dd' % n)

    def raw(self, n):
        chunk = self.data[self.pos:self.pos + n]
        self.pos += n
        return chunk

    def lookup(self):
        """v10 type and property names are indices into the string table."""
        return self.strings[self.u32()]

    def inline(self):
        """Node names are stored inline, length-prefixed."""
        n = self.u32()
        assert n < 400, (n, self.pos)
        return self.raw(n).decode('cp1251')


_VECTOR_SIZE = {'float': 1, 'osg::Vec2f': 2, 'osg::Vec3f': 3}


def _prop(r):
    kind, name = r.lookup(), r.lookup()
    if kind == 'model::Property<unsigned int>':
        return name, r.u32()
    if kind == 'model::Property<float>':
        return name, r.f32(1)[0]
    if kind == 'model::Property<osg::Vec2f>':
        return name, r.f32(2)
    if kind == 'model::Property<osg::Vec3f>':
        return name, r.f32(3)
    if kind == 'model::Property<osg::Vec3d>':
        return name, r.f64(3)
    if kind.startswith('model::AnimatedProperty<'):
        size = _VECTOR_SIZE[kind[len('model::AnimatedProperty<'):-1]]
        arg, count = r.u32(), r.u32()
        return name, (arg, [(r.f64(1)[0], r.f32(size)) for _ in range(count)])
    if kind == 'model::ArgumentProperty':
        return name, r.u32()
    raise ValueError('property type %s at %d' % (kind, r.pos))


def _props(r):
    return dict(_prop(r) for _ in range(r.u32()))


def _base(r):
    return {'name': r.inline(), 'version': r.u32(), 'props': _props(r)}


def _material(r):
    material = {}
    for _ in range(r.u32()):
        key = r.lookup()
        if key in ('BLENDING', 'CULLING', 'SHADOWS'):
            material[key] = r.u8()
        elif key == 'DEPTH_BIAS':
            material[key] = r.u32()
        elif key == 'TEXTURE_COORDINATES_CHANNELS':
            material[key] = r.take('<%di' % r.u32())
        elif key in ('MATERIAL_NAME', 'NAME'):
            material[key] = r.lookup()
        elif key == 'VERTEX_FORMAT':
            material[key] = r.raw(r.u32())
        elif key in ('UNIFORMS', 'ANIMATED_UNIFORMS'):
            material[key] = _props(r)
        elif key == 'TEXTURES':
            textures = []
            for _ in range(r.u32()):
                index = r.u32()
                r.i32()
                name = r.lookup()
                r.take('<4I')
                r.f32(16)
                textures.append((index, name))
            material[key] = textures
        else:
            raise ValueError('material key %s at %d' % (key, r.pos))
    return material


def _matrix(values):
    """osg stores matrices column-major; returns rows."""
    return [[values[c * 4 + row] for c in range(4)] for row in range(4)]


def _keys(r, size):
    return [(r.u32(), [(r.f64(1)[0], r.f64(size)) for _ in range(r.u32())]) for _ in range(r.u32())]


def _scale_keys(r):
    out = []
    for _ in range(r.u32()):
        arg = r.u32()
        first = [(r.f64(1)[0], r.f64(4)) for _ in range(r.u32())]
        second = [(r.f64(1)[0], r.f64(3)) for _ in range(r.u32())]
        out.append((arg, first, second))
    return out


def _node(r, kind):
    node = _base(r)
    node['type'] = kind
    if kind == 'model::Node':
        pass
    elif kind == 'model::TransformNode':
        node['matrix'] = _matrix(r.f64(16))
    elif kind == 'model::Bone':
        r.f64(32)
    elif kind in ANIMATED:
        node['base'] = {'matrix': _matrix(r.f64(16)), 'position': r.f64(3), 'quat1': r.f64(4),
                        'quat2': r.f64(4), 'scale': r.f64(3)}
        node['pos'], node['rot'], node['scale'] = _keys(r, 3), _keys(r, 4), _scale_keys(r)
        if kind == 'model::ArgAnimatedBone':
            r.f64(16)
    elif kind == 'model::ArgVisibilityNode':
        node['vis'] = [(r.u32(), [r.f64(2) for _ in range(r.u32())]) for _ in range(r.u32())]
    elif kind == 'model::LodNode':
        node['lod'] = [r.f64(2) for _ in range(r.u32())]
    else:
        raise ValueError('node type %s at %d' % (kind, r.pos))
    return node


def _vertices(r):
    count, stride = r.u32(), r.u32()
    flat = r.f32(count * stride)
    return [flat[i:i + stride] for i in range(0, len(flat), stride)]


def _indices(r):
    kind, count = r.u8(), r.u32()
    r.u32()
    return r.take('<%d%s' % (count, 'BHI'[kind]))


def _object(r, kind):
    node = _base(r)
    node['type'] = kind
    if kind == 'model::Connector':
        node['parent'] = r.u32()
        r.u32()
    elif kind == 'model::RenderNode':
        r.u32()
        node['material'] = r.u32()
        count = r.u32()
        node['parents'] = ([(r.u32(), r.i32())] if count == 1
                           else [(r.u32(), r.i32(), r.i32()) for _ in range(count)])
        node['verts'], node['idx'] = _vertices(r), _indices(r)
    elif kind == 'model::ShellNode':
        node['parent'] = r.u32()
        r.raw(r.u32())
        node['verts'], node['idx'] = _vertices(r), _indices(r)
    elif kind == 'model::SkinNode':
        r.u32()
        node['material'] = r.u32()
        node['bones'] = r.take('<%dI' % r.u32())
        r.u32()
        node['verts'], node['idx'] = _vertices(r), _indices(r)
    elif kind == 'model::LightNode':
        node['parent'] = r.u32()
        r.u8()
        node['light'] = _props(r)
        r.u8()
    else:
        raise ValueError('object type %s at %d' % (kind, r.pos))
    return node


def read(path):
    """Returns {'materials', 'nodes', 'objects'}; objects maps CONNECTORS, RENDER_NODES, ... to lists."""
    with open(path, 'rb') as f:
        r = _Reader(f.read())
    assert r.raw(3) == b'EDM', 'not an EDM file'
    version = r.take('<H')[0]
    assert version == 10, 'only EDM v10 is supported, got %d' % version
    r.strings = [s.decode('cp1251') for s in r.raw(r.u32()).split(b'\0')]
    for _ in range(2):  # type count indexes, not needed to read
        for _ in range(r.u32()):
            r.lookup()
            r.u32()
    assert r.lookup() == 'model::RootNode'
    _base(r)
    r.f64(18)  # bounding boxes
    materials = [_material(r) for _ in range(r.u32())]
    r.take('<2I')
    nodes = [_node(r, r.lookup()) for _ in range(r.u32())]
    for node, parent in zip(nodes, r.take('<%di' % len(nodes))):
        node['parent'] = parent
    objects = {}
    for _ in range(r.u32()):
        key = r.lookup()
        objects[key] = [_object(r, r.lookup()) for _ in range(r.u32())]
    assert r.pos == len(r.data), 'unread data from %d of %d' % (r.pos, len(r.data))
    return {'materials': materials, 'nodes': nodes, 'objects': objects}


def _multiply(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def world_matrix(model, node_index):
    """Model-space transform of a node at rest, or None under an animated node."""
    result = [[float(i == j) for j in range(4)] for i in range(4)]
    while node_index >= 0:
        node = model['nodes'][node_index]
        if node['type'] in ANIMATED:
            return None
        if node['type'] == 'model::TransformNode':
            result = _multiply(node['matrix'], result)
        node_index = node['parent']
    return result


def connector_position(model, connector):
    m = world_matrix(model, connector['parent'])
    return None if m is None else (m[0][3], m[1][3], m[2][3])


def main(path):
    model = read(path)
    for connector in model['objects'].get('CONNECTORS', []):
        position = connector_position(model, connector)
        where = 'animated' if position is None else '%8.4f %8.4f %8.4f' % position
        print('%-32s %s' % (connector['name'], where))


if __name__ == '__main__':
    main(sys.argv[1])
