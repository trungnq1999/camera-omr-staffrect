"""Đường cơ sở nắn ảnh học sâu bổ sung: DocTr (ACM MM 2021) và DocGeoNet (ECCV 2022).

Dùng mã chính thức của tác giả (fh2019ustc/DocTr, fh2019ustc/DocGeoNet) và trọng số đã công bố, không huấn luyện lại.
Đầu ra giống UVDoc trong bài: ảnh nắn được đưa về khổ A4 rộng 2480 px (raw), chuẩn hoá nền (norm) và nhị phân Sauvola (bin).

Ví dụ:
  .venv-smt/bin/python pp_study/baselines/learned_unwarp_batch.py --method doctr \
      --repo /mnt/g/tools/DocTr --photos real_photos2 --out doctr_ip14pm
Chạy lại được: ảnh đã có đầu ra sẽ được bỏ qua.
"""
import argparse, csv, os, sys, time
from pathlib import Path

import cv2
import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
from PIL import Image, ImageOps

A4_W, A4_H = 2480, 3508
WORK_LONG = 4000  # cạnh dài tối đa khi nắn: đầu ra chỉ cần A4 2480 px, ảnh gốc tới 110 MP làm tràn bộ nhớ
Image.MAX_IMAGE_PIXELS = None
EXT = {".jpg", ".jpeg", ".png", ".tif", ".tiff", ".bmp"}


# ------------------------------------------------------------------ models
def build(method, repo, device):
    if not device.startswith("cuda"):  # mã gốc gọi .cuda() cứng bên trong mô hình: cho phép chạy thử trên CPU
        torch.Tensor.cuda = lambda self, *a, **k: self
    sys.path.insert(0, str(repo))
    from seg import U2NETP  # noqa: E402  (mã của tác giả)
    if method == "doctr":
        from GeoTr import GeoTr
        rec, size, scale = GeoTr(num_attn_layers=6), 288, 286.8
        wrec, wseg = repo / "model_pretrained" / "geotr.pth", repo / "model_pretrained" / "seg.pth"
    elif method == "docgeonet":
        from model import DocGeoNet
        rec, size, scale = DocGeoNet(), 256, 255.0
        wrec, wseg = repo / "model_pretrained" / "DocGeoNet.pth", repo / "model_pretrained" / "preprocess.pth"
    else:
        raise SystemExit(f"phương pháp không hợp lệ: {method}")
    seg = U2NETP(3, 1)
    for m, w in ((rec, wrec), (seg, wseg)):
        if not w.exists():
            raise SystemExit(f"THIẾU TRỌNG SỐ: {w}  (xem hướng dẫn tải trong README của {repo.name})")
        load(m, w)

    class Net(nn.Module):
        def __init__(self):
            super().__init__(); self.msk, self.rec = seg, rec

        def forward(self, x):
            msk = (self.msk(x)[0] > 0.5).float()
            bm = self.rec(msk * x)
            if isinstance(bm, (tuple, list)):  # DocGeoNet trả về (..., ..., bm)
                bm = bm[-1]
            return (2 * (bm / scale) - 1) * 0.99

    return Net().to(device).eval(), size


def load(model, path):
    """Nạp state_dict, tự bỏ tiền tố (module., msk., ...) như mã gốc; dừng nếu khớp dưới 95% khoá."""
    sd = torch.load(path, map_location="cpu")
    if isinstance(sd, dict) and "state_dict" in sd:
        sd = sd["state_dict"]
    want = model.state_dict()
    best = {}
    for pre in ("", "module.", "model.", "msk.", "module.msk.", "DocTr.", "module.DocTr.", "GeoTr.", "module.GeoTr.", "net."):
        cand = {k[len(pre):]: v for k, v in sd.items() if k.startswith(pre) and k[len(pre):] in want}
        if len(cand) > len(best):
            best = cand
    if len(best) < 0.95 * len(want):
        raise SystemExit(f"{path}: chỉ khớp {len(best)}/{len(want)} tham số: DỪNG")
    want.update(best); model.load_state_dict(want)
    print(f"{path.name}: nạp {len(best)}/{len(want)} tham số", flush=True)


# ------------------------------------------------------------------ post-processing (như mô tả trong bài)
def normalize(gray):
    k = max(15, (min(gray.shape) // 40) | 1)
    bg = cv2.morphologyEx(gray, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k)))
    bg = cv2.GaussianBlur(bg, (0, 0), k / 2)
    return np.clip(gray.astype(np.float32) / np.maximum(bg, 1) * 255, 0, 255).astype(np.uint8)


def sauvola(gray):
    from skimage.filters import threshold_sauvola
    t = threshold_sauvola(gray, window_size=51, k=0.2)
    return ((gray > t) * 255).astype(np.uint8)


# ------------------------------------------------------------------ main
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--method", required=True, choices=["doctr", "docgeonet"])
    ap.add_argument("--repo", required=True, type=Path)
    ap.add_argument("--photos", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--device", default="cuda" if torch.cuda.is_available() else "cpu")
    a = ap.parse_args()

    files = sorted(p for p in a.photos.iterdir() if p.suffix.lower() in EXT)
    if not files:
        raise SystemExit(f"không có ảnh trong {a.photos}")
    for v in ("raw", "bin"):
        (a.out / v).mkdir(parents=True, exist_ok=True)
    todo = [p for p in files if not (a.out / "bin" / (p.stem + ".png")).exists()]
    print(f"{a.method}: {len(files)} ảnh, còn {len(todo)} ảnh chưa xử lý, thiết bị {a.device}", flush=True)
    if not todo:
        return
    net, size = build(a.method, a.repo.resolve(), a.device)
    log = a.out / "timing.csv"
    new = not log.exists()
    with open(log, "a", newline="") as fh:
        w = csv.writer(fh)
        if new:
            w.writerow(["file", "h", "w", "seconds", "device"])
        for i, p in enumerate(todo, 1):
            img = ImageOps.exif_transpose(Image.open(p)).convert("RGB")  # hướng như điện thoại lưu (kể cả cờ EXIF)
            sc = WORK_LONG / max(img.size)
            if sc < 1:
                img = img.resize((round(img.width * sc), round(img.height * sc)), Image.LANCZOS)
            im = np.asarray(img, dtype=np.float32) / 255.0
            del img
            h, wd = im.shape[:2]
            t0 = time.time()
            x = torch.from_numpy(cv2.resize(im, (size, size)).transpose(2, 0, 1)).unsqueeze(0).to(a.device)
            with torch.no_grad():
                bm = net(x)[0].float().cpu().numpy()
            if a.device.startswith("cuda"):
                torch.cuda.synchronize()
            b0 = cv2.blur(cv2.resize(bm[0], (wd, h)), (3, 3))
            b1 = cv2.blur(cv2.resize(bm[1], (wd, h)), (3, 3))
            grid = torch.from_numpy(np.stack([b0, b1], axis=2)).unsqueeze(0)
            out = F.grid_sample(torch.from_numpy(im).permute(2, 0, 1).unsqueeze(0), grid, align_corners=True)
            rgb = (out[0].permute(1, 2, 0).numpy() * 255).clip(0, 255).astype(np.uint8)
            dt = time.time() - t0
            rgb = cv2.resize(rgb, (A4_W, A4_H), interpolation=cv2.INTER_AREA)
            gray = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
            cv2.imwrite(str(a.out / "raw" / (p.stem + ".png")), cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR))
            cv2.imwrite(str(a.out / "bin" / (p.stem + ".png")), sauvola(normalize(gray)))  # không lưu ảnh norm (không dùng) để tiết kiệm ổ
            w.writerow([p.name, h, wd, round(dt, 3), a.device]); fh.flush()
            if i % 20 == 0 or i == len(todo):
                print(f"  {i}/{len(todo)}  {dt:.2f} s/ảnh", flush=True)


if __name__ == "__main__":
    main()
