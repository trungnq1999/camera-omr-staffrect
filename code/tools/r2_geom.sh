#!/bin/bash
# Bước 3 của r2_baselines.sh: đánh giá hình học thống nhất, dùng ảnh render của 32 trang in (renders_set2.zip).
#   cp renders_set2.zip /mnt/g/doan/minh/ ; nohup bash pp_study/tools/r2_geom.sh >> r2_geom.log 2>&1 &
# Chạy lại được: ảnh đã đánh giá được bỏ qua.
cd /mnt/g/doan/minh || exit 1
export TMPDIR=/mnt/g/tmp XDG_CACHE_HOME=/mnt/g/tmp/cache
R2=.venv-r2/bin/python
B=pp_study/baselines
stop() { echo "$1: DỪNG"; exit 1; }
[ -d renders_set2 ] || { [ -f renders_set2.zip ] || stop "thiếu renders_set2.zip"; mkdir renders_set2 && (cd renders_set2 && unzip -q ../renders_set2.zip); }
[ "$(ls renders_set2/*.png | wc -l)" -eq 32 ] || stop "renders_set2 không đủ 32 ảnh"
mkdir -p r2
declare -A V22 ORECT
V22=([ip14pm]=v22_ip14pm/raw [x12sp]=v22_x12sp/raw [sn20]=v22_sn20_final/raw)
ORECT=([ip14pm]=oracle_rect [x12sp]=oracle_x12sp_rect [sn20]=oracle_sn20_final_rect)
for C in ip14pm x12sp sn20; do
  for pair in "staffrect:${V22[$C]}" "uvdoc:uvdoc_$C/raw" "uvdocrot:uvdocrot_$C/raw" "doctr:doctr_$C/raw" "doctrrot:doctrrot_$C/raw" \
              "docgeonet:docgeonet_$C/raw" "docgeonetrot:docgeonetrot_$C/raw" "oracle:${ORECT[$C]}"; do
    name=${pair%%:*}; dir=${pair#*:}
    [ "$(ls $dir 2>/dev/null | wc -l)" -eq 192 ] || { echo "bỏ qua $name $C: $dir không đủ 192 ảnh"; continue; }
    echo "== $name $C ($dir)"
    $R2 $B/geom_residual.py --outputs $dir --renders renders_set2 --out r2/geo_${name}_$C.csv || stop "geom $name $C"
  done
done
$R2 - <<'EOF'
import glob, zipfile
fs = sorted(glob.glob("r2/geo_*.csv")) + ["r2_geom.log"]
with zipfile.ZipFile("r2_geom_results.zip", "w", zipfile.ZIP_DEFLATED) as z:
    for f in fs: z.write(f)
print(len(fs), "file -> r2_geom_results.zip")
EOF
echo "XONG HÌNH HỌC: gửi file r2_geom_results.zip"
