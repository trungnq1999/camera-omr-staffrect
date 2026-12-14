#!/bin/bash
# Bổ sung đường cơ sở cho bản nộp IJDAR (không sửa file đã khoá):
#  1. Nắn ảnh học sâu: DocTr (ACM MM 2021) và DocGeoNet (ECCV 2022), trọng số công bố, không huấn luyện lại.
#     Cả 3 máy, ảnh như chụp (homr + Audiveris + SMT++) và ảnh đã xoay đúng hướng (homr + Audiveris), giống UVDoc.
#  2. Quyết định xuôi/ngược thay thế: Tesseract OSD và bộ phân loại hướng trang docTR, trên đầu ra StaffRect.
#  3. Đánh giá hình học thống nhất (đăng ký với ảnh render): StaffRect, UVDoc, DocTr, DocGeoNet, oracle page.
# Chạy:  nohup bash pp_study/tools/r2_baselines.sh >> r2.log 2>&1 &
# Bị ngắt thì chạy lại đúng lệnh trên: phần đã xong được bỏ qua.
set -x
cd /mnt/g/doan/minh
export TMPDIR=/mnt/g/tmp HF_HOME=/mnt/g/tmp/hf XDG_CONFIG_HOME=/mnt/g/tmp/config XDG_DATA_HOME=/mnt/g/tmp/data XDG_CACHE_HOME=/mnt/g/tmp/cache
export PIP_CACHE_DIR=/mnt/g/tmp/pip DOCTR_CACHE_DIR=/mnt/g/tmp/doctr TORCH_HOME=/mnt/g/tmp/torch
PY=.venv/bin/python
P=pp_study/pipeline/run_pipeline.py
B=pp_study/baselines
R2=.venv-r2/bin/python
TOOLS=/mnt/g/tools
stop() { echo "$1: DỪNG"; exit 1; }
sha256sum -c frozen/FROZEN.sha256 frozen/FROZEN_V22.sha256 || stop "MÃ BĂM SAI"
FREE=$(df -BG --output=avail /mnt/g | tail -1 | tr -dc 0-9)
MINGB=${MINGB:-12}   # phần còn lại (DocGeoNet Xiaomi + Samsung) cần khoảng 8-10 GB
[ "$FREE" -ge "$MINGB" ] || stop "Ổ G: chỉ còn ${FREE} GB, cần ít nhất ${MINGB} GB"
nvidia-smi > /dev/null || stop "Không thấy GPU (nvidia-smi)"
command -v tesseract > /dev/null || stop "Chưa có tesseract: sudo apt install tesseract-ocr"

# ---------------------------------------------------------------- 0. môi trường riêng + mã và trọng số
if [ ! -x $R2 ]; then
  python3 -m venv .venv-r2 || stop "không tạo được .venv-r2"
  $R2 -m pip install -q --upgrade pip
  $R2 -m pip install -q torch torchvision opencv-python-headless scikit-image pillow pytesseract python-doctr gdown || stop "cài gói lỗi"
fi
$R2 -c "import torch; assert torch.cuda.is_available()" || stop "torch trong .venv-r2 không thấy CUDA"
[ -d $TOOLS/DocTr ] || git clone --depth 1 https://github.com/fh2019ustc/DocTr $TOOLS/DocTr
[ -d $TOOLS/DocGeoNet ] || git clone --depth 1 https://github.com/fh2019ustc/DocGeoNet $TOOLS/DocGeoNet
for f in seg.pth geotr.pth; do   # trọng số chính thức do tác giả DocTr đưa lên Hugging Face
  [ -s $TOOLS/DocTr/model_pretrained/$f ] || wget -q -O $TOOLS/DocTr/model_pretrained/$f \
    https://huggingface.co/spaces/HaoFeng2019/DocTr/resolve/main/model_pretrained/$f
done
if [ ! -s $TOOLS/DocGeoNet/model_pretrained/DocGeoNet.pth ]; then  # thư mục Google Drive trong README của DocGeoNet
  mkdir -p $TOOLS/DocGeoNet/model_pretrained
  .venv-r2/bin/gdown --folder https://drive.google.com/drive/folders/1-OEvGQ36GEF9fI1BnAEHj_aByHorl7C7 -O $TOOLS/DocGeoNet/model_pretrained
  find $TOOLS/DocGeoNet/model_pretrained -mindepth 2 -name "*.pth" -exec mv {} $TOOLS/DocGeoNet/model_pretrained/ \;
fi
ls -la $TOOLS/DocTr/model_pretrained $TOOLS/DocGeoNet/model_pretrained
for f in $TOOLS/DocTr/model_pretrained/{seg,geotr}.pth $TOOLS/DocGeoNet/model_pretrained/{DocGeoNet,preprocess}.pth; do
  [ -s $f ] || stop "thiếu trọng số $f (tải tay theo README rồi chạy lại)"
done

# ---------------------------------------------------------------- thư mục dữ liệu từng máy
pick() {  # in ra thư mục đầu tiên trong danh sách có đúng $1 ảnh
  n=$1; shift
  for d in "$@"; do [ -d "$d" ] && [ "$(ls "$d" | wc -l)" -eq "$n" ] && { echo "$d"; return; }; done
}
declare -A PHOTOS ROT V22 UVD UVR ORECT
PHOTOS=([ip14pm]=real_photos2 [x12sp]=real_photos3 [sn20]=real_photos4_final)
for C in ip14pm x12sp sn20; do
  [ "$(ls ${PHOTOS[$C]} | wc -l)" -eq 192 ] || stop "${PHOTOS[$C]} không đủ 192 ảnh"
  OLD=""; [ $C = ip14pm ] && OLD=1   # iPhone: thư mục oracle cũ không có hậu tố tên máy
  ROT[$C]=$(pick 192 oracle_${C}_final_rot oracle_${C}_rot ${OLD:+oracle_rot})
  V22[$C]=$(pick 192 v22_${C}_final/raw v22_${C}/raw)
  UVD[$C]=$(pick 192 uvdoc_${C}/raw)
  UVR[$C]=$(pick 192 uvdocrot_${C}/raw)
  ORECT[$C]=$(pick 192 oracle_${C}_final_rect oracle_${C}_rect ${OLD:+oracle_rect})
  echo "$C: ảnh=${PHOTOS[$C]} xoay-đúng=${ROT[$C]} StaffRect=${V22[$C]} UVDoc=${UVD[$C]} UVDoc-xoay=${UVR[$C]} oracle=${ORECT[$C]}"
  [ -n "${ROT[$C]}" ] && [ -n "${V22[$C]}" ] || { ls -d oracle_* v22_* 2>/dev/null; stop "không tìm thấy thư mục ảnh xoay đúng hoặc đầu ra StaffRect của $C"; }
done
# ảnh render đúng của 32 trang (dùng khi tính hình học chuẩn)
RENDERS=$(find . -maxdepth 4 -name "bach_inv07_p1.png" -not -path "./results*" -not -path "./.venv*" -printf "%h\n" 2>/dev/null \
          | while read d; do [ "$(ls "$d" | grep -c -v "__")" -ge 32 ] && echo "$d"; done | head -1)
echo "Ảnh render: ${RENDERS:-KHÔNG TÌM THẤY}"

# ---------------------------------------------------------------- 1. DocTr và DocGeoNet
for M in doctr:DocTr docgeonet:DocGeoNet; do
  m=${M%%:*}; repo=$TOOLS/${M#*:}
  for C in ip14pm x12sp sn20; do
    $R2 $B/learned_unwarp_batch.py --method $m --repo $repo --photos ${PHOTOS[$C]} --out ${m}_$C || stop "$m $C"
    $PY $P --photos ${m}_$C/raw --out results_${C}_${m}_raw --variants raw --smt-variants raw
    $PY $P --photos ${m}_$C/bin --out results_${C}_${m}_bin --variants raw --engines audiveris
    $R2 $B/learned_unwarp_batch.py --method $m --repo $repo --photos ${ROT[$C]} --out ${m}rot_$C || stop "$m rot $C"
    $PY $P --photos ${m}rot_$C/raw --out results_${C}_${m}rot_raw --variants raw --engines homr,audiveris
    $PY $P --photos ${m}rot_$C/bin --out results_${C}_${m}rot_bin --variants raw --engines audiveris
  done
done

# ---------------------------------------------------------------- 2. quyết định xuôi/ngược thay thế
mkdir -p r2
for C in ip14pm x12sp sn20; do
  $R2 $B/orient_baselines.py --images ${V22[$C]} --out r2/orient_$C.csv || stop "orient $C"
done

# ---------------------------------------------------------------- 3. hình học thống nhất
if [ -n "$RENDERS" ]; then
  for C in ip14pm x12sp sn20; do
    for pair in "staffrect:${V22[$C]}" "uvdoc:${UVD[$C]}" "uvdocrot:${UVR[$C]}" "doctr:doctr_$C/raw" "doctrrot:doctrrot_$C/raw" \
                "docgeonet:docgeonet_$C/raw" "docgeonetrot:docgeonetrot_$C/raw" "oracle:${ORECT[$C]}"; do
      name=${pair%%:*}; dir=${pair#*:}
      [ -n "$dir" ] && [ -d "$dir" ] || { echo "bỏ qua $name $C (không có thư mục)"; continue; }
      $R2 $B/geom_residual.py --outputs $dir --renders $RENDERS --out r2/geo_${name}_$C.csv
    done
  done
else
  echo "CHƯA CÓ ẢNH RENDER: bỏ qua bước 3 (báo lại để em chỉnh đường dẫn)"
fi

# ---------------------------------------------------------------- 4. đóng gói (không kèm ảnh)
$PY - <<'EOF'
import glob, zipfile
pats = ["results_*_doctr*_*/all_samples.csv", "results_*_docgeonet*_*/all_samples.csv",
        "doctr*_*/timing.csv", "docgeonet*_*/timing.csv", "r2/*.csv", "r2.log"]
fs = sorted({f for p in pats for f in glob.glob(p)})
with zipfile.ZipFile("r2_results.zip", "w", zipfile.ZIP_DEFLATED) as z:
    for f in fs: z.write(f)
print(len(fs), "file -> r2_results.zip"); print("\n".join(fs))
EOF
echo "XONG BASELINE R2: gửi file r2_results.zip"
