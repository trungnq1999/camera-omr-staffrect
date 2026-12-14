#!/bin/bash
# Nhóm B (trả lời phản biện): chạy qua đêm trên máy thầy. Không sửa file đã khoá.
#  B1. Chọn hướng theo độ tự tin của engine: chạy lại 3 engine trên ảnh v2.2 xoay 180°
#  B2. UVDoc sau khi cắt trang theo v2.2 (cùng hướng của v2.2)
#  B3. Ảnh nắn bằng góc chuẩn nhưng GIỮ hướng sai (chỉ ảnh sai hướng)
#  B4. Gom log của các ảnh homr không cho kết quả với v2.2
set -x
cd /mnt/g/doan/minh
export TMPDIR=/mnt/g/tmp HF_HOME=/mnt/g/tmp/hf XDG_CONFIG_HOME=/mnt/g/tmp/config XDG_DATA_HOME=/mnt/g/tmp/data XDG_CACHE_HOME=/mnt/g/tmp/cache
PY=.venv/bin/python
P=pp_study/pipeline/run_pipeline.py
G=pp_study/tools/groupb_inputs.py
UV=/mnt/g/tools/UVDoc
sha256sum -c frozen/FROZEN.sha256 frozen/FROZEN_V22.sha256 || exit 1

for M in x12sp:real_photos3:results_x12sp_v1:oracle_x12sp_rect ip14pm:real_photos2:results_real:oracle_rect; do
  IFS=: read code photos res rect <<< "$M"
  # B3 (nhanh nhất, chạy trước)
  $PY $G keeprot --rect $rect --diag $res/diag.csv --out oraclekeep_$code
  $PY $P --photos oraclekeep_$code/raw --out results_${code}_oraclekeep_raw --variants raw --smt-variants raw
  $PY $P --photos oraclekeep_$code/bin --out results_${code}_oraclekeep_bin --variants raw --engines audiveris
  # B1
  $PY $G flip --src v22_$code --out v22flip_$code
  $PY $P --photos v22flip_$code/raw --out results_${code}_v22flip_raw --variants raw --smt-variants raw
  $PY $P --photos v22flip_$code/bin --out results_${code}_v22flip_bin --variants raw --engines audiveris
  # B2
  $PY $G crop --photos $photos --report v22_$code/report_v2.csv --v22 v22_$code --out v22crop_$code
  .venv-smt/bin/python pp_study/baselines/uvdoc_batch.py --uvdoc $UV --photos v22crop_$code --out uvdoccrop_$code
  $PY $P --photos uvdoccrop_$code/raw --out results_${code}_uvdoccrop_raw --variants raw --smt-variants raw
  $PY $P --photos uvdoccrop_$code/bin --out results_${code}_uvdoccrop_bin --variants raw --engines audiveris
done

# B4: log của ảnh homr không có kết quả (v2.2, biến thể raw)
mkdir -p groupB_logs
for code in x12sp ip14pm; do
  R=results_${code}_v22_raw
  $PY - "$R" <<'EOF' > groupB_logs/nooutput_$code.txt
import csv, sys
for r in csv.DictReader(open(sys.argv[1] + "/all_samples.csv", encoding="utf-8")):
    if r["engine"] == "homr" and r["status"] != "ok":
        print(r["stem"])
EOF
  while read stem; do
    echo "===== $stem" >> groupB_logs/homr_nooutput_$code.log
    find $R -iname "*${stem}*" | tee -a groupB_logs/homr_nooutput_$code.log
    for f in $(find $R -iname "*${stem}*" \( -name "*.log" -o -name "*.txt" -o -name "*.err" -o -name "*.json" \)); do
      echo "--- $f" >> groupB_logs/homr_nooutput_$code.log; tail -n 40 "$f" >> groupB_logs/homr_nooutput_$code.log
    done
    grep -rl "$stem" $R --include=*.log 2>/dev/null | while read g; do
      echo "--- grep $g" >> groupB_logs/homr_nooutput_$code.log; grep -n -A8 "$stem" "$g" | tail -n 60 >> groupB_logs/homr_nooutput_$code.log
    done
  done < groupB_logs/nooutput_$code.txt
done

# phiên bản phần mềm (cho mục Software trong bài)
{ echo "== venv"; .venv/bin/python -V; .venv/bin/pip list 2>/dev/null | grep -i -E "^(homr|music21|opencv|numpy|scipy|torch|onnxruntime) ";
  echo "== venv-smt"; .venv-smt/bin/python -V; .venv-smt/bin/pip list 2>/dev/null | grep -i -E "^(torch|transformers|music21|opencv|numpy) ";
  echo "== audiveris"; cat omr_eval/engines.json; ls /mnt/g/tools 2>/dev/null; java -version 2>&1 | head -1;
  echo "== SMT repo"; git -C /mnt/g/tools/SMT log -1 --format="%H %cd" 2>/dev/null;
  echo "== UVDoc repo"; git -C /mnt/g/tools/UVDoc log -1 --format="%H %cd" 2>/dev/null; } > groupB_logs/versions.txt 2>&1

# gói kết quả gửi lại
zip -r groupB_results.zip results_*_oraclekeep_*/all_samples.csv results_*_v22flip_*/all_samples.csv \
  results_*_uvdoccrop_*/all_samples.csv v22crop_*/crop_log.csv groupB_logs
echo "XONG NHÓM B: gửi file groupB_results.zip"
