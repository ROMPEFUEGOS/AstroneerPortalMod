"""Edición mínima de recursos cocinados de UE 4.27 (.uasset + .uexp).

Lee la cabecera, permite cambiar nombres, añadir importaciones y editar propiedades,
y la vuelve a escribir recalculando todos los desplazamientos."""
import struct


class Reader:
    def __init__(self, data, pos=0):
        self.d, self.p = data, pos

    def f(self, fmt):
        v = struct.unpack_from('<' + fmt, self.d, self.p)
        self.p += struct.calcsize('<' + fmt)
        return v[0] if len(v) == 1 else v

    def raw(self, n):
        v = self.d[self.p:self.p + n]
        self.p += n
        return v

    def s(self):
        n = self.f('i')
        if n == 0:
            return None
        if n < 0:
            return self.raw(-2 * n).decode('utf-16le')[:-1]
        return self.raw(n).decode('latin1')[:-1]


def pack_str(s):
    if s is None:
        return struct.pack('<i', 0)
    try:
        b = s.encode('ascii') + b'\0'
        return struct.pack('<i', len(b)) + b
    except UnicodeEncodeError:
        b = s.encode('utf-16le') + b'\0\0'
        return struct.pack('<i', -(len(b) // 2)) + b


def text(s):
    """FText sin tabla de cadenas, invariable a la cultura."""
    return struct.pack('<IbI', 2, -1, 1) + pack_str(s)


class Asset:
    def __init__(self, path):
        self.head = open(path + '.uasset', 'rb').read()
        body = open(path + '.uexp', 'rb').read()
        r = Reader(self.head)
        self.tag, self.legacy, self.ue3, self.ue4, self.lic = r.f('Iiiii')
        assert self.tag == 0x9E2A83C1 and self.legacy == -7, 'formato inesperado'
        n = r.f('i')
        self.custom = r.raw(20 * n)
        self.ncustom = n
        self.hsize = r.f('i')
        self.folder = r.s()
        self.flags = r.f('I')
        nc, no = r.f('ii')
        self.gather = r.f('ii')
        ec, eo = r.f('ii')
        ic, io = r.f('ii')
        dep = r.f('i')
        self.soft = r.f('ii')
        self.search, self.thumb = r.f('ii')
        self.guid = r.raw(16)
        g = r.f('i')
        self.gens = [list(r.f('ii')) for _ in range(g)]
        self.engine = []
        for _ in range(2):
            self.engine.append((r.raw(10), r.s()))
        self.compression, chunks = r.f('Ii')
        assert chunks == 0
        self.source = r.f('I')
        assert r.f('i') == 0  # AdditionalPackagesToCook
        reg = r.f('i')
        self.bulk = r.f('q')
        self.tile = r.f('i')
        cid = r.f('i')
        self.chunks = [r.f('i') for _ in range(cid)]
        pc, po = r.f('ii')
        assert r.p == no, ('resumen', r.p, no)
        self.names = []
        for _ in range(nc):
            self.names.append((r.s(), r.f('I')))
        self.softdata = b''
        gap = self.head[r.p:io]
        assert not gap or self.soft[0], ('hueco', len(gap))
        self.gap = gap
        r.p = io
        self.imports = [list(r.f('iiiiiii')) for _ in range(ic)]
        assert r.p == eo
        self.exports = []
        for _ in range(ec):
            v = list(r.f('iiiiiiIqqiii')) + [r.raw(16)] + list(r.f('Iii')) + list(r.f('iiiii'))
            self.exports.append(v)
        assert r.p == dep, ('dependencias', r.p, dep)
        self.depends = self.head[dep:reg] if reg else self.head[dep:po]
        self.registry = self.head[reg:po] if reg else b''
        r.p = po
        self.preload = [r.f('i') for _ in range(pc)]
        assert r.p == self.hsize == len(self.head), ('final', r.p, self.hsize)
        self.data = [body[e[8] - self.hsize:e[8] - self.hsize + e[7]] for e in self.exports]
        self.tail = body[sum(e[7] for e in self.exports):]
        self.has_reg = bool(reg)

    # -- nombres e importaciones
    def name(self, i, n=0):
        return self.names[i][0] + ('_%d' % (n - 1) if n else '')

    def add_name(self, s):
        for i, (x, _) in enumerate(self.names):
            if x == s:
                return i
        self.names.append((s, 0))  # el juego no comprueba el hash
        return len(self.names) - 1

    def rename(self, table):
        for i, (x, h) in enumerate(self.names):
            if x in table:
                self.names[i] = (table[x], 0)

    def import_name(self, i):
        v = self.imports[-i - 1]
        return self.name(v[5], v[6])

    def find_import(self, name, package=None):
        for k, v in enumerate(self.imports):
            if self.name(v[5], v[6]) == name and (package is None or (v[4] and self.import_name(v[4]) == package)):
                return -k - 1
        raise KeyError(name)

    def add_import_like(self, like, package, obj):
        """Nueva importación con la misma clase que «like», también en las precargas."""
        src = self.imports[-like - 1]
        pk = list(self.imports[-src[4] - 1])
        pk[5], pk[6] = self.add_name(package), 0
        self.imports.append(pk)
        new = list(src)
        new[4], new[5], new[6] = -len(self.imports), self.add_name(obj), 0
        self.imports.append(new)
        idx = -len(self.imports)
        for e in self.exports:
            if e[16] < 0:
                continue
            pos = e[16]
            for k in range(17, 21):
                seg = self.preload[pos:pos + e[k]]
                if like in seg:
                    at = pos + seg.index(like) + 1
                    self.preload.insert(at, idx)
                    e[k] += 1
                    for o in self.exports:
                        if o is not e and o[16] >= at:
                            o[16] += 1
                pos += e[k]
        return idx

    def add_import(self, class_package, class_name, outer, obj):
        self.imports.append([self.add_name(class_package), 0, self.add_name(class_name), 0, outer, self.add_name(obj), 0])
        return -len(self.imports)

    def add_export_like(self, like, name, number, data, swap, skip=()):
        """Nuevo export con la cabecera de «like» (índice base 0). «swap» cambia referencias en
        cabecera y precargas; quien esperaba a «like» espera también al nuevo, salvo los de «skip»."""
        src = self.exports[like]
        new = list(src)
        new[:4] = [swap.get(v, v) for v in src[:4]]
        new[4], new[5] = self.add_name(name), number
        idx = len(self.exports) + 1
        for i, e in enumerate(self.exports):
            pos = e[16]
            for k in range(17, 21):
                seg = self.preload[pos:pos + e[k]]
                if like + 1 in seg and i not in skip:
                    at = pos + seg.index(like + 1) + 1
                    self.preload.insert(at, idx)
                    e[k] += 1
                    for o in self.exports:
                        if o is not e and o[16] >= at:
                            o[16] += 1
                pos += e[k]
        a, new[16] = src[16], len(self.preload)
        self.preload += [swap.get(v, v) for v in self.preload[a:a + sum(src[17:21])]]
        self.exports.append(new)
        self.data.append(data)
        self.depends += struct.pack('<i', 0)
        return idx

    # -- escritura
    def write(self, path):
        def build(off):
            o = bytearray()
            o += struct.pack('<Iiiii', self.tag, self.legacy, self.ue3, self.ue4, self.lic)
            o += struct.pack('<i', self.ncustom) + self.custom
            o += struct.pack('<i', off['size']) + pack_str(self.folder) + struct.pack('<I', self.flags)
            o += struct.pack('<ii', len(self.names), off['names'])
            o += struct.pack('<ii', *self.gather)
            o += struct.pack('<ii', len(self.exports), off['exports'])
            o += struct.pack('<ii', len(self.imports), off['imports'])
            o += struct.pack('<i', off['depends'])
            o += struct.pack('<ii', self.soft[0], off['gap'] if self.soft[0] else self.soft[1])
            o += struct.pack('<ii', self.search, self.thumb) + self.guid
            o += struct.pack('<i', len(self.gens))
            for _ in self.gens:
                o += struct.pack('<ii', len(self.exports), len(self.names))
            for ver, br in self.engine:
                o += ver + pack_str(br)
            o += struct.pack('<IiIi', self.compression, 0, self.source, 0)
            o += struct.pack('<i', off['registry'] if self.has_reg else 0)
            o += struct.pack('<q', off['size'] + sum(map(len, self.data)))
            o += struct.pack('<i', self.tile) + struct.pack('<i', len(self.chunks))
            for c in self.chunks:
                o += struct.pack('<i', c)
            o += struct.pack('<ii', len(self.preload), off['preload'])
            off['names'] = len(o)
            for s, h in self.names:
                o += pack_str(s) + struct.pack('<I', h)
            off['gap'] = len(o)
            o += self.gap
            off['imports'] = len(o)
            for v in self.imports:
                o += struct.pack('<iiiiiii', *v)
            off['exports'] = len(o)
            pos = off['size']
            for e, d in zip(self.exports, self.data):
                e[7], e[8] = len(d), pos
                pos += len(d)
                o += struct.pack('<iiiiiiIqqiii', *e[:12]) + e[12] + struct.pack('<Iii', *e[13:16]) + struct.pack('<iiiii', *e[16:21])
            off['depends'] = len(o)
            o += self.depends
            off['registry'] = len(o)
            o += self.registry
            off['preload'] = len(o)
            for p in self.preload:
                o += struct.pack('<i', p)
            off['size'] = len(o)
            return bytes(o)
        off = dict.fromkeys(('size', 'names', 'gap', 'imports', 'exports', 'depends', 'registry', 'preload'), 0)
        build(off)
        head = build(off)
        assert build(off) == head
        open(path + '.uasset', 'wb').write(head)
        open(path + '.uexp', 'wb').write(b''.join(self.data) + self.tail)

    # -- propiedades de un export
    def export(self, name):
        for i, e in enumerate(self.exports):
            if self.name(e[4], e[5]) == name:
                return i
        raise KeyError(name)

    def props(self, i):
        """[(nombre, tipo, inicio de etiqueta, posición del tamaño, inicio del valor, fin)]"""
        r, out = Reader(self.data[i]), []
        while True:
            a = r.p
            k = self.name(*r.f('ii'))
            if k == 'None':
                return out, a
            t = self.name(*r.f('ii'))
            sp = r.p
            size, _ = r.f('ii')
            if t == 'StructProperty':
                r.p += 24
            elif t == 'BoolProperty':
                r.p += 1
            elif t in ('ByteProperty', 'EnumProperty', 'ArrayProperty', 'SetProperty'):
                r.p += 8
            elif t == 'MapProperty':
                r.p += 16
            if r.f('B'):
                r.p += 16
            out.append((k, t, a, sp, r.p, r.p + size))
            r.p += size

    def prop(self, i, name):
        for p in self.props(i)[0]:
            if p[0] == name:
                return p
        raise KeyError(name)

    def value(self, i, name):
        p = self.prop(i, name)
        return self.data[i][p[4]:p[5]]

    def set_value(self, i, name, raw):
        _, _, _, sp, a, b = self.prop(i, name)
        d = self.data[i]
        self.data[i] = d[:sp] + struct.pack('<i', len(raw)) + d[sp + 4:a] + raw + d[b:]

    def append_ref(self, i, name, like, new):
        """Añade «new» a un array de referencias, justo detrás de «like»."""
        v = self.value(i, name)
        n = struct.unpack_from('<i', v)[0]
        refs = list(struct.unpack_from('<%di' % n, v, 4))
        assert len(v) == 4 + 4 * n and like in refs
        refs.insert(refs.index(like) + 1, new)
        self.set_value(i, name, struct.pack('<%di' % (n + 2), n + 1, *refs))
