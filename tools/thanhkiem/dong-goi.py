#!/usr/bin/env python3
"""Đóng gói dữ liệu Thánh Kiếm Đại Lục.

Anh đặt file của mình vào thư mục nguồn, giữ đúng đường dẫn như trong danh sách,
đuôi file thì tuỳ (ảnh: png/jpg/webp, âm thanh: mp3/ogg/wav).
Ví dụ cần "Interface/GF_logo.tga" thì đặt "nguon/Interface/GF_logo.png".

Công cụ sẽ:
  - đổi ảnh sang định dạng game đọc (ozj / ozt / ozp / ozd), tối đa 1024 px
  - đổi âm thanh sang đúng đuôi game cần (cần ffmpeg nếu khác đuôi)
  - báo file nào còn thiếu
  - nén thành ThanhKiem.zip để game tải về

Cách chạy:
  python3 dong-goi.py --nguon /root/thanhkiem-data/nguon --ra /var/www/thanhkiem/data/ThanhKiem.zip
  python3 dong-goi.py --nguon ... --chi-kiem-tra      (chỉ liệt kê file thiếu)
"""
import argparse, io, json, os, shutil, subprocess, sys, tempfile, zipfile
from pathlib import Path

try:
    from PIL import Image
except ImportError:
    sys.exit("Thiếu Pillow. Chạy: apt install -y python3-pil")

HERE = Path(__file__).resolve().parent
IMG_IN = ('.png', '.jpg', '.jpeg', '.webp', '.bmp', '.tga')
AUD_IN = ('.mp3', '.ogg', '.wav')
# đuôi game hỏi -> đuôi file thật trên đĩa (theo TextureLoader)
DISK = {'.jpg': '.ozj', '.ozj': '.ozj', '.tga': '.ozt', '.ozt': '.ozt',
        '.png': '.ozp', '.ozp': '.ozp', '.ozd': '.ozd', '.dds': '.ozd'}
MAX = 1024


def index_nguon(root: Path):
    """map 'interface/gf_logo' -> Path (không phân biệt hoa thường, bỏ đuôi)."""
    idx = {}
    for p in root.rglob('*'):
        if p.is_file():
            key = str(p.relative_to(root).with_suffix('')).replace('\\', '/').lower()
            idx.setdefault(key, []).append(p)
    return idx


def fit(im):
    if im.width > MAX or im.height > MAX:
        im.thumbnail((MAX, MAX))
    return im


def to_ozj(src):
    im = fit(Image.open(src).convert('RGB'))
    b = io.BytesIO(); im.save(b, 'JPEG', quality=92); jpg = b.getvalue()
    head = bytearray(jpg[:24]); head[17] = 1  # ảnh xếp từ trên xuống
    return bytes(head) + jpg


def to_ozt(src):
    im = fit(Image.open(src).convert('RGBA'))
    w, h = im.size
    tga = bytearray(18)
    tga[2] = 2; tga[12:14] = w.to_bytes(2, 'little'); tga[14:16] = h.to_bytes(2, 'little')
    tga[16] = 32; tga[17] = 8
    px = im.transpose(Image.FLIP_TOP_BOTTOM).tobytes('raw', 'BGRA')
    return b'\0\0\0\0' + bytes(tga) + px


def to_ozp(src):
    im = fit(Image.open(src).convert('RGBA'))
    b = io.BytesIO(); im.save(b, 'PNG'); png = b.getvalue()
    return png[:4] + png


def to_ozd(src):
    im = fit(Image.open(src).convert('RGBA'))
    w, h = (max(4, (im.width + 3) // 4 * 4), max(4, (im.height + 3) // 4 * 4))
    if (w, h) != im.size:
        im = im.resize((w, h))
    with tempfile.NamedTemporaryFile(suffix='.dds') as t:
        im.save(t.name, pixel_format='DXT5')
        return Path(t.name).read_bytes()


CONV = {'.ozj': to_ozj, '.ozt': to_ozt, '.ozp': to_ozp, '.ozd': to_ozd}


def audio(src: Path, want: str, dst: Path):
    if src.suffix.lower() == want:
        shutil.copyfile(src, dst); return
    if not shutil.which('ffmpeg'):
        raise RuntimeError('cần ffmpeg để đổi ' + src.suffix + ' sang ' + want + ' (apt install -y ffmpeg)')
    args = ['ffmpeg', '-y', '-loglevel', 'error', '-i', str(src)]
    if want == '.wav':
        args += ['-ac', '1', '-ar', '22050', '-c:a', 'pcm_s16le']
    args.append(str(dst))
    subprocess.run(args, check=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--nguon', required=True, help='thư mục chứa file của anh')
    ap.add_argument('--ra', default='/var/www/thanhkiem/data/ThanhKiem.zip')
    ap.add_argument('--danh-sach', default=str(HERE / 'dot1.json'))
    ap.add_argument('--chi-kiem-tra', action='store_true')
    a = ap.parse_args()

    need = json.load(open(a.danh_sach, encoding='utf-8'))
    idx = index_nguon(Path(a.nguon))
    work = Path(tempfile.mkdtemp())
    ok, thieu, loi = 0, [], []

    for req in need:
        key = req.rsplit('.', 1)[0].lower()
        ext = '.' + req.rsplit('.', 1)[1].lower()
        cands = idx.get(key, [])
        if ext in DISK:
            src = next((p for p in cands if p.suffix.lower() in IMG_IN), None)
        else:
            src = next((p for p in cands if p.suffix.lower() in AUD_IN), None)
        if not src:
            thieu.append(req); continue
        if a.chi_kiem_tra:
            ok += 1; continue
        try:
            if ext in DISK:
                d = DISK[ext]
                dst = work / (req.rsplit('.', 1)[0] + d)
                dst.parent.mkdir(parents=True, exist_ok=True)
                dst.write_bytes(CONV[d](src))
            else:
                dst = work / req
                dst.parent.mkdir(parents=True, exist_ok=True)
                audio(src, ext, dst)
            ok += 1
        except Exception as e:
            loi.append(f'{req}: {e}')

    print(f'Có {ok}/{len(need)} file, thiếu {len(thieu)}, lỗi {len(loi)}.')
    if thieu:
        Path('thieu.txt').write_text('\n'.join(thieu), encoding='utf-8')
        print('Danh sách file thiếu ghi trong thieu.txt (10 file đầu):')
        for t in thieu[:10]: print('  -', t)
    for e in loi: print('  LỖI', e)
    if a.chi_kiem_tra or ok == 0:
        shutil.rmtree(work); return

    out = Path(a.ra); out.parent.mkdir(parents=True, exist_ok=True)
    tmp = out.with_suffix('.tmp')
    with zipfile.ZipFile(tmp, 'w', zipfile.ZIP_DEFLATED) as z:
        for p in sorted(work.rglob('*')):
            if p.is_file():
                z.write(p, str(p.relative_to(work)).replace('\\', '/'))
    tmp.replace(out)
    shutil.rmtree(work)
    print(f'Đã đóng gói: {out} ({out.stat().st_size/1048576:.1f} MB)')


if __name__ == '__main__':
    main()
