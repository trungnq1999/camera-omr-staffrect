#!/bin/bash
# Hoàn thiện các thí nghiệm phụ cho ĐỦ BA MÁY, trên bộ dữ liệu cuối cùng (không sửa file đã khoá):
#  1. Ablation của v2 trên cả 3 máy, cùng độ phân giải gốc (trước đây iPhone chạy ở ảnh thu nhỏ 2000 px)
#  2. Nhóm B cho máy Samsung: chọn hướng theo engine (xoay 180°), UVDoc trên trang đã cắt, góc chuẩn giữ hướng sai
# Chạy:  nohup bash pp_study/tools/final3_extra.sh >> final3.log 2>&1 &
# Bị ngắt thì chạy lại đúng lệnh trên: phần đã xong được bỏ qua.
set -x
cd /mnt/g/doan/minh
export TMPDIR=/mnt/g/tmp HF_HOME=/mnt/g/tmp/hf XDG_CONFIG_HOME=/mnt/g/tmp/config XDG_DATA_HOME=/mnt/g/tmp/data XDG_CACHE_HOME=/mnt/g/tmp/cache
PY=.venv/bin/python
P=pp_study/pipeline/run_pipeline.py
T=pp_study/tools
G=$T/groupb_inputs.py
UV=/mnt/g/tools/UVDoc
JOBS=${JOBS:-3}
sha256sum -c frozen/FROZEN.sha256 frozen/FROZEN_V22.sha256 || { echo "MÃ BĂM SAI: DỪNG"; exit 1; }
FREE=$(df -BG --output=avail /mnt/g | tail -1 | tr -dc 0-9)
[ "$FREE" -ge 12 ] || { echo "Ổ G: chỉ còn ${FREE} GB, cần ít nhất 12 GB: DỪNG"; exit 1; }

# 0. bộ dữ liệu cuối cùng của Samsung (32 ảnh sáng thay bằng ảnh đúng), chỉ tạo liên kết
link_final() {  # $1 thư mục cũ, $2 thư mục ảnh sáng mới, $3 đích
  rm -rf "$3"; mkdir -p "$3"
  for f in "$1"/*; do case $f in *__sang_sn20*) ;; *) ln -s "$(realpath "$f")" "$3"/ ;; esac; done
  for f in "$2"/*__sang_sn20*; do [ -e "$f" ] && ln -s "$(realpath "$f")" "$3"/; done
}
link_final real_photos4 real_photos4_sang real_photos4_final
link_final oracle_sn20_rect oracle_sn20s_rect oracle_sn20_final_rect
for v in raw norm bin; do link_final v22_sn20/$v v22_sn20s/$v v22_sn20_final/$v; done
mkdir -p results_sn20_final
$PY - <<'EOF' || exit 1
import csv
def merge(old, new, out):
    A = [r for r in csv.DictReader(open(old, encoding="utf-8")) if "__sang_sn20" not in r["file"]]
    B = list(csv.DictReader(open(new, encoding="utf-8")))
    f = list(A[0].keys()) + [k for k in B[0].keys() if k not in A[0]]
    w = csv.DictWriter(open(out, "w", newline="", encoding="utf-8"), fieldnames=f, extrasaction="ignore")
    w.writeheader(); w.writerows(A + B); print(out, len(A) + len(B))
merge("results_sn20_v1/diag.csv", "results_sn20s_v1/diag.csv", "results_sn20_final/diag.csv")
merge("v22_sn20/report_v2.csv", "v22_sn20s/report_v2.csv", "v22_sn20_final/report_v2.csv")
EOF
[ "$(ls real_photos4_final | wc -l)" -eq 192 ] || { echo "real_photos4_final không đủ 192 ảnh: DỪNG"; exit 1; }

# 1. Ablation trên cả 3 máy (song song $JOBS tiến trình)
mkdir -p abl
: > abl/jobs.txt
for M in ip14pm:real_photos2 x12sp:real_photos3 sn20:real_photos4_final; do
  code=${M%%:*}; ph=${M#*:}
  for c in full no_paper no_stem_vp f_fixed no_res_adapt no_staff_filter; do echo "$code $ph $c all" >> abl/jobs.txt; done
  for c in f_prior_0.5 f_prior_0.9 filter_c1 filter_c3; do echo "$code $ph $c nghieng,nen_roi" >> abl/jobs.txt; done
done
cat abl/jobs.txt | xargs -P $JOBS -L 1 bash -c 'c="$2"; extra=""; [ "$3" != all ] && extra="--conds $3"; '"$PY"' pp_study/ablation/ablate_v2.py --photos "$1" --out abl/"$0"_"$2" --config "$2" $extra > abl/"$0"_"$2".log 2>&1'
for M in ip14pm:results_real/diag.csv x12sp:results_x12sp_v1/diag.csv sn20:results_sn20_final/diag.csv; do
  code=${M%%:*}; dg=${M#*:}
  for d in abl/${code}_*/; do $PY $T/eval_v2_geometry.py --diag $dg --report $d/report_v2.csv --out $d/geometry.csv > /dev/null; done
done

# 2. Nhóm B cho Samsung (giống hệt iPhone và Xiaomi)
C=sn20
$PY $G keeprot --rect oracle_sn20_final_rect --diag results_sn20_final/diag.csv --out oraclekeep_$C
$PY $P --photos oraclekeep_$C/raw --out results_${C}_oraclekeep_raw --variants raw --smt-variants raw
$PY $P --photos oraclekeep_$C/bin --out results_${C}_oraclekeep_bin --variants raw --engines audiveris
[ -d v22flip_$C/raw ] || $PY $G flip --src v22_sn20_final --out v22flip_$C
$PY $P --photos v22flip_$C/raw --out results_${C}_v22flip_raw --variants raw --smt-variants raw
$PY $P --photos v22flip_$C/bin --out results_${C}_v22flip_bin --variants raw --engines audiveris
[ -f v22crop_$C/crop_log.csv ] || $PY $G crop --photos real_photos4_final --report v22_sn20_final/report_v2.csv --v22 v22_sn20_final --out v22crop_$C
[ "$(ls uvdoccrop_$C/raw 2>/dev/null | wc -l)" -ge 160 ] || .venv-smt/bin/python pp_study/baselines/uvdoc_batch.py --uvdoc $UV --photos v22crop_$C --out uvdoccrop_$C
$PY $P --photos uvdoccrop_$C/raw --out results_${C}_uvdoccrop_raw --variants raw --smt-variants raw
$PY $P --photos uvdoccrop_$C/bin --out results_${C}_uvdoccrop_bin --variants raw --engines audiveris

# 3. đóng gói (không kèm ảnh)
$PY - <<'EOF'
import glob, zipfile
pats = ["abl/*/report_v2.csv", "abl/*/geometry.csv", "abl/jobs.txt",
        "results_sn20_oraclekeep_*/all_samples.csv", "results_sn20_v22flip_*/all_samples.csv",
        "results_sn20_uvdoccrop_*/all_samples.csv", "v22crop_sn20/crop_log.csv",
        "results_sn20_final/diag.csv", "v22_sn20_final/report_v2.csv", "final3.log"]
fs = sorted({f for p in pats for f in glob.glob(p)})
with zipfile.ZipFile("final3_results.zip", "w", zipfile.ZIP_DEFLATED) as z:
    for f in fs: z.write(f)
print(len(fs), "file -> final3_results.zip")
EOF
echo "XONG BA MÁY: gửi file final3_results.zip"
