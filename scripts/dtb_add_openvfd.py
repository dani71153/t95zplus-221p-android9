"""Agrega un nodo /openvfd a un DTB plano (FDT) sin herramientas externas.

    python dtb_add_openvfd.py dtb_original.bin dtb_openvfd.bin

El nodo es el mismo que trae el SlimBOX ATV 9.21 de T95Z Plus:

    openvfd {
        compatible = "open,vfd";
        dev_name   = "openvfd";
        status     = "okay";
    };

Los pines NO van en el DTB: se pasan como parametros al cargar openvfd.ko.
Solo genera un archivo. No escribe en ningun dispositivo.
"""
import struct, sys

BEGIN, END_NODE, PROP, NOP, END = 1, 2, 3, 4, 9
MAGIC = 0xD00DFEED


def pad4(b):
    return b + b'\0' * (-len(b) % 4)


def parse(d):
    h = list(struct.unpack('>10I', d[:40]))
    if h[0] != MAGIC:
        sys.exit('No es un FDT (magic %08x)' % h[0])
    return h


def node_names(struct_blk, strings):
    """Devuelve las rutas de los nodos de primer nivel."""
    names, depth, i = [], 0, 0
    while i < len(struct_blk):
        tok = struct.unpack('>I', struct_blk[i:i + 4])[0]; i += 4
        if tok == BEGIN:
            j = struct_blk.index(b'\0', i)
            name = struct_blk[i:j].decode(); i = (j + 4) & ~3
            depth += 1
            if depth == 2:
                names.append(name)
        elif tok == END_NODE:
            depth -= 1
        elif tok == PROP:
            ln, _ = struct.unpack('>II', struct_blk[i:i + 8]); i += 8 + ((ln + 3) & ~3)
        elif tok == NOP:
            pass
        elif tok == END:
            break
    return names


def main(src, dst):
    d = bytearray(open(src, 'rb').read())
    h = parse(d)
    total, off_struct, off_strings, off_rsv, ver = h[1], h[2], h[3], h[4], h[5]
    size_strings, size_struct = h[8], h[9]
    d = d[:total]  # descarta el relleno 0xFF de la particion
    struct_blk = bytes(d[off_struct:off_struct + size_struct])
    strings = bytearray(d[off_strings:off_strings + size_strings])

    if 'openvfd' in [n.split('@')[0] for n in node_names(struct_blk, strings)]:
        sys.exit('El DTB ya tiene un nodo openvfd. No se cambia nada.')

    def str_off(name):
        key = name.encode() + b'\0'
        k = strings.find(key)
        # debe ser el inicio de una cadena
        while k > 0 and strings[k - 1] != 0:
            k = strings.find(key, k + 1)
        if k < 0:
            k = len(strings); strings.extend(key)
        return k

    def prop(name, value):
        v = value.encode() + b'\0'
        return struct.pack('>III', PROP, len(v), str_off(name)) + pad4(v)

    node = (struct.pack('>I', BEGIN) + pad4(b'openvfd\0')
            + prop('compatible', 'open,vfd')
            + prop('dev_name', 'openvfd')
            + prop('status', 'okay')
            + struct.pack('>I', END_NODE))

    # El bloque termina en ... END_NODE(raiz) END. Insertar antes del END_NODE de la raiz.
    tail = struct.pack('>II', END_NODE, END)
    k = struct_blk.rfind(tail)
    if k < 0 or k + 8 != len(struct_blk.rstrip(b'\0')) and k + 8 != len(struct_blk):
        sys.exit('Estructura inesperada al final del bloque struct.')
    new_struct = struct_blk[:k] + node + struct_blk[k:]

    head = bytes(d[:off_struct])  # cabecera + mapa de memoria reservada
    new_off_strings = off_struct + len(new_struct)
    out = bytearray(head + new_struct + bytes(strings))
    h[1] = len(out)
    h[3] = new_off_strings
    h[8] = len(strings)
    h[9] = len(new_struct)
    out[:40] = struct.pack('>10I', *h)
    open(dst, 'wb').write(out)

    # Verificacion: volver a leer y comprobar el nodo
    chk = parse(out)
    names = node_names(bytes(out[chk[2]:chk[2] + chk[9]]), bytes(out[chk[3]:chk[3] + chk[8]]))
    assert 'openvfd' in names, 'el nodo no quedo en el arbol'
    print('OK: %s -> %s (%d -> %d bytes, %d nodos de primer nivel)' % (src, dst, total, len(out), len(names)))


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
