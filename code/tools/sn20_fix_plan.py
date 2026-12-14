"""Điền page_id còn '?' trong plan_sn20.csv theo thứ tự chụp (cùng thứ tự với manifest), chỉ khi khớp đúng.
In ra bảng đề xuất để thầy đối chiếu với plan_sn20_contact.jpg; ghi plan_sn20.csv (giữ bản cũ .bak)."""
import csv, shutil, sys
ROOT = "/mnt/g/doan/minh/pp_study/print_set2/out_set2"
order = [r["page_id"] for r in csv.DictReader(open(f"{ROOT}/manifest.csv", encoding="utf-8"))]
rows = list(csv.DictReader(open("plan_sn20.csv", encoding="utf-8-sig"))); fields = list(rows[0].keys())
changed = 0
for cond in sorted({r["condition"] for r in rows}):
    R = [r for r in rows if r["condition"] == cond]          # đã theo thứ tự tên file = thứ tự chụp
    if not any(r["page_id"] == "?" for r in R):
        continue
    known = [r["page_id"] for r in R if r["page_id"] != "?"]
    if len(R) != len(order) or sorted(known + [p for p in order if p not in known]) != sorted(order):
        print(f"{cond}: không suy được theo thứ tự (số ảnh {len(R)}), cần sửa tay"); continue
    # kiểm tra thứ tự: các trang đã nhận phải nằm đúng vị trí trong manifest
    if [r["page_id"] for r in R if r["page_id"] != "?"] != [p for i, p in enumerate(order) if R[i]["page_id"] != "?"]:
        print(f"{cond}: thứ tự chụp khác thứ tự trang in, cần sửa tay"); continue
    for i, r in enumerate(R):
        if r["page_id"] == "?":
            print(f"  {cond}: {r['file']}  ->  {order[i]}")
            r["page_id"] = order[i]; r["status"] = (r["status"].replace("PAGE?", "") + " PAGE_BY_ORDER").strip(); changed += 1
if changed:
    shutil.copy("plan_sn20.csv", "plan_sn20.csv.bak")
    w = csv.DictWriter(open("plan_sn20.csv", "w", newline="", encoding="utf-8-sig"), fieldnames=fields); w.writeheader(); w.writerows(rows)
print(f"Đã điền {changed} dòng. Đối chiếu với plan_sn20_contact.jpg trước khi chạy bước 2.")
