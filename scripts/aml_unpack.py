"""Parse an Amlogic aml_upgrade_package.img, list items, extract chosen ones
(desparsing Android sparse images to raw ext4)."""
import struct, sys, os

def read_items(f):
    hdr = f.read(64)
    crc, ver, magic, img_sz, align, num = struct.unpack('<IIIQII', hdr[:28])
    if magic != 0x27b51956:
        sys.exit('bad magic %x' % magic)
    strlen = 256 if ver == 2 else 32
    fmt = '<IIQQQ%ds%dsIHH24s' % (strlen, strlen)
    size = struct.calcsize(fmt)
    items = []
    for _ in range(num):
        t = struct.unpack(fmt, f.read(size))
        items.append(dict(ftype=t[1], off=t[3], size=t[4],
                          main=t[5].split(b'\0')[0].decode(), sub=t[6].split(b'\0')[0].decode()))
    return ver, items

def desparse(f, off, out):
    f.seek(off)
    h = f.read(28)
    magic, maj, mnr, fhs, chs, blk, tblk, tchunk, _ = struct.unpack('<IHHHHIIII', h)
    assert magic == 0xed26ff3a
    f.seek(off + fhs)
    with open(out, 'wb') as o:
        for _ in range(tchunk):
            ct, _, csz, tsz = struct.unpack('<HHII', f.read(12))
            f.seek(chs - 12, 1)
            n = csz * blk
            if ct == 0xCAC1:
                rem = n
                while rem:
                    b = f.read(min(rem, 1 << 24)); o.write(b); rem -= len(b)
            elif ct == 0xCAC2:
                fill = f.read(4) * (blk // 4)
                for _ in range(csz): o.write(fill)
            elif ct == 0xCAC3:
                o.seek(n, 1)
            elif ct == 0xCAC4:
                f.read(4)
        o.truncate(tblk * blk)

def raw_copy(f, off, size, out):
    f.seek(off)
    with open(out, 'wb') as o:
        rem = size
        while rem:
            b = f.read(min(rem, 1 << 24)); o.write(b); rem -= len(b)

if __name__ == '__main__':
    img, outdir, wanted = sys.argv[1], sys.argv[2], sys.argv[3:]
    with open(img, 'rb') as f:
        ver, items = read_items(f)
        print('version', ver)
        for it in items:
            print('%-12s %-10s type=%#x size=%d' % (it['main'], it['sub'], it['ftype'], it['size']))
        for it in items:
            if it['sub'] in wanted and it['main'] == 'PARTITION':
                out = os.path.join(outdir, it['sub'] + '.ext4')
                f.seek(it['off'])
                if struct.unpack('<I', f.read(4))[0] == 0xed26ff3a:
                    desparse(f, it['off'], out)
                else:
                    raw_copy(f, it['off'], it['size'], out)
                print('extracted', out)
