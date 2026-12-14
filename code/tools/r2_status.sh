#!/bin/bash
# Kiểm tra tiến độ r2_baselines.sh sau khi máy tắt đột ngột, và dọn file ghi dở (nếu có).
#   bash pp_study/tools/r2_status.sh          -> chỉ xem
#   bash pp_study/tools/r2_status.sh --clean  -> xem + xoá ảnh/dòng CSV bị ghi dở
cd /mnt/g/doan/minh || exit 1
CLEAN=$1
echo "== Tiến trình đang chạy (nếu có thì KHÔNG chạy lại):"
pgrep -af "r2_baselines|learned_unwarp|orient_baselines|geom_residual|run_pipeline" || echo "   (không có)"

echo; echo "== 1. Ảnh nắn DocTr / DocGeoNet (đủ là 192):"
for m in doctr docgeonet; do for C in ip14pm x12sp sn20; do for s in "" rot; do
  d=${m}${s}_$C
  printf "   %-20s raw=%-4s bin=%-4s\n" $d "$(ls $d/raw 2>/dev/null | wc -l)" "$(ls $d/bin 2>/dev/null | wc -l)"
done; done; done

echo; echo "== 2. Kết quả engine (all_samples.csv, số dòng):"
for f in results_*_doctr*_* results_*_docgeonet*_*; do
  [ -d "$f" ] && printf "   %-34s %s\n" $f "$( [ -f $f/all_samples.csv ] && wc -l < $f/all_samples.csv || echo 'chưa xong')"
done 2>/dev/null

echo; echo "== 3. Định hướng và hình học (r2/*.csv, số dòng gồm tiêu đề; đủ là 193):"
ls r2/*.csv 2>/dev/null | while read f; do printf "   %-28s %s\n" $f "$(wc -l < $f)"; done

echo; echo "== Kiểm tra file ghi dở:"
.venv-r2/bin/python - "$CLEAN" <<'EOF'
import sys, glob, os, csv
import cv2
clean = sys.argv[1] == "--clean"
bad = []
# Máy tắt đột ngột chỉ có thể làm hỏng vài file ghi cuối cùng: chỉ đọc 3 file mới nhất mỗi thư mục (đọc hết rất chậm trên /mnt/g)
for d in glob.glob("doctr*_*") + glob.glob("docgeonet*_*"):
    for sub in ("raw", "norm", "bin"):
        fs = sorted(glob.glob(f"{d}/{sub}/*.png"), key=os.path.getmtime)
        for f in fs[-3:]:
            if os.path.getsize(f) == 0 or cv2.imread(f, cv2.IMREAD_REDUCED_GRAYSCALE_8) is None:
                bad.append(f)
        print(f"   {d}/{sub}: kiểm tra xong", flush=True)
print(f"   ảnh hỏng: {len(bad)}")
for f in bad:
    print("    ", f)
    if clean:
        stem = os.path.splitext(os.path.basename(f))[0]; root = os.path.dirname(os.path.dirname(f))
        for sub in ("raw", "norm", "bin"):   # xoá cả bộ để script làm lại ảnh đó
            p = f"{root}/{sub}/{stem}.png"
            if os.path.exists(p): os.remove(p)
for f in glob.glob("r2/*.csv"):
    lines = open(f, encoding="utf-8").read().splitlines()
    if not lines: continue
    n = len(next(csv.reader([lines[0]])))
    ok = [l for l in lines if len(next(csv.reader([l]))) == n]
    if len(ok) != len(lines):
        print(f"   {f}: {len(lines) - len(ok)} dòng ghi dở")
        if clean:
            open(f, "w", encoding="utf-8").write("\n".join(ok) + "\n")
print("   đã dọn" if clean else "   (thêm --clean để dọn)")
EOF

echo; echo "== 10 dòng cuối r2.log:"; tail -n 10 r2.log
