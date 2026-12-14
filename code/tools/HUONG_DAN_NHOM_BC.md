# Hướng dẫn nhóm B và C (trả lời phản biện)

Giải nén **chỉ thư mục `tools/`** vào `/mnt/g/doan/minh/pp_study/tools/`. Không giải nén đè các thư mục đã khoá.

```bash
cd /mnt/g/doan/minh
unzip -o groupBC_tools.zip          # chỉ chứa pp_study/tools/* (6 file mới)
sha256sum -c frozen/FROZEN.sha256 frozen/FROZEN_V22.sha256   # phải toàn OK
```

## Nhóm B: chạy qua đêm

```bash
nohup bash pp_study/tools/run_groupB.sh > groupB.log 2>&1 &
tail -f groupB.log
```

Khi chạy xong, gửi lại cho mình file `groupB_results.zip`, khoảng vài MB.

## Nhóm C1: đánh dấu tay 4 góc giấy (khoảng 40 ảnh, 30–45 phút)

1. Chép 40 ảnh đã chọn sẵn ra thư mục `annot/`:
   ```bash
   .venv/bin/python pp_study/tools/select_annot.py \
     --set ip14pm real_photos2 results_real/diag.csv \
     --set x12sp  real_photos3 results_x12sp_v1/diag.csv --out annot
   ```
2. Trên Windows, mở file `G:\doan\minh\pp_study\tools\annotate_corners.html` bằng Chrome hoặc Edge. Bấm **Chọn thư mục ảnh**, chọn `G:\doan\minh\annot`.
3. Với mỗi ảnh, bấm 4 góc **tờ giấy** (mép giấy, không phải mép khuông) theo thứ tự so với chiều đọc nhạc:
   1 trên-trái → 2 trên-phải → 3 dưới-phải → 4 dưới-trái.
   - Kính lúp hiện cạnh con trỏ để bấm chính xác.
   - Kéo một điểm để chỉnh lại. Phím `Z` xoá điểm cuối, `Enter` sang ảnh sau.
   - Góc bị khuất hoặc nằm ngoài ảnh: bấm vào vị trí ước lượng trong vùng xám quanh ảnh, rồi bấm `F` để đánh dấu "khó".
   - Tiến độ tự lưu trong trình duyệt, nên thầy có thể làm làm nhiều lần.
4. Xong 40 ảnh, bấm **Tải corners_manual.csv**, rồi chép file vào `annot/` và gửi cho mình.
