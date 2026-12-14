#!/usr/bin/env python3
"""
select_annot.py - Chọn 40 ảnh thật (20/máy) để đánh dấu tay 4 góc tờ giấy, phân tầng theo điều kiện,
ưu tiên ảnh nghiêng và ảnh có bóng. Chọn ngẫu nhiên có hạt giống cố định -> lặp lại được.
Ảnh được đọc bằng OpenCV (đã áp xoay EXIF, giống real_diag.py) rồi ghi lại không EXIF, để toạ độ bấm trong
trình duyệt trùng đúng toạ độ mà các script đánh giá dùng.

  python pp_study/tools/select_annot.py \
      --set ip14pm real_photos2 results_real/diag.csv \
      --set x12sp  real_photos3 results_x12sp_v1/diag.csv \
      --out annot
"""
import argparse
import csv
import os
import random

import cv2

QUOTA = {"nghieng": 6, "bong": 5, "nen_roi": 4, "den_ban": 3, "sang": 2}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--set", nargs=3, action="append", metavar=("CODE", "PHOTOS", "DIAG"), required=True)
    ap.add_argument("--out", default="annot")
    ap.add_argument("--seed", type=int, default=2026)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    rng = random.Random(a.seed)
    chosen = []
    for code, photos, diag in a.set:
        rows = [r for r in csv.DictReader(open(diag, encoding="utf-8")) if r.get("oracle_quad")]
        used_pages = set()
        for cond, k in QUOTA.items():
            pool = sorted((r for r in rows if r["cond"] == cond), key=lambda r: r["file"])
            rng.shuffle(pool)
            pool.sort(key=lambda r: r["page"] in used_pages)          # ưu tiên trang chưa chọn (sort ổn định)
            for r in pool[:k]:
                used_pages.add(r["page"])
                chosen.append((code, photos, r["file"], cond))
    with open(os.path.join(a.out, "annot_list.csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["file", "phone", "cond"])
        for code, photos, f, cond in chosen:
            img = cv2.imread(os.path.join(photos, f))
            cv2.imwrite(os.path.join(a.out, f), img, [cv2.IMWRITE_JPEG_QUALITY, 92])
            w.writerow([f, code, cond])
            print("chọn", f)
    print(f"Đã chép {len(chosen)} ảnh vào {a.out}/ . Mở annotate_corners.html bằng trình duyệt, chọn thư mục này.")


if __name__ == "__main__":
    main()
