"""Tách file PDF của trình quét Samsung thành ảnh JPG, MỖI ẢNH QUÉT MỘT FILE (một trang PDF có thể chứa 2 ảnh quét).
Lấy nguyên ảnh nhúng trong PDF (không nén lại), theo vị trí trên trang: trên xuống dưới, trái sang phải.
Ảnh được xoay theo cách nó hiển thị trên trang PDF (giữ hướng 'như máy lưu').
  python sn20_pdf2jpg.py "SS_N20_5G/6. Scan_SamsungNote"
"""
import glob, io, math, os, sys
import pymupdf
from PIL import Image

d = sys.argv[1]
out = os.path.join(d, "jpg"); os.makedirs(out, exist_ok=True)
for f in glob.glob(os.path.join(out, "*.jpg")):
    os.remove(f)                                        # xoá kết quả lần tách trước
n = 0
for pdf in sorted(glob.glob(os.path.join(d, "*.pdf"))):
    doc = pymupdf.open(pdf)
    print(pdf, doc.page_count, "trang PDF")
    for i, page in enumerate(doc, 1):
        found = []
        for it in page.get_image_info(xrefs=True):
            if not it.get("xref"):
                continue
            info = doc.extract_image(it["xref"])
            if max(info["width"], info["height"]) < 1000:      # bỏ logo, ảnh nhỏ
                continue
            bb = pymupdf.Rect(it["bbox"])
            if bb.get_area() >= 0.9 * page.rect.get_area():   # ảnh nền phủ cả trang (bản vẽ lại cả trang ghi chú), không phải ảnh quét
                print(f"  trang {i}: bỏ ảnh nền {info['width']}x{info['height']} phủ cả trang")
                continue
            a_, b_, c_, d_ = it["transform"][:4]
            # góc xoay của ảnh khi đặt lên trang (bội số 90), cộng cờ xoay của trang PDF
            ang = (round(math.degrees(math.atan2(b_, a_)) / 90) * 90 + page.rotation) % 360
            flip = (a_ * d_ - b_ * c_) < 0                   # PDF lật trục y: ma trận bình thường có định thức dương
            r = pymupdf.Rect(it["bbox"]) * page.rotation_matrix
            found.append((round(r.y0 / 50), r.x0, info, ang, flip))
        found.sort(key=lambda t: (t[0], t[1]))
        if not found:
            print(f"  trang {i}: không có ảnh nhúng lớn, vẽ lại 300 dpi (CẦN XEM LẠI)")
            name = os.path.join(out, f"scan_p{i:03d}_1.jpg"); page.get_pixmap(dpi=300).save(name); n += 1
            continue
        for k, (_, _, info, ang, flip) in enumerate(found, 1):
            im = Image.open(io.BytesIO(info["image"])).convert("RGB")
            if ang:
                im = im.rotate(-ang, expand=True)
            name = os.path.join(out, f"scan_p{i:03d}_{k}.jpg")
            im.save(name, quality=95)
            print(f"  trang {i} ảnh {k}: {im.width}x{im.height}" + (f" xoay {ang}" if ang else "") + (" LẬT GƯƠNG?" if flip else ""))
            n += 1
print(f"Đã ghi {n} ảnh vào {out} (cần 32)")
