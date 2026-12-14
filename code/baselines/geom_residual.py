"""Đánh giá hình học THỐNG NHẤT cho mọi phương pháp, kể cả phương pháp nắn phi tuyến (UVDoc, DocTr, DocGeoNet).

Mỗi ảnh đầu ra O được đăng ký với ảnh render đúng của trang R (SIFT + RANSAC, homography H: R -> O).
Một ảnh nắn hoàn hảo chỉ khác R bởi phép đồng dạng (tỉ lệ, xoay, tịnh tiến), nên ta đo:
  orient_ok   : góc xoay của phép đồng dạng gần nhất là 0° (trang xuôi)
  resid       : sai lệch lớn nhất của 4 góc trang giữa H và phép đồng dạng gần nhất, chia đường chéo trang (phối cảnh còn sót)
  reproj      : trung vị sai số chiếu lại của các điểm khớp dưới H, chia đường chéo trang (biến dạng phi tuyến còn sót)
  coverage    : tỉ lệ diện tích trang nằm trong ảnh đầu ra
  registered  : đăng ký được (>= MIN_INL điểm khớp)

  .venv/bin/python pp_study/baselines/geom_residual.py --outputs v22_ip14pm/raw --renders renders --out geo_v22_ip14pm.csv
Tên ảnh đầu ra: <trang>__<điều kiện>_<máy>.<đuôi>; ảnh render: <trang>.png
"""
import argparse, csv
from pathlib import Path

import cv2
import numpy as np

EXT = {".jpg", ".jpeg", ".png", ".tif", ".tiff"}
LONG = 1600
MIN_INL = 30


def prep(path):
    g = cv2.imread(str(path), cv2.IMREAD_GRAYSCALE)
    s = LONG / max(g.shape)
    return cv2.resize(g, None, fx=s, fy=s, interpolation=cv2.INTER_AREA), s


def similarity(src, dst):
    """Umeyama 2D: dst ~ s R src + t."""
    ms, md = src.mean(0), dst.mean(0)
    a, b = src - ms, dst - md
    U, S, Vt = np.linalg.svd(b.T @ a / len(src))
    D = np.diag([1, np.sign(np.linalg.det(U @ Vt))])
    R = U @ D @ Vt
    s = np.trace(np.diag(S) @ D) / (a ** 2).sum(1).mean()
    return s, R, md - s * R @ ms


class Reg:
    def __init__(self):
        self.sift = cv2.SIFT_create(nfeatures=8000)
        self.mt = cv2.BFMatcher(cv2.NORM_L2)
        self.cache = {}

    def feats(self, key, path):
        if key not in self.cache:
            g, s = prep(path)
            k, d = self.sift.detectAndCompute(g, None)
            self.cache[key] = (np.float32([p.pt for p in k]) / s, d, g.shape, s)
        return self.cache[key]

    def run(self, out_path, render_path):
        kr, dr, shr, sr = self.feats(("R", str(render_path)), render_path)
        go = cv2.imread(str(out_path), cv2.IMREAD_GRAYSCALE)
        H0, W0 = go.shape
        g, so = prep(out_path)
        k, d = self.sift.detectAndCompute(g, None)
        res = dict(registered=0, inliers=0, orient_ok="", angle="", resid="", reproj="", coverage="")
        if d is None or len(k) < MIN_INL:
            return res
        ko = np.float32([p.pt for p in k]) / so
        m = [a for a, b in (x for x in self.mt.knnMatch(dr, d, k=2) if len(x) == 2) if a.distance < 0.8 * b.distance]
        if len(m) < MIN_INL:
            return res
        src = kr[[x.queryIdx for x in m]]; dst = ko[[x.trainIdx for x in m]]
        H, inl = cv2.findHomography(src, dst, cv2.USAC_MAGSAC, 4.0 / so, maxIters=20000, confidence=0.999)
        if H is None or inl.sum() < MIN_INL:
            return res
        inl = inl.ravel().astype(bool)
        Hr, Wr = shr[0] / sr, shr[1] / sr
        C = np.float64([[0, 0], [Wr, 0], [Wr, Hr], [0, Hr]])
        Q = cv2.perspectiveTransform(C[None], H)[0]
        s, R, t = similarity(C, Q)
        diag = s * np.hypot(Wr, Hr)
        ang = np.degrees(np.arctan2(R[1, 0], R[0, 0]))
        Sfit = (s * (R @ C.T)).T + t
        proj = cv2.perspectiveTransform(src[inl][None].astype(np.float64), H)[0]
        rep = np.linalg.norm(proj - dst[inl], axis=1)
        frame = np.float32([[0, 0], [W0, 0], [W0, H0], [0, H0]])
        inter, _ = cv2.intersectConvexConvex(np.float32(Q), frame)
        area = abs(cv2.contourArea(np.float32(Q)))
        res.update(registered=1, inliers=int(inl.sum()), angle=round(float(ang), 2),
                   orient_ok=int(abs(((ang + 180) % 360) - 180) < 45),
                   resid=round(float(np.linalg.norm(Sfit - Q, axis=1).max() / diag), 5),
                   reproj=round(float(np.median(rep) / diag), 5),
                   coverage=round(float(inter / area) if area > 0 else 0.0, 4))
        return res


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--outputs", required=True, type=Path)
    ap.add_argument("--renders", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    a = ap.parse_args()
    files = sorted(p for p in a.outputs.iterdir() if p.suffix.lower() in EXT)
    done = set()
    if a.out.exists():
        done = {r["file"] for r in csv.DictReader(open(a.out, encoding="utf-8"))}
    todo = [p for p in files if p.name not in done]
    print(f"{a.outputs}: {len(files)} ảnh, còn {len(todo)}", flush=True)
    reg = Reg()
    cols = ["file", "page", "registered", "inliers", "orient_ok", "angle", "resid", "reproj", "coverage"]
    new = not a.out.exists()
    with open(a.out, "a", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=cols)
        if new:
            w.writeheader()
        for i, p in enumerate(todo, 1):
            page = p.stem.split("__")[0]
            rp = a.renders / f"{page}.png"
            if not rp.exists():
                raise SystemExit(f"không có ảnh render {rp}: DỪNG")
            w.writerow(dict(file=p.name, page=page, **reg.run(p, rp))); fh.flush()
            if i % 40 == 0 or i == len(todo):
                print(f"  {i}/{len(todo)}", flush=True)


if __name__ == "__main__":
    main()
