#!/usr/bin/env python3
"""Genera PortalArch_P.pak a partir de la copia instalada del juego.

uso: build.py <repak> <pakchunk0 del juego> <salida.pak>
Clona el arco de sensor XL como objeto nuevo y lo añade al catálogo y a la impresora grande."""
import os, shutil, struct, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from uasset import Asset, text

NAME = 'Portal XL'
KIND = 'Transporte'
INFO = ('Crúzalo a pie, en vehículo o en raíl y saldrás por el otro portal que tenga el mismo canal. '
        'Elige el canal en su panel. Solo se entra por un lado.')
BYTES, TUNGSTEN = 10000, 4.0
MOD = '/Game/Mods/PortalArch/'
PANEL_AT = (235.0, 965.0, 230.0)
BASE = (0.10, 0.02, 1.0, 1.0)
EDGE = (0.75, 0.35, 1.0, 1.0)

repak, pak, out = sys.argv[1:4]
tmp = tempfile.mkdtemp(prefix='portalarch-')
src, dst = tmp + '/src/', tmp + '/dst/'


def get(a):
    os.makedirs(os.path.dirname(src + a), exist_ok=True)
    for e in ('.uasset', '.uexp'):
        with open(src + a + e, 'wb') as f:
            subprocess.run([repak, 'get', pak, 'Astro/Content/' + a + e], check=True, stdout=f)
    return Asset(src + a)


def put(x, a):
    os.makedirs(os.path.dirname(dst + 'Astro/Content/' + a), exist_ok=True)
    x.write(dst + 'Astro/Content/' + a)


ARCH, SMALL = 'Platform_Arch_t2x3_t1x3_p2', 'Platform_Arch_t1x6'
HOLO = 'MI_Sensor_Holofield_Platform_Arch'

# Actor
x = get('Slots/Pads/' + ARCH)
item = next(i for i, v in enumerate(x.imports)
            if x.name(v[5]) == ARCH + '_C' and x.import_name(v[4]) == '/Game/Items/ItemTypes/Components/' + ARCH)
x.rename({
    '/Game/Slots/Pads/' + ARCH: MOD + 'PortalArch',
    '/Game/Items/ItemTypes/Components/' + ARCH: MOD + 'PortalArch_IT',
    '/Game/Materials/modules/' + HOLO: MOD + 'MI_PortalArch',
    HOLO: 'MI_PortalArch', ARCH + '_C': 'PortalArch_C', 'Default__' + ARCH + '_C': 'Default__PortalArch_C',
})
x.imports[item][5] = x.add_name('PortalArch_IT_C')


# Panel de control como componente del objeto, igual que en las máquinas del juego: así nace con
# dueño (suelto, el juego lee un puntero nulo) y se guarda y se carga con el arco.
def tag(name, kind, raw, extra=b''):
    return struct.pack('<iiiiii', x.add_name(name), 0, x.add_name(kind), 0, len(raw), 0) + extra + b'\0' + raw


def vec(name, struct_name, v):
    return tag(name, 'StructProperty', struct.pack('<3f', *v), struct.pack('<ii', x.add_name(struct_name), 0) + bytes(16))


scene, node, scs = (x.export(n) for n in ('Tether Center 2_GEN_VARIABLE', 'SCS_Node_3', 'SimpleConstructionScript_0'))
engine = x.imports[-x.exports[scene][0] - 1][4]
comp = x.add_import('/Script/CoreUObject', 'Class', engine, 'ChildActorComponent')
cdo = x.add_import('/Script/Engine', 'ChildActorComponent', engine, 'Default__ChildActorComponent')
pkg = x.add_import('/Script/CoreUObject', 'Package', 0, '/Game/ControlPanels/GenericSelector/GenericSelectorControlPanel')
panel = x.add_import('/Script/Engine', 'BlueprintGeneratedClass', pkg, 'GenericSelectorControlPanel_C')
end = x.data[scene][x.props(scene)[1]:]
template = x.add_export_like(scene, 'ControlPanel_GEN_VARIABLE', 0,
    tag('ChildActorClass', 'ObjectProperty', struct.pack('<i', panel))
    + vec('RelativeLocation', 'Vector', PANEL_AT) + vec('RelativeRotation', 'Rotator', (0, -90, 0)) + end,
    {x.exports[scene][0]: comp, x.exports[scene][2]: cdo}, skip=(node,))
# La clase del panel tiene que existir antes de leer el componente.
e = x.exports[template - 1]
x.preload.insert(e[16] + e[17], panel)
e[18] += 1
new = x.add_export_like(node, 'SCS_Node', 13, x.data[node], {scene + 1: template, x.exports[scene][0]: comp})
x.set_value(new - 1, 'ComponentClass', struct.pack('<i', comp))
x.set_value(new - 1, 'ComponentTemplate', struct.pack('<i', template))
x.set_value(new - 1, 'VariableGuid', b'PortalArchPanel1')
x.set_value(new - 1, 'InternalVariableName', struct.pack('<ii', x.add_name('ControlPanel'), 0))
for k in ('RootNodes', 'AllNodes'):
    x.append_ref(scs, k, node + 1, new)
put(x, 'Mods/PortalArch/PortalArch')

# Ficha: parte del arco pequeño, que es una entrada propia del catálogo
x = get('Items/ItemTypes/Components/' + SMALL + '_IT')
x.rename({
    '/Game/Items/ItemTypes/Components/' + SMALL + '_IT': MOD + 'PortalArch_IT',
    SMALL + '_IT_C': 'PortalArch_IT_C', 'Default__' + SMALL + '_IT_C': 'Default__PortalArch_IT_C',
    '/Game/Slots/Pads/' + SMALL: MOD + 'PortalArch',
    SMALL + '_C': 'PortalArch_C', 'Default__' + SMALL + '_C': 'Default__PortalArch_C',
    '/Game/Items/ItemTypes/Intermediates/Zinc': '/Game/Items/ItemTypes/Intermediates/Tungsten',
    'Zinc_C': 'Tungsten_C', 'Default__Zinc_C': 'Default__Tungsten_C',
    '/Game/TestContent/Content/Catalog_Icon_Platform_Arch_T1x6_P2': '/Game/TestContent/Content/Catalog_Icon_' + ARCH,
    'Catalog_Icon_Platform_Arch_T1x6_P2': 'Catalog_Icon_' + ARCH,
})
cdo, cat = x.export('Default__PortalArch_IT_C'), x.export('ItemCatalogData_0')
for k, v in (('Name', NAME), ('TooltipSubtitle', KIND), ('Description', INFO)):
    x.set_value(cdo, k, text(v))


def recipe(prop, count):
    """Deja solo el primer ingrediente (ya convertido en tungsteno)."""
    v = x.value(cdo, prop)
    # etiqueta del array Ingredients: nombre, tipo, tamaño, índice, tipo interior, guid
    size_at, val = 16, 16 + 8 + 8 + 1
    n = struct.unpack_from('<i', v, val)[0]
    inner = val + 4 + 16  # etiqueta interior: nombre, tipo
    isize = struct.unpack_from('<i', v, inner)[0]
    head = inner + 8 + 8 + 16 + 1
    assert n == 2 and isize % 2 == 0
    one = v[head:head + isize // 2]
    assert one[:8] == v[head + isize // 2:head + isize // 2 + 8]
    # ... ItemType (ref) y Count (float) seguidos de None
    fl = len(one) - 8 - 4
    assert struct.unpack_from('<f', one, fl)[0] == 1.0
    one = one[:fl] + struct.pack('<f', count) + one[fl + 4:]
    end = v[head + isize:]
    size = struct.unpack_from('<i', v, size_at)[0] - isize // 2
    x.set_value(cdo, prop, v[:size_at] + struct.pack('<i', size) + v[size_at + 4:val] + struct.pack('<i', 1)
                + v[val + 4:inner] + struct.pack('<i', isize // 2) + v[inner + 4:head] + one + end)


recipe('ConstructionRecipe', TUNGSTEN)
x.set_value(cat, 'UnlockCost', struct.pack('<i', BYTES))
x.set_value(cat, 'CategorySequenceNumber', struct.pack('<i', 9))
put(x, 'Mods/PortalArch/PortalArch_IT')

# Material del campo
x = get('Materials/modules/' + HOLO)
x.rename({'/Game/Materials/modules/' + HOLO: MOD + 'MI_PortalArch', HOLO: 'MI_PortalArch'})
for old, new in (((0.012983, 0.212231, 1.0, 1.0), BASE), ((0.438176, 0.899949, 1.0, 1.0), EDGE)):
    d = x.data[0]
    hit = [i for i in range(len(d) - 15) if all(abs(p - q) < 1e-5 for p, q in zip(struct.unpack_from('<4f', d, i), old))]
    assert hit, 'color no encontrado'
    for i in hit:
        d = d[:i] + struct.pack('<4f', *new) + d[i + 16:]
    x.data[0] = d
put(x, 'Mods/PortalArch/MI_PortalArch')


# Listas: el portal va justo detrás del arco original
def extend(a, prop, package, cls, new_package, new_cls, export=None):
    x = get(a)
    like = x.find_import(cls, package)
    new = x.add_import_like(like, new_package, new_cls)
    if export:
        i = x.export(export)
    else:
        i = next(i for i in range(len(x.exports)) if any(p[0].lower() == prop.lower() for p in x.props(i)[0]))
        prop = next(p[0] for p in x.props(i)[0] if p[0].lower() == prop.lower())
    x.append_ref(i, prop, like, new)
    put(x, a)


IT = ('/Game/Items/ItemTypes/Components/' + ARCH, ARCH + '_C', MOD + 'PortalArch_IT', 'PortalArch_IT_C')
for a in ('Items/ItemTypes/MasterItemList', 'Items/ItemTypes/BaseGameInitialKnownItemList',
          'U32_Expansion/Items/GW_InitialKnownItemList', 'Items/ItemLists/T3PrinterItemList_CreativeMode'):
    extend(a, 'ItemTypes', *IT)
extend('Components_Large/Printer_Breadboards_T3', 'Blueprints', '/Game/Slots/Pads/' + ARCH, ARCH + '_C',
       MOD + 'PortalArch', 'PortalArch_C', export='Printer_GEN_VARIABLE')

subprocess.run([repak, 'pack', '-q', '--version', 'V11', dst, tmp + '/o.pak'], check=True)
shutil.move(tmp + '/o.pak', out)
if '--keep' in sys.argv:
    print(dst)
else:
    shutil.rmtree(tmp)
print('creado', out)
