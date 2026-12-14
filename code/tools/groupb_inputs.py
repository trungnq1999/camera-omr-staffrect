#!/usr/bin/env python3
"""
groupb_inputs.py - Tạo ảnh đầu vào cho các thí nghiệm bổ sung (nhóm B, trả lời phản biện). Không sửa file đã khoá.

  flip    : xoay 180° mọi ảnh v2.2 (raw/norm/bin) -> chọn hướng theo độ tự tin của engine (so 0° và 180°)
  crop    : cắt ảnh gốc quanh vùng trang mà v2.2 tìm được (+ lề), xoay bội số 90° cho đứng thẳng -> đưa UVDoc
  keeprot : ảnh nắn bằng góc chuẩn (oracle_rect) nhưng GIỮ hướng sai như lúc chụp (chỉ ảnh bị sai hướng)
            -> thứ tự phân rã lỗi còn lại: sửa hình học trước, chưa sửa hướng

  python groupb_inputs.py flip    --src v22_x12sp --out v22flip_x12sp
  python groupb_inputs.py crop    --photos real_photos3 --report v22_x12sp/report_v2.csv --v22 v22_x12sp --out v22crop_x12sp
  python groupb_inputs.py keeprot --rect oracle_x12sp_rect --diag results_x12sp_v1/diag.csv --out oraclekeep_x12sp
"""
import argparse
import csv
import glob
import os
import sys

import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "rectify"))


def variants(img, out, name):
    from rectify_pages import normalize_light, sauvola  # bản đã khoá, chỉ dùng lại hàm
    for v in ("raw", "norm", "bin"):
        os.makedirs(os.path.join(out, v), exist_ok=True)
    cv2.imwrite(os.path.join(out, "raw", name), img, [cv2.IMWRITE_JPEG_QUALITY, 95])
    nl = normalize_light(img)
    cv2.imwrite(os.path.join(out, "norm", name), nl, [cv2.IMWRITE_JPEG_QUALITY, 95])
    cv2.imwrite(os.path.join(out, "bin", name[:-4] + ".png"), sauvola(nl))


def cmd_flip(a):
    n = 0
    for v in ("raw", "norm", "bin"):
        os.makedirs(os.path.join(a.out, v), exist_ok=True)
        for f in sorted(glob.glob(os.path.join(a.src, v, "*"))):
            if "scan_app" in f:
                continue
            img = cv2.imread(f, cv2.IMREAD_UNCHANGED)
            p = os.path.join(a.out, v, os.path.basename(f))
            cv2.imwrite(p, cv2.rotate(img, cv2.ROTATE_180), [cv2.IMWRITE_JPEG_QUALITY, 95] if p.endswith(".jpg") else [])
            n += 1
    print(f"flip: {n} ảnh -> {a.out}")


def cmd_crop(a):
    os.makedirs(a.out, exist_ok=True)
    log = []
    for r in csv.DictReader(open(a.report, encoding="utf-8")):
        f = r["file"]
        if "scan_app" in f:
            continue
        if not r["H"]:                                   # v2.2 không nắn được: dùng ảnh v2.2 (đã xoay hướng)
            img = cv2.imread(os.path.join(a.v22, "raw", f))
            cv2.imwrite(os.path.join(a.out, f), img, [cv2.IMWRITE_JPEG_QUALITY, 95])
            log.append((f, "fallback", 0))
            continue
        img = cv2.imread(os.path.join(a.photos, f))
        h0, w0 = img.shape[:2]
        H = np.array([float(v) for v in r["H"].split(";")]).reshape(3, 3)
        out = cv2.imread(os.path.join(a.v22, "raw", f), cv2.IMREAD_GRAYSCALE)
        W, Hh = out.shape[1], out.shape[0]
        Hi = np.linalg.inv(H)
        rect = np.float32([[0, 0], [W, 0], [W, Hh], [0, Hh], [W / 2, 0], [W / 2, Hh]]).reshape(-1, 1, 2)
        p = cv2.perspectiveTransform(rect, Hi).reshape(-1, 2)
        q = p[:4]
        bw, bh = np.ptp(q[:, 0]), np.ptp(q[:, 1])
        x0 = int(max(0, q[:, 0].min() - a.margin * bw)); x1 = int(min(w0, q[:, 0].max() + a.margin * bw))
        y0 = int(max(0, q[:, 1].min() - a.margin * bh)); y1 = int(min(h0, q[:, 1].max() + a.margin * bh))
        crop = img[y0:y1, x0:x1]
        d = p[5] - p[4]                                  # hướng đầu trang -> chân trang trong ảnh gốc
        ang = np.degrees(np.arctan2(-d[0], d[1])) % 360  # 0 = đứng thẳng (cùng quy ước real_diag.rotation)
        k = int(round(ang / 90)) % 4
        rot = {1: cv2.ROTATE_90_COUNTERCLOCKWISE, 2: cv2.ROTATE_180, 3: cv2.ROTATE_90_CLOCKWISE}
        if k:
            crop = cv2.rotate(crop, rot[k])
        cv2.imwrite(os.path.join(a.out, f), crop, [cv2.IMWRITE_JPEG_QUALITY, 95])
        log.append((f, "crop", k * 90))
    with open(os.path.join(a.out, "crop_log.csv"), "w", newline="") as fh:
        w = csv.writer(fh); w.writerow(["file", "how", "rot"]); w.writerows(log)
    print(f"crop: {len(log)} ảnh -> {a.out}")


def cmd_keeprot(a):
    back = {90: cv2.ROTATE_90_CLOCKWISE, 180: cv2.ROTATE_180, 270: cv2.ROTATE_90_COUNTERCLOCKWISE}
    n = 0
    for r in csv.DictReader(open(a.diag, encoding="utf-8")):
        if r["cond"] == "scan_app" or not r.get("oracle_quad"):
            continue
        rot = int(r["rot_class"])
        if rot == 0:
            continue                                     # ảnh đúng hướng: trùng oracle_rect, dùng lại kết quả cũ
        img = cv2.imread(os.path.join(a.rect, r["file"]))
        variants(cv2.rotate(img, back[rot]), a.out, r["file"])
        n += 1
    print(f"keeprot: {n} ảnh sai hướng -> {a.out}/raw|norm|bin")


def main():
    ap = argparse.ArgumentParser()
    sp = ap.add_subparsers(dest="cmd", required=True)
    p = sp.add_parser("flip"); p.add_argument("--src", required=True); p.add_argument("--out", required=True)
    p = sp.add_parser("crop"); p.add_argument("--photos", required=True); p.add_argument("--report", required=True)
    p.add_argument("--v22", required=True); p.add_argument("--out", required=True); p.add_argument("--margin", type=float, default=0.05)
    p = sp.add_parser("keeprot"); p.add_argument("--rect", required=True); p.add_argument("--diag", required=True)
    p.add_argument("--out", required=True)
    a = ap.parse_args()
    dict(flip=cmd_flip, crop=cmd_crop, keeprot=cmd_keeprot)[a.cmd](a)


if __name__ == "__main__":
    main()
