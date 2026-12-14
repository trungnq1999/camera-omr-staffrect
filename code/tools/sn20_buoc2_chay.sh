#!/bin/bash
# Bước 2 (máy thứ ba, Samsung Galaxy Note 20 5G, mã sn20): kiểm tra ĐỘC LẬP cho v2.2 đã khoá.
#  - đổi tên theo plan_sn20.csv -> real_photos4/
#  - v1 + góc giấy chuẩn (real_diag) + trang oracle
#  - v2.2 đã khoá: chạy ĐÚNG MỘT LẦN (có khoá chặn chạy lại), không chỉnh gì
#  - 3 engine, đóng gói kết quả vào sn20_results.zip
# Chạy:  nohup bash pp_study/tools/sn20_buoc2_chay.sh > sn20.log 2>&1 &
set -x
cd /mnt/g/doan/minh
export TMPDIR=/mnt/g/tmp HF_HOME=/mnt/g/tmp/hf XDG_CONFIG_HOME=/mnt/g/tmp/config XDG_DATA_HOME=/mnt/g/tmp/data XDG_CACHE_HOME=/mnt/g/tmp/cache
PY=.venv/bin/python
P=pp_study/pipeline/run_pipeline.py
T=pp_study/tools
C=sn20
PH=real_photos4
LOCK=frozen/V22_TEST_${C}.lock

# 0. kiểm tra: file đã khoá, chỗ trống, chưa từng chạy v2.2 trên máy này
sha256sum -c frozen/FROZEN.sha256 frozen/FROZEN_V22.sha256 || { echo "MÃ BĂM SAI: DỪNG"; exit 1; }
FREE=$(df -BG --output=avail /mnt/g | tail -1 | tr -dc 0-9)
[ "$FREE" -ge 25 ] || { echo "Ổ G: chỉ còn ${FREE} GB, cần ít nhất 25 GB: DỪNG"; exit 1; }
[ -e "$LOCK" ] && echo "TIẾP TỤC sau khi bị ngắt: $(date)" >> "$LOCK"

# 1. đổi tên (chép nguyên JPG gốc, giữ EXIF và cờ xoay của máy)
[ -d $PH ] || $PY $T/rename_photos.py apply --plan plan_sn20.csv --dst $PH || exit 1
N=$(ls $PH | wc -l); echo "Số ảnh: $N"; [ "$N" -ge 192 ] || { echo "Thiếu ảnh (cần 192): DỪNG"; exit 1; }

# 2. v1 (các biến thể dùng trong bảng chính: homr raw, Audiveris bin, SMT++ rect) -> góc giấy chuẩn
$PY $P --photos $PH --out results_${C}_v1 --variants raw rect bin --smt-variants rect
$PY $T/real_diag.py --photos $PH --results results_${C}_v1 || exit 1

# 3. trang oracle (nắn bằng góc giấy chuẩn)
$PY $T/make_oracle.py --photos $PH --diag results_${C}_v1/diag.csv --out oracle_${C} || exit 1
$PY $P --photos oracle_${C}_rect --out results_${C}_oracle --variants raw bin --smt-variants raw

# 4. v2.2 đã khoá: MỘT LẦN DUY NHẤT
[ -e "$LOCK" ] || { date; sha256sum pp_study/rectify_v22/*.py pp_study/rectify_v22/*.npy pp_study/rectify_v22/*.json; } > "$LOCK"
NREP=$( [ -f v22_${C}/report_v2.csv ] && tail -n +2 v22_${C}/report_v2.csv | wc -l || echo 0 )
if [ "$NREP" -lt "$N" ]; then rm -rf v22_${C}; $PY pp_study/rectify_v22/rectify_v2.py --photos $PH --out v22_${C}; fi
$PY $T/eval_v2_geometry.py --diag results_${C}_v1/diag.csv --report v22_${C}/report_v2.csv --out v22_${C}/geometry.csv
$PY pp_study/rectify_v22/crop_eval.py results_${C}_v1/diag.csv v22_${C}/report_v2.csv v22_${C} v22_${C}/crop_eval.csv
$PY $P --photos v22_${C}/raw --out results_${C}_v22_raw --variants raw --smt-variants raw
$PY $P --photos v22_${C}/bin --out results_${C}_v22_bin --variants raw --engines audiveris

# 5. đóng gói (không kèm ảnh)
$PY - <<'EOF'
import glob, zipfile
pats = ["results_sn20_*/all_samples.csv", "results_sn20_*/RESULTS.md", "results_sn20_v1/diag.csv",
        "results_sn20_v1/DIAG.md", "results_sn20_v1/pre/report.csv", "v22_sn20/*.csv",
        "plan_sn20.csv", "frozen/V22_TEST_sn20.lock", "sn20.log"]
fs = sorted({f for p in pats for f in glob.glob(p)})
with zipfile.ZipFile("sn20_results.zip", "w", zipfile.ZIP_DEFLATED) as z:
    for f in fs: z.write(f)
print(len(fs), "file ->", "sn20_results.zip"); print("\n".join(fs))
EOF
echo "XONG MÁY THỨ BA: gửi file sn20_results.zip"
