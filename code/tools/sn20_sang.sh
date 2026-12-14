#!/bin/bash
# Máy thứ ba (sn20): thay 32 ảnh "sáng" bị chép nhầm (thư mục 1. Sang cũ là bản sao của 2. Den_ban).
# Chỉ chạy 32 ảnh sáng MỚI, vào thư mục kết quả RIÊNG (không đụng kết quả đã có):
#   v1 -> góc giấy chuẩn -> trang oracle -> v2.2 đã khoá (một lần, không chỉnh gì) -> 3 engine -> sn20_sang_results.zip
# Trước khi chạy: chép 32 ảnh sáng đúng vào SS_N20_5G/1. Sang (ảnh cũ trong đó đã chuyển đi chỗ khác).
# Chạy:  nohup bash pp_study/tools/sn20_sang.sh >> sn20_sang.log 2>&1 &
set -x
cd /mnt/g/doan/minh
export TMPDIR=/mnt/g/tmp HF_HOME=/mnt/g/tmp/hf XDG_CONFIG_HOME=/mnt/g/tmp/config XDG_DATA_HOME=/mnt/g/tmp/data XDG_CACHE_HOME=/mnt/g/tmp/cache
PY=.venv/bin/python
P=pp_study/pipeline/run_pipeline.py
T=pp_study/tools
SRC="SS_N20_5G/1. Sang"
PH=real_photos4_sang          # 32 ảnh sáng mới
PHX=real_photos4_sang_x       # 32 ảnh sáng mới + 32 ảnh quét (để tính lề in cho trang oracle)
C=sn20s
LOCK=frozen/V22_TEST_sn20_sang.lock

sha256sum -c frozen/FROZEN.sha256 frozen/FROZEN_V22.sha256 || { echo "MÃ BĂM SAI: DỪNG"; exit 1; }
FREE=$(df -BG --output=avail /mnt/g | tail -1 | tr -dc 0-9)
[ "$FREE" -ge 15 ] || { echo "Ổ G: chỉ còn ${FREE} GB, cần ít nhất 15 GB: DỪNG"; exit 1; }
[ -e "$LOCK" ] && echo "TIẾP TỤC sau khi bị ngắt: $(date)" >> "$LOCK"

# 1. nhận trang + đổi tên 32 ảnh sáng mới
if [ ! -d $PH ]; then
  rm -rf sn20_sang_in; mkdir -p sn20_sang_in; cp -r "$SRC" "sn20_sang_in/1. Sang"
  $PY $T/rename_photos.py scan --in sn20_sang_in --plan plan_sn20_sang.csv --phone-code sn20 || exit 1
  $PY - <<'EOF' || exit 1
import csv, sys
R = list(csv.DictReader(open("plan_sn20_sang.csv", encoding="utf-8-sig")))
pages = [r["page_id"] for r in R]
bad = [r["file"] for r in R if r["page_id"] == "?" or r["condition"] != "sang"]
print(len(R), "ảnh,", len(set(pages)), "trang khác nhau; chưa nhận/không phải 'sang':", bad)
if len(R) != 32 or len(set(pages)) != 32 or bad:
    sys.exit("CẦN SỬA plan_sn20_sang.csv (đủ 32 trang khác nhau, điều kiện sang) rồi chạy lại: DỪNG")
EOF
  $PY $T/rename_photos.py apply --plan plan_sn20_sang.csv --dst $PH || exit 1
fi
[ "$(ls $PH | wc -l)" -eq 32 ] || { echo "Thư mục $PH không đủ 32 ảnh: DỪNG"; exit 1; }

# 2. v1 + góc giấy chuẩn
$PY $P --photos $PH --out results_${C}_v1 --variants raw rect bin --smt-variants rect
$PY $T/real_diag.py --photos $PH --results results_${C}_v1 || exit 1
# diag gộp: 32 ảnh sáng mới + 32 ảnh quét đã có (lề in ước lượng từ ảnh quét)
$PY - <<'EOF' || exit 1
import csv
new = list(csv.DictReader(open("results_sn20s_v1/diag.csv", encoding="utf-8")))
old = [r for r in csv.DictReader(open("results_sn20_v1/diag.csv", encoding="utf-8")) if r["cond"] == "scan_app"]
f = list(new[0].keys())
w = csv.DictWriter(open("results_sn20s_v1/diag_with_scans.csv", "w", newline="", encoding="utf-8"), fieldnames=f, extrasaction="ignore")
w.writeheader(); w.writerows(new + old); print(len(new), "+", len(old), "dòng")
EOF
rm -rf $PHX; mkdir -p $PHX; cp $PH/*.jpg $PHX/; cp real_photos4/*__scan_app_sn20.jpg $PHX/

# 3. trang oracle (chỉ chạy engine trên 32 ảnh sáng)
$PY $T/make_oracle.py --photos $PHX --diag results_${C}_v1/diag_with_scans.csv --out oracle_${C} || exit 1
rm -f oracle_${C}_rect/*__scan_app_* oracle_${C}_rot/*__scan_app_*
$PY $P --photos oracle_${C}_rect --out results_${C}_oracle --variants raw bin --smt-variants raw

# 4. v2.2 đã khoá: một lần, không chỉnh gì
[ -e "$LOCK" ] || { date; sha256sum pp_study/rectify_v22/*.py pp_study/rectify_v22/*.npy pp_study/rectify_v22/*.json; } > "$LOCK"
NREP=$( [ -f v22_${C}/report_v2.csv ] && tail -n +2 v22_${C}/report_v2.csv | wc -l || echo 0 )
if [ "$NREP" -lt 32 ]; then rm -rf v22_${C}; $PY pp_study/rectify_v22/rectify_v2.py --photos $PH --out v22_${C}; fi
$PY $T/eval_v2_geometry.py --diag results_${C}_v1/diag_with_scans.csv --report v22_${C}/report_v2.csv --out v22_${C}/geometry.csv
$PY pp_study/rectify_v22/crop_eval.py results_${C}_v1/diag_with_scans.csv v22_${C}/report_v2.csv v22_${C} v22_${C}/crop_eval.csv
$PY $P --photos v22_${C}/raw --out results_${C}_v22_raw --variants raw --smt-variants raw
$PY $P --photos v22_${C}/bin --out results_${C}_v22_bin --variants raw --engines audiveris

# 5. đóng gói (không kèm ảnh)
$PY - <<'EOF'
import glob, zipfile
pats = ["results_sn20s_*/all_samples.csv", "results_sn20s_v1/diag*.csv", "results_sn20s_v1/pre/report.csv",
        "v22_sn20s/*.csv", "plan_sn20_sang.csv", "frozen/V22_TEST_sn20_sang.lock", "sn20_sang.log"]
fs = sorted({f for p in pats for f in glob.glob(p)})
with zipfile.ZipFile("sn20_sang_results.zip", "w", zipfile.ZIP_DEFLATED) as z:
    for f in fs: z.write(f)
print(len(fs), "file ->", "sn20_sang_results.zip"); print("\n".join(fs))
EOF
echo "XONG ẢNH SÁNG: gửi file sn20_sang_results.zip"
