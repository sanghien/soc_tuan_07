# AHB-Lite: pha địa chỉ/dữ liệu chồng lấn, INCR4, chu kỳ chờ HREADY = 0 — guide

Trạng thái: `đã kiểm chứng` bằng Verilator 5.028 (2026-10-26; chạy lại 2026-10-27 với môi trường conda mới và `_deps` kéo từ GitHub, mục 4). Hướng dẫn cho sinh viên, từng lệnh: [`../HUONG-DAN-SV.md`](../HUONG-DAN-SV.md).

## 1. Mục tiêu / Objective

Buổi 7, phần AMBA 3 AHB-Lite. Đo trên RTL của bộ học liệu Arm:

- pha địa chỉ của transfer N+1 chồng lên pha dữ liệu của transfer N;
- burst INCR4 (`HTRANS` NONSEQ → SEQ);
- slave kéo `HREADYOUT` = 0 làm kéo dài pha dữ liệu, đồng thời giữ nguyên pha địa chỉ kế tiếp.

RTL:

| Thành phần | Nguồn | File trong zip |
|---|---|---|
| Bộ giải mã địa chỉ | Arm Introduction to SoC Design Education Kit, Module04 Lab01, `lab_files.zip` (sha256 `6ba4c434…947680f5`) | `lab_files/FPGA/AHB_BUS/AHBDCD.v` |
| Bộ chọn phản hồi | như trên | `lab_files/FPGA/AHB_BUS/AHBMUX.v` |
| Slave bộ nhớ (S0, 0x0000_0000) | như trên | `lab_files/FPGA/AHB_BRAM/AHB2BRAM.v` (module `AHB2MEM`, `MEMWIDTH` = 12) |

Bản quyền:

- Mã trong bộ kit thuộc Arm và dùng theo "Arm Education End User Licence Agreement" (chỉ cho mục đích giáo dục phi thương mại). Repo không chứa bản sao.
- Biến `KIT_ZIP` của Makefile trỏ tới zip trong `07-References/_library/` (symlink tới Drive). Mỗi lần chạy, zip được giải nén vào `run_*/kit/` (gitignored).

Phần viết trong testbench `tb_ahb_lite.sv`:

- master AHB-Lite: hàng đợi transfer, cập nhật pha địa chỉ khi `HREADY` = 1, `HWDATA` xuất ở chu kỳ sau pha địa chỉ;
- slave S1 (0x5000_0000): giữ `HREADYOUT` = 0 trong `cfg_wait` chu kỳ đầu của mỗi pha dữ liệu.

## 2. Công cụ / Tools

| Công cụ | Phiên bản | Cài đặt |
|---|---|---|
| Verilator | 5.028 2024-08-21 (conda-forge) | Môi trường conda `et5340`: `conda create -n et5340 -c conda-forge --override-channels verilator=5.028 make git unzip gtkwave` (gói kéo theo g++) |
| GTKWave | 3.3.121 (conda-forge) | Cùng môi trường |
| Mã nguồn bên thứ ba | xem mục 1 | `bash ../fetch-deps.sh` → `../_deps/` (không commit) |

## 3. Chạy / Run

```bash
cd 04-Vi-du/tuan-07/ahb-lite-incr
make sim                         # Verilator
make sim KIT_ZIP=/đường/dẫn/lab_files.zip   # nếu không dùng ../fetch-deps.sh
make wave
make clean                       # chuyển run_*/ vào _archive/ cục bộ
```

Điều kiện chạy:

- clock 10 ns; reset 3 chu kỳ; `HSIZE` = 2 (word); bộ nhớ S0 nạp `code.hex` của kit (`$readmemh` trong `AHB2BRAM.v`). Ví dụ chỉ đọc lại các ô đã ghi.

Đầu ra:

- `run_<YYYYMMDD_HHMM>/`: `sim.log`, `build.log`, `ahb_lite.vcd`, `kit/` (mã Arm đã giải nén), `kit_zip.sha256`;
- `waves/ahb_lite.csv` (được commit): chu kỳ 4–49, gồm A1–A5. `cycle` là số thứ tự cạnh lên, giá trị lấy mẫu ngay trước cạnh đó. Cột `addr_phase`/`data_phase` ghi transfer đang ở pha địa chỉ/pha dữ liệu trong chu kỳ đó.

## 4. Bản ghi kiểm chứng / Verification record

| Ngày chạy | Commit repo | Lệnh | Log | Kết quả |
|---|---|---|---|---|
| 2026-10-26 | `e878312` (+ thay đổi chưa commit trong thư mục này) | `make sim` (Verilator 5.028) | `run_20261026_2229/sim.log` | PASS, 18 transfer, 0 mismatch |
| 2026-10-27 | `e878312` (+ thay đổi chưa commit) | Môi trường conda mới, `_deps` kéo từ GitHub: `bash ../fetch-deps.sh`; `make sim RUN_DIR=run_20261027` | `run_20261027/sim.log` | PASS; log và CSV trùng từng dòng với `run_20261026_2229/` |

Kiểm tra:

- địa chỉ beat k của INCR4 = start + 4k;
- độ dài pha dữ liệu = 1 + số chu kỳ chờ;
- `HRDATA` đọc lại khớp dữ liệu đã ghi;
- nội dung `uAHB2RAM.memory[0x40..0x43]` sau A1 khớp dữ liệu ghi.

## 5. Phân tích kết quả / Result analysis

Kết quả (`run_20261026_2229/sim.log`, `waves/ahb_lite.csv`):

| Transfer | Slave, chờ | Pha địa chỉ (chu kỳ) | Pha dữ liệu (chu kỳ) |
|---|---|---|---|
| A1 INCR4 ghi 0x100–0x10C | S0, 0 | 5, 6, 7, 8 | 6, 7, 8, 9 |
| A2 INCR4 đọc 0x100–0x10C | S0, 0 | 12, 13, 14, 15 | 13, 14, 15, 16; `HRDATA` = 0xA1000000…0xA1000003 |
| A3 INCR4 ghi 0x5000_0040–4C | S1, 1 | 19; 20–21; 22–23; 24–25 | 20–21; 22–23; 24–25; 26–27 |
| A4 INCR4 đọc 0x5000_0040–4C | S1, 2 | 30; 31–33; 34–36; 37–39 | 31–33; 34–36; 37–39; 40–42 |
| A5a ghi đơn S0 0x200, rồi A5b đọc đơn S1 0x5000_0080 | S0 0 / S1 1 | 45 / 46 | 46 / 47–48 |

So với đặc tả AMBA 3 AHB-Lite (IHI 0033):

- Mỗi transfer có pha địa chỉ 1 chu kỳ và pha dữ liệu ≥ 1 chu kỳ; pha địa chỉ của transfer kế tiếp diễn ra cùng chu kỳ với pha dữ liệu của transfer hiện tại.
  - INCR4 không chờ (A1, A2): 4 transfer trong 5 chu kỳ (5–9 và 12–16), tức 1 chu kỳ khởi động thêm 1 transfer mỗi chu kỳ.
  - CSV chu kỳ 6–8: `HADDR` = 0x104/0x108/0x10C trong khi `HWDATA` = 0xA1000000/1/2.
- `HTRANS` = NONSEQ (2) ở beat 0, SEQ (3) ở beat 1–3; `HBURST` = INCR4 (3); `HADDR` tăng 4 mỗi beat.
- `HREADY` = 0 kéo dài pha dữ liệu và giữ nguyên tín hiệu pha địa chỉ đang chờ: A3 chu kỳ 20–21, `HADDR` = 0x5000_0044 trong 2 chu kỳ.
  - Với w chu kỳ chờ mỗi beat, INCR4 chiếm 1 + 4(1 + w) chu kỳ: 9 (A3, w = 1) và 13 (A4, w = 2).
- `HWDATA` giữ ổn định trong suốt pha dữ liệu kéo dài (A3 chu kỳ 20–21: 0xA3000000).
- Đọc: `HRDATA` chỉ hợp lệ ở chu kỳ cuối của pha dữ liệu (`HREADY` = 1). A4 chu kỳ 31–33: `HRDATA` = 0, 0, 0xA3000000.

Cơ chế trong RTL của kit:

- `AHBDCD.v` dòng 75–81: giải mã `HADDR[31:24]` tổ hợp trong pha địa chỉ (0x00 → S0, 0x50 → S1, còn lại → NOMAP, dòng 70).
- `AHBMUX.v` dòng 85–86: chốt `MUX_SEL` vào `APHASE_MUX_SEL` khi `HREADY` = 1. Dòng 90–92: chọn `HRDATA`/`HREADY` theo slave của pha dữ liệu, không theo slave của pha địa chỉ hiện tại. Nhờ vậy A5a (S0) và A5b (S1) chồng lấn được: chu kỳ 46 có pha dữ liệu S0 và pha địa chỉ S1.
- `AHB2BRAM.v`:
  - dòng 33: `HREADYOUT` = 1 cố định, nên S0 không có chu kỳ chờ;
  - dòng 63: chốt tín hiệu pha địa chỉ khi `HREADY` = 1;
  - dòng 97: ghi trong pha dữ liệu khi `APhase_HTRANS[1]` = 1 (NONSEQ/SEQ);
  - dòng 109: đọc mảng nhớ tại cạnh lên cuối pha địa chỉ, nên `HRDATA` sẵn sàng ở pha dữ liệu 1 chu kỳ.

Giới hạn:

- Master và slave có chu kỳ chờ (S1) là mô hình trong testbench, không phải Cortex-M0 DesignStart.
- Không dùng `HRESP` (kit không có tín hiệu này), BUSY, burst WRAP hay INCR không xác định độ dài.
- Mô phỏng RTL mức chu kỳ.

## 6. Số liệu trích lên slide / Numbers used on slides

| Slide | Số liệu | Nguồn (log ở mục 4) |
|---|---|---|
| Pipeline AHB | INCR4 không chờ: 4 transfer / 5 chu kỳ; pha địa chỉ N+1 trùng pha dữ liệu N | A1, A2; `waves/ahb_lite.csv` chu kỳ 4–16 |
| `HTRANS` | NONSEQ, SEQ, SEQ, SEQ; `HBURST` = INCR4 | CSV chu kỳ 5–8 |
| Chu kỳ chờ | `HREADY` = 0 một chu kỳ mỗi beat → INCR4 9 chu kỳ; hai chu kỳ → 13 chu kỳ | A3, A4; CSV chu kỳ 19–42 |
| Giữ địa chỉ khi chờ | `HADDR` = 0x5000_0044 giữ 2 chu kỳ (20–21) | A3 |
| Đổi slave | pha dữ liệu S0 và pha địa chỉ S1 cùng chu kỳ 46; `AHBMUX` chọn theo slave pha dữ liệu | A5; CSV chu kỳ 45–48 |
