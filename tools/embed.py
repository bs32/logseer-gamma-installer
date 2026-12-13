from pathlib import Path
import sys

source, target = map(Path, sys.argv[1:3])
data = source.read_bytes()
assert data.startswith(b'\xef\xbb\xbf'), 'PowerShell 5.1 requires UTF-8 BOM'
music = Path(sys.argv[3]).read_bytes() if len(sys.argv) > 3 else b''
if len(sys.argv) > 3 and not music:
    raise ValueError('Music file is empty')
if len(music) > 100 * 1024 * 1024:
    raise ValueError('Music exceeds 100 MiB')
target.parent.mkdir(parents=True, exist_ok=True)
with target.open('w', encoding='ascii', newline='\n') as f:
    def emit(name, blob):
        f.write('static const unsigned char ' + name + '[] = {\n')
        for i in range(0, len(blob), 16):
            f.write('    ' + ','.join('0x%02x' % x for x in blob[i:i+16]) + ',\n')
        f.write('};\n')
    emit('payload', data)
    emit('music_payload', music or b'\0')
    f.write('#define MUSIC_SIZE ' + str(len(music)) + 'u\n')
