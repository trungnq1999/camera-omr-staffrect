#!/bin/bash
# Bước 1 (máy thứ ba, Samsung Galaxy Note 20 5G): nhận trang + điều kiện, CHƯA đổi tên.
# Ảnh gốc: $SRC/<điều kiện>/*.jpg  (sang, den_ban, bong, nen_roi, nghieng, scan_app). Ảnh gốc không bị sửa.
cd /mnt/g/doan/minh
SRC=${1:-SS_N20_5G}
PY=.venv/bin/python
[ -d "$SRC" ] || { echo "Không thấy thư mục $SRC"; exit 1; }
# đếm ảnh trong từng thư mục con (tên thư mục kiểu "1. Sang", "6. Scan_..." đều được nhận)
for d in "$SRC"/*/; do
  printf "%-24s" "$(basename "$d")"
  find "$d" -type f | sed 's/.*\.//' | tr 'A-Z' 'a-z' | sort | uniq -c | tr '\n' ' '; echo
done
$PY -c "import pymupdf" 2>/dev/null || $PY -m pip install pymupdf pillow-heif || exit 1

$PY pp_study/tools/rename_photos.py scan --in "$SRC" --plan plan_sn20.csv --phone-code sn20 || exit 1

$PY - <<'EOF'
import csv, collections
R = [r for r in csv.DictReader(open("plan_sn20.csv", encoding="utf-8-sig"))]
C = ["sang", "den_ban", "bong", "nen_roi", "nghieng", "scan_app"]
R = [r for r in R if r["condition"] in C]
bad = [r for r in R if r.get("status", "OK") not in ("OK", "")]
cnt = collections.Counter((r["page_id"], r["condition"]) for r in R)
dup = [k for k, v in cnt.items() if v > 1]
pages = sorted({r["page_id"] for r in R if r["page_id"] != "?"})
miss = [(p, c) for p in pages for c in C if (p, c) not in cnt]
for c in C:
    rc = [r for r in R if r["condition"] == c]
    print(f"{c:9s} {len(rc):3d} ảnh, {sum(r['page_id'] == '?' for r in rc):2d} chưa nhận trang, {len({r['page_id'] for r in rc if r['page_id'] != '?'}):2d} trang khác nhau")
print(f"\n{len(R)} ảnh, {len(pages)} trang nhận được (cần 32 trang x 6 điều kiện = 192)")
print(f"Dòng cần xem lại (status khác OK): {len(bad)}")
for r in bad[:40]: print("  ", r.get("file", r.get("src", "")), r["page_id"], r["condition"], r.get("status"))
print(f"Trùng trang+điều kiện: {dup[:20]}")
print(f"Thiếu trang+điều kiện: {miss[:20]}")
print("\n=> Mở plan_sn20.csv, sửa page_id ở các dòng trên (nếu có). Khi sạch thì chạy bước 2.")
EOF
