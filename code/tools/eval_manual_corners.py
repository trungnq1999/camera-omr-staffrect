#!/usr/bin/env python3
"""
eval_manual_corners.py - Kiểm chứng thước đo hình học bằng 4 góc giấy đánh dấu TAY (annotate_corners.html).

 (1) Oracle có đúng không: sai lệch góc giữa 4 góc tay và 4 góc tờ giấy suy từ so khớp ORB (make_oracle.paper_quad),
     chia đường chéo trang; và thứ tự góc (hướng trang) có khớp không.
 (2) Kết luận hình học có đổi không: tính lại geo_err / geo_ok / orient_ok của từng báo cáo v2 (report_v2.csv)
     bằng góc tay thay cho góc oracle, rồi so hai cách chấm.

  python pp_study/tools/eval_manual_corners.py --manual annot/corners_manual.csv \
     --diag ip14pm results_real/diag.csv --diag x12sp results_x12sp_v1/diag.csv \
     --report v2.1 ip14pm v21_ip14pm/report_v2.csv 2000 --report v2.2 ip14pm v22_ip14pm/report_v2.csv 2000 \
     --report v2.1 x12sp  v21_x12sp/report_v2.csv 0    --report v2.2 x12sp  v22_x12sp/report_v2.csv 0 \
     --out annot/manual_eval
"""
import argparse
import csv
import json
import os
import sys

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_oracle import P, print_box, paper_quad  # noqa: E402
from eval_v2_geometry import sim_fit  # noqa: E402


def corner_err(a, b):
    """sai số trung bình theo góc tương ứng (giữ thứ tự) và theo góc gần nhất (bỏ thứ tự), / đường chéo."""
    d = np.linalg.norm(a[0] - a[2])
    ordered = np.mean(np.linalg.norm(a - b, axis=1)) / d
    nearest = np.mean([np.min(np.linalg.norm(b - p, axis=1)) for p in a]) / d
    return float(ordered), float(nearest)


def geo(q_paper, Hs):
    q = cv2.perspectiveTransform(q_paper.reshape(-1, 1, 2), Hs).reshape(4, 2)
    e, rot = sim_fit(q)
    return e, rot


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--manual", required=True)
    ap.add_argument("--diag", nargs=2, action="append", metavar=("CODE", "DIAG"), required=True)
    ap.add_argument("--report", nargs=4, action="append", metavar=("VER", "CODE", "CSV", "INPUT_LONG"), default=[])
    ap.add_argument("--out", default="manual_eval")
    a = ap.parse_args()

    man = {r["file"]: r for r in csv.DictReader(open(a.manual, encoding="utf-8"))}
    diag, box = {}, {}
    for code, p in a.diag:
        rows = list(csv.DictReader(open(p, encoding="utf-8")))
        box[code] = print_box(rows)
        for r in rows:
            diag[r["file"]] = r

    # (1) oracle so với góc tay
    rows1 = []
    for f, m in sorted(man.items()):
        d = diag.get(f)
        if d is None or not d.get("oracle_quad"):
            print("bỏ qua (không có oracle):", f)
            continue
        code = f.rsplit("_", 1)[1][:-4]
        mq = np.array([[float(m[f"x{k}"]), float(m[f"y{k}"])] for k in range(1, 5)])
        oq = paper_quad(P(d["oracle_quad"]), box[code]).astype(np.float64)
        e_ord, e_near = corner_err(mq, oq)
        rows1.append(dict(file=f, phone=code, cond=d["cond"], hard=m.get("hard", "0"),
                          err_ordered=round(e_ord, 4), err_nearest=round(e_near, 4),
                          order_ok=int(e_ord < 0.1)))
    # (2) chấm lại các báo cáo v2
    rows2 = []
    for ver, code, rep, il in a.report:
        il = int(il)
        for r in csv.DictReader(open(rep, encoding="utf-8")):
            f = r["file"]
            if f not in man or not r["H"] or f not in diag or not diag[f].get("oracle_quad"):
                continue
            d, m = diag[f], man[f]
            s = il / max(float(d["W"]), float(d["H"])) if il else 1.0
            Hs = np.array([float(v) for v in r["H"].split(";")]).reshape(3, 3)
            mq = np.array([[float(m[f"x{k}"]), float(m[f"y{k}"])] for k in range(1, 5)]) * s
            oq = paper_quad(P(d["oracle_quad"]), box[code]).astype(np.float64) * s
            em, rm = geo(mq, Hs)
            eo, ro = geo(oq, Hs)
            rows2.append(dict(version=ver, file=f, phone=code, cond=d["cond"],
                              geo_err_manual=round(em, 4), geo_err_oracle=round(eo, 4),
                              ok_manual=int(em < 0.02 and abs(rm) < 45), ok_oracle=int(eo < 0.02 and abs(ro) < 45),
                              orient_manual=int(abs(rm) < 45), orient_oracle=int(abs(ro) < 45)))

    os.makedirs(a.out, exist_ok=True)
    for name, rows in (("oracle_vs_manual.csv", rows1), ("geometry_manual_vs_oracle.csv", rows2)):
        if rows:
            with open(os.path.join(a.out, name), "w", newline="", encoding="utf-8") as fh:
                w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
                w.writeheader(); w.writerows(rows)
    summ = {}
    if rows1:
        e = np.array([r["err_ordered"] for r in rows1])
        summ["oracle_vs_manual"] = dict(n=len(rows1), median_err=float(np.median(e)), p90_err=float(np.percentile(e, 90)),
                                        max_err=float(e.max()), n_order_ok=int(sum(r["order_ok"] for r in rows1)),
                                        n_under_1pct=int((e < 0.01).sum()), n_under_2pct=int((e < 0.02).sum()))
    for ver in sorted({r["version"] for r in rows2}):
        for code in sorted({r["phone"] for r in rows2}):
            xs = [r for r in rows2 if r["version"] == ver and r["phone"] == code]
            if not xs:
                continue
            agree = sum(r["ok_manual"] == r["ok_oracle"] for r in xs)
            summ[f"{ver}_{code}"] = dict(n=len(xs), ok_manual=sum(r["ok_manual"] for r in xs),
                                         ok_oracle=sum(r["ok_oracle"] for r in xs), agree=agree,
                                         orient_agree=sum(r["orient_manual"] == r["orient_oracle"] for r in xs),
                                         median_abs_diff=float(np.median([abs(r["geo_err_manual"] - r["geo_err_oracle"]) for r in xs])))
    json.dump(summ, open(os.path.join(a.out, "summary.json"), "w"), indent=1, ensure_ascii=False)
    print(json.dumps(summ, indent=1, ensure_ascii=False))


if __name__ == "__main__":
    main()
