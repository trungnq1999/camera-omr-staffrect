"""Đường cơ sở quyết định xuôi/ngược trang, thay cho tín hiệu đầu khuông của StaffRect.

Áp dụng trên ảnh đầu ra của StaffRect (khuông đã nằm ngang); mỗi phương pháp quyết định có lật 180° hay không:
  * Tesseract OSD (nhận dạng ký tự theo 4 hướng, Unnikrishnan & Smith 2009)
  * docTR page-orientation classifier (MobileNetV3, học sâu, 4 lớp 0/90/180/270), trọng số công bố, không huấn luyện lại
Kết quả SER không cần chạy lại engine: ghép từ kết quả đã có của StaffRect và StaffRect lật 180° (v22flip).

  .venv-smt/bin/python pp_study/baselines/orient_baselines.py --images v22_ip14pm/raw --out orient_ip14pm.csv
Cần: apt install tesseract-ocr ; pip install pytesseract python-doctr
"""
import argparse, csv, time
from pathlib import Path

import cv2
import numpy as np

EXT = {".jpg", ".jpeg", ".png", ".tif", ".tiff"}


def osd(img):
    import pytesseract
    try:
        d = pytesseract.image_to_osd(img, config="--psm 0 --dpi 300 -c min_characters_to_try=5",
                                     output_type=pytesseract.Output.DICT)
        return int(d["rotate"]), float(d["orientation_conf"])
    except Exception as e:  # quá ít ký tự: Tesseract không quyết định được
        return None, str(e).splitlines()[0][:60] if str(e) else "error"


class DoctrOrient:
    def __init__(self):
        import torch
        from doctr.models import page_orientation_predictor
        self.torch = torch
        self.p = page_orientation_predictor(pretrained=True)
        self.classes = list(self.p.model.cfg["classes"])  # [0, -90, 180, 90]

    def __call__(self, rgb):
        t = self.torch
        with t.inference_mode():
            batches = self.p.pre_processor([rgb])
            par = next(self.p.model.parameters())
            logits = self.p.model(batches[0].to(par.device, par.dtype))
            pr = t.softmax(logits.float(), dim=1)[0].cpu().numpy()
        return {c: float(v) for c, v in zip(self.classes, pr)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--images", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--no-doctr", action="store_true")
    a = ap.parse_args()
    files = sorted(p for p in a.images.iterdir() if p.suffix.lower() in EXT)
    done = set()
    if a.out.exists():
        done = {r["file"] for r in csv.DictReader(open(a.out, encoding="utf-8"))}
    todo = [p for p in files if p.name not in done]
    print(f"{a.images}: {len(files)} ảnh, còn {len(todo)}", flush=True)
    if not todo:
        return
    dc = None if a.no_doctr else DoctrOrient()
    new = not a.out.exists()
    with open(a.out, "a", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        if new:
            w.writerow(["file", "osd_rotate", "osd_conf", "osd_flip", "osd_s",
                        "doctr_p0", "doctr_p90", "doctr_p180", "doctr_p270", "doctr_top", "doctr_flip", "doctr_s"])
        for i, p in enumerate(todo, 1):
            rgb = cv2.cvtColor(cv2.imread(str(p)), cv2.COLOR_BGR2RGB)  # độ phân giải đầy đủ (~300 dpi): OSD cần chữ đủ lớn
            t0 = time.time(); rot, conf = osd(rgb); t1 = time.time()
            row = [p.name, "" if rot is None else rot, conf, int(rot == 180), round(t1 - t0, 3)]
            if dc is not None:
                pr = dc(rgb); t2 = time.time()
                top = max(pr, key=pr.get)
                row += [round(pr[0], 4), round(pr[90], 4), round(pr[180], 4), round(pr[-90], 4), top,
                        int(pr[180] > pr[0]), round(t2 - t1, 3)]
            else:
                row += [""] * 7
            w.writerow(row); fh.flush()
            if i % 40 == 0 or i == len(todo):
                print(f"  {i}/{len(todo)}", flush=True)


if __name__ == "__main__":
    main()
