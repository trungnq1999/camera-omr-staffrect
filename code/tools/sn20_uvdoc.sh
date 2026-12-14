#!/bin/bash
# Đường cơ sở UVDoc cho máy thứ ba (sn20), giống hệt cách đã chạy cho iPhone và Xiaomi (run_uvdoc.sh):
#  A. UVDoc trên ảnh như chụp  -> homr + SMT++ (raw), Audiveris (bin)
#  B. UVDoc trên ảnh đã xoay đúng hướng bằng góc chuẩn (oracle_rot) -> homr (raw), Audiveris (bin)
# Dùng bộ ảnh CUỐI CÙNG: real_photos4 với 32 ảnh "sáng" thay bằng real_photos4_sang.
# Chạy:  nohup bash pp_study/tools/sn20_uvdoc.sh >> sn20_uvdoc.log 2>&1 &
# Bị ngắt thì chạy lại đúng lệnh trên: các ảnh/engine đã xong được bỏ qua.
set -x
cd /mnt/g/doan/minh
export TMPDIR=/mnt/g/tmp HF_HOME=/mnt/g/tmp/hf XDG_CONFIG_HOME=/mnt/g/tmp/config XDG_DATA_HOME=/mnt/g/tmp/data XDG_CACHE_HOME=/mnt/g/tmp/cache
PY=.venv/bin/python
P=pp_study/pipeline/run_pipeline.py
UV=/mnt/g/tools/UVDoc
C=sn20
sha256sum -c frozen/FROZEN.sha256 || { echo "MÃ BĂM SAI: DỪNG"; exit 1; }
FREE=$(df -BG --output=avail /mnt/g | tail -1 | tr -dc 0-9)
[ "$FREE" -ge 12 ] || { echo "Ổ G: chỉ còn ${FREE} GB, cần ít nhất 12 GB: DỪNG"; exit 1; }

# 0. bộ ảnh cuối cùng (192 ảnh) và bộ đã xoay đúng hướng (192 ảnh)
mk() {  # $1 thư mục cũ, $2 thư mục ảnh sáng mới, $3 thư mục đích
  rm -rf $3; mkdir -p $3
  for f in $1/*; do case $f in *__sang_sn20*) ;; *) ln -s "$(realpath $f)" $3/ ;; esac; done
  for f in $2/*__sang_sn20*; do ln -s "$(realpath $f)" $3/; done
  N=$(ls $3 | wc -l); echo "$3: $N ảnh"; [ "$N" -eq 192 ] || { echo "Không đủ 192 ảnh trong $3: DỪNG"; exit 1; }
}
mk real_photos4 real_photos4_sang real_photos4_final
mk oracle_sn20_rot oracle_sn20s_rot oracle_sn20_final_rot

# A. UVDoc trên ảnh như chụp
[ "$(ls uvdoc_$C/raw 2>/dev/null | wc -l)" -eq 192 ] || .venv-smt/bin/python pp_study/baselines/uvdoc_batch.py --uvdoc $UV --photos real_photos4_final --out uvdoc_$C
$PY $P --photos uvdoc_$C/raw --out results_${C}_uvdoc_raw --variants raw --smt-variants raw
$PY $P --photos uvdoc_$C/bin --out results_${C}_uvdoc_bin --variants raw --engines audiveris

# B. UVDoc trên ảnh đã xoay đúng hướng
[ "$(ls uvdocrot_$C/raw 2>/dev/null | wc -l)" -eq 192 ] || .venv-smt/bin/python pp_study/baselines/uvdoc_batch.py --uvdoc $UV --photos oracle_sn20_final_rot --out uvdocrot_$C
$PY $P --photos uvdocrot_$C/raw --out results_${C}_uvdocrot_raw --variants raw --engines homr,audiveris
$PY $P --photos uvdocrot_$C/bin --out results_${C}_uvdocrot_bin --variants raw --engines audiveris

# đóng gói (không kèm ảnh)
$PY - <<'EOF'
import glob, zipfile
pats = ["results_sn20_uvdoc*/all_samples.csv", "sn20_uvdoc.log"]
fs = sorted({f for p in pats for f in glob.glob(p)})
with zipfile.ZipFile("sn20_uvdoc_results.zip", "w", zipfile.ZIP_DEFLATED) as z:
    for f in fs: z.write(f)
print(len(fs), "file ->", "sn20_uvdoc_results.zip"); print("\n".join(fs))
EOF
echo "XONG UVDOC MÁY THỨ BA: gửi file sn20_uvdoc_results.zip"
