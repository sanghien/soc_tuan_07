# Ví dụ tuần 7 — Mô phỏng giao thức bus AHB-Lite, APB, AXI, TCDM

ET5340 Thiết kế hệ thống trên chip · Buổi 7 · CLO3

## Mục lục

1. [Yêu cầu máy tính](#1-yêu-cầu-máy-tính)
2. [Cài công cụ](#2-cài-công-cụ)
3. [Lấy mã nguồn](#3-lấy-mã-nguồn)
4. [Ví dụ 1 — AHB-Lite: pha địa chỉ, pha dữ liệu, trạng thái chờ](#4-ví-dụ-1--ahb-lite-pha-địa-chỉ-pha-dữ-liệu-trạng-thái-chờ)
5. [Ví dụ 2 — Cầu AXI-Lite → APB của PULPissimo](#5-ví-dụ-2--cầu-axi-lite--apb-của-pulpissimo)
6. [Ví dụ 3 — Burst AXI4: địa chỉ từng beat](#6-ví-dụ-3--burst-axi4-địa-chỉ-từng-beat)
7. [Ví dụ 4 — Cầu TCDM → AXI4 của PULPissimo](#7-ví-dụ-4--cầu-tcdm--axi4-của-pulpissimo)
8. [Xem dạng sóng bằng GTKWave](#8-xem-dạng-sóng-bằng-gtkwave)
9. [Lỗi thường gặp](#9-lỗi-thường-gặp)
10. [Bản ghi kiểm chứng của giảng viên](#10-bản-ghi-kiểm-chứng-của-giảng-viên)

Tài liệu: [1] R. Beuchat, F. Depraz, A. Guerrieri, and S. Kashani, *Fundamentals of System-on-Chip Design on Arm Cortex-M Microcontrollers*, Arm Education Media, 2021, ch. 5; [4] Arm, *AMBA AXI and ACE Protocol Specification* (IHI 0022), *AMBA 3 AHB-Lite* (IHI 0033), *AMBA APB* (IHI 0024), tải tại developer.arm.com; [10] pulp-platform, `axi` v0.39.3, `common_cells` v1.35.0, github.com/pulp-platform.

---

## 1. Yêu cầu máy tính

| Hạng mục | Yêu cầu |
|---|---|
| Hệ điều hành | Linux x86_64 (Ubuntu 22.04 trở lên) hoặc Windows 10/11 với WSL2 Ubuntu |
| Dung lượng trống | 3 GB (môi trường conda khoảng 1,5 GB, mã nguồn khoảng 50 MB) |
| Mạng | Truy cập github.com và conda-forge |
| Thời gian | Cài đặt 10–15 phút; mỗi ví dụ biên dịch và chạy dưới 15 giây |

Quy trình đã chạy trên Ubuntu 26.04 x86_64. macOS chưa được kiểm chứng.

## 2. Cài công cụ

Công cụ dùng trong các ví dụ: Verilator 5.028 (biên dịch SystemVerilog thành chương trình C++ và mô phỏng theo chu kỳ), GNU Make, Git, unzip, GTKWave (xem dạng sóng). Tất cả cài từ conda-forge vào một môi trường riêng, không cần quyền `sudo`.

**Bước 2.1.** Tải bộ cài Miniforge (bỏ qua nếu máy đã có `conda`):

```bash
wget https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-Linux-x86_64.sh
```

**Bước 2.2.** Cài Miniforge vào thư mục `~/miniforge3`:

```bash
bash Miniforge3-Linux-x86_64.sh -b -p $HOME/miniforge3
```

**Bước 2.3.** Nạp lệnh `conda` vào phiên terminal hiện tại:

```bash
source $HOME/miniforge3/etc/profile.d/conda.sh
```

**Bước 2.4.** Tạo môi trường `et5340` với đúng phiên bản Verilator của bản ghi kiểm chứng:

```bash
conda create -y -n et5340 -c conda-forge --override-channels verilator=5.028 make git unzip gtkwave
```

**Bước 2.5.** Kích hoạt môi trường (lặp lại bước 2.3 và 2.5 mỗi lần mở terminal mới):

```bash
conda activate et5340
```

**Bước 2.6.** Kiểm tra phiên bản:

```bash
verilator --version
```

Kết quả đúng: `Verilator 5.028 2024-08-21 rev conda-forge build 0`. Phiên bản khác có thể biên dịch được nhưng số chu kỳ in ra không bảo đảm trùng với bảng kỳ vọng.

## 3. Lấy mã nguồn

**Bước 3.1.** Tải file `ET5340-Tuan07-ViDu-Bus.zip` từ thư mục Google Drive giảng viên chia sẻ, đặt vào thư mục làm việc, rồi giải nén:

```bash
unzip ET5340-Tuan07-ViDu-Bus.zip
```

Kết quả: thư mục `ET5340-SoC/04-Vi-du/tuan-07/`.

**Bước 3.2.** Vào thư mục ví dụ tuần 7:

```bash
cd ET5340-SoC/04-Vi-du/tuan-07
```

**Bước 3.3.** Kéo mã nguồn bên thứ ba đúng commit ghim vào `_deps/`:

```bash
bash fetch-deps.sh
```

Kết quả đúng (3 dòng commit, rồi dòng `Xong`):

```text
axi: 9402c8a
common_cells: 0d67563
Introduction-to-SoC-Design-Education-Kit: 54ca0bd
Xong: _deps/
```

| Thư mục trong `_deps/` | Nguồn | Dùng cho |
|---|---|---|
| `axi` | pulp-platform/axi v0.39.3, commit `9402c8a`, giấy phép Solderpad 0.51 | Ví dụ 2, 3, 4 |
| `common_cells` | pulp-platform/common_cells v1.35.0, commit `0d67563` | Ví dụ 2, 4 |
| `Introduction-to-SoC-Design-Education-Kit` | arm-university, commit `54ca0bd`, chỉ lấy `lab_files.zip` của Module 4; giấy phép Arm EULA giáo dục, không phân phối lại | Ví dụ 1 |

Mỗi ví dụ có cấu trúc giống nhau: một testbench `tb_*.sv`, một `Makefile`, một `guide.md` (bản ghi của giảng viên). Lệnh `make sim RUN_DIR=run_sv` tạo thư mục `run_sv/` chứa log biên dịch `build*.log`, log mô phỏng `sim*.log`, dạng sóng `*.vcd` và bảng giá trị theo chu kỳ `*.csv`. Testbench tự so kết quả với giá trị kỳ vọng, in dòng `SUMMARY` (số giao dịch, số mismatch) và dòng cuối `PASS` hoặc `FAIL`.

Quy ước đếm chu kỳ trong mọi log: `@N` là chỉ số sườn lên thứ N của xung nhịp; tín hiệu được lấy mẫu ngay trước sườn lên đó.

---

## 4. Ví dụ 1 — AHB-Lite: pha địa chỉ, pha dữ liệu, trạng thái chờ

| Mục | Nội dung |
|---|---|
| Mục tiêu | Đo số chu kỳ của burst INCR4 trên AHB-Lite khi subordinate không chờ, chờ 1 và chờ 2 chu kỳ mỗi beat |
| Mục đích | Kiểm chứng trên RTL thật hai tính chất ở [1, mục 5.3.1.1, 5.3.1.4]: pha địa chỉ của giao dịch sau chồng pha dữ liệu của giao dịch trước; `HREADY` = 0 kéo dài pha dữ liệu và giữ pha địa chỉ kế tiếp |
| RTL được đo | `AHBDCD.v` (bộ giải mã), `AHBMUX.v` (MUX đáp ứng), `AHB2BRAM.v` (subordinate S0) trong kit Arm; subordinate S1 có trạng thái chờ và manager viết trong `tb_ahb_lite.sv` |
| Đại lượng cần đo | (1) Chu kỳ bắt đầu và kết thúc của pha địa chỉ, pha dữ liệu từng beat; (2) số chu kỳ pha dữ liệu mỗi beat; (3) tổng số chu kỳ của burst INCR4; (4) `HTRANS`, `HBURST` từng beat |
| Công cụ đo | Bộ đếm chu kỳ trong testbench (in dòng `XFER`), bảng `run_sv/ahb_lite.csv`, GTKWave |
| Phương pháp đo | Testbench ghi nhận pha địa chỉ khi `HTRANS` = NONSEQ/SEQ và `HREADY` = 1 tại sườn lên; pha dữ liệu kết thúc ở sườn lên đầu tiên có `HREADY` = 1 sau pha địa chỉ. Tổng chu kỳ của burst = (chu kỳ cuối pha dữ liệu beat 3) − (chu kỳ đầu pha địa chỉ beat 0) + 1 |

**Bước 4.1.** Vào thư mục ví dụ:

```bash
cd ahb-lite-incr
```

**Bước 4.2.** Biên dịch và chạy:

```bash
make sim RUN_DIR=run_sv
```

Kết quả đúng: dòng cuối `PASS`.

**Bước 4.3.** Xem số đo từng beat:

```bash
grep '^XFER' run_sv/sim.log
```

**Bước 4.4.** Xem dòng tổng kết:

```bash
grep '^SUMMARY' run_sv/sim.log
```

**Kỳ vọng kết quả phép đo**

Gọi N là số beat, w là số chu kỳ chờ mỗi beat. Theo [1, hình 5.6, 5.13], burst chiếm 1 + N·(1 + w) chu kỳ: một chu kỳ pha địa chỉ của beat đầu, sau đó mỗi beat một pha dữ liệu dài 1 + w chu kỳ.

| Burst trong log | w | Pha dữ liệu mỗi beat | Tổng chu kỳ theo công thức | Đo được (chu kỳ đầu..cuối) |
|---|---|---|---|---|
| `A1 INCR4 W S0` | 0 | 1 | 5 | 5..9 |
| `A2 INCR4 R S0` | 0 | 1 | 5 | 12..16 |
| `A3 INCR4 W S1 wait1` | 1 | 2 | 9 | 19..27 |
| `A4 INCR4 R S1 wait2` | 2 | 3 | 13 | 30..42 |

Các điểm cần kiểm tra trên log:
- Beat n + 1 có `A-phase` trùng `D-phase` của beat n (ví dụ A1: beat 1 có `A-phase@6..6`, beat 0 có `D-phase@6..6`).
- Ở A3, pha địa chỉ của beat 1 kéo dài 2 chu kỳ (`A-phase@20..21`), vì `HREADY` = 0 ở chu kỳ 20.
- `A5a`/`A5b`: pha dữ liệu của S0 (chu kỳ 46) trùng pha địa chỉ của S1 (chu kỳ 46); hai giao dịch tới hai subordinate khác nhau vẫn chồng lấn.
- `SUMMARY transfers=18 mismatches=0`.

---

## 5. Ví dụ 2 — Cầu AXI-Lite → APB của PULPissimo

| Mục | Nội dung |
|---|---|
| Mục tiêu | Đo số chu kỳ SETUP, ACCESS của mỗi giao dịch APB và độ trễ từ bắt tay AXI-Lite tới đáp ứng; kiểm tra mã đáp ứng khi `PSLVERR` = 1 và khi địa chỉ không thuộc bản đồ |
| Mục đích | So máy trạng thái APB của [1, hình 5.19, 5.20, 5.23] với RTL `axi_lite_to_apb` dùng trong PULPissimo; xác định phần độ trễ do thanh ghi pipeline của cầu |
| RTL được đo | `_deps/axi/src/axi_lite_to_apb.sv`, 11 target APB với bản đồ địa chỉ của PULPissimo (`soc_peripherals.sv`); target APB có `PREADY`, `PSLVERR` điều khiển được viết trong testbench |
| Đại lượng cần đo | (1) `n_setup`: số chu kỳ PSEL = 1, PENABLE = 0; (2) `n_access`: số chu kỳ PSEL = PENABLE = 1; (3) `lat(hs->resp)`: số chu kỳ từ bắt tay AW/AR tới bắt tay B/R; (4) `resp`: mã đáp ứng AXI (0 OKAY, 2 SLVERR, 3 DECERR); (5) `paddr` |
| Công cụ đo | Bộ đếm chu kỳ trong testbench (dòng `TXN`), `run_sv/apb_pipe11.csv`, GTKWave |
| Phương pháp đo | Chạy cùng testbench với hai cấu hình của cầu: `pipe11` (`PipeReq` = `PipeResp` = 1, như PULPissimo) và `pipe00` (không thanh ghi pipeline). Hiệu số độ trễ giữa hai cấu hình là phần do thanh ghi pipeline |

**Bước 5.1.** Từ `ahb-lite-incr`, chuyển sang thư mục ví dụ:

```bash
cd ../apb-axi-lite-to-apb
```

**Bước 5.2.** Biên dịch và chạy cả hai cấu hình:

```bash
make sim RUN_DIR=run_sv
```

Kết quả đúng: hai dòng `== pipe11: ... PASS`, `== pipe00: ... PASS`, dòng cuối `PASS`.

**Bước 5.3.** Xem 9 giao dịch định hướng của cấu hình PULPissimo kèm mã đáp ứng:

```bash
grep -A1 '^TXN T' run_sv/sim_pipe11.log
```

**Bước 5.4.** Xem cùng 9 giao dịch ở cấu hình không pipeline:

```bash
grep '^TXN T' run_sv/sim_pipe00.log
```

**Kỳ vọng kết quả phép đo**

Theo [1, tr. 292–295]: giao dịch APB gồm SETUP 1 chu kỳ và ACCESS 1 + w chu kỳ, w là số chu kỳ `PREADY` = 0; `PSLVERR` chỉ có nghĩa ở chu kỳ cuối của ACCESS. Theo RTL (`axi_lite_to_apb.sv` dòng 289–291, 313–322, 342–348): `PSLVERR` = 1 cho SLVERR; địa chỉ ngoài bản đồ cho DECERR và không bật PSEL.

| Giao dịch | `n_setup` | `n_access` | `lat` pipe11 | `lat` pipe00 | `resp` |
|---|---|---|---|---|---|
| `T1 write GPIO` | 1 | 1 | 3 | 1 | — |
| `T3 write SOC_CTRL wait=1` | 1 | 2 | 4 | 2 | — |
| `T4 read SOC_CTRL wait=1` | 1 | 2 | 4 | — | 0 (OKAY) |
| `T5 read TIMER pslverr` | 1 | 1 | 3 | — | 2 (SLVERR) |
| `T7 read unmapped` | 0 | 0 | 2 | 0 | 3 (DECERR), `rdata=dea110c8` |
| `T9 read CHIP_CTRL top` | 1 | 1 | 3 | — | 0, `paddr=1a13fffc` |

Các điểm cần kiểm tra:
- `n_access` = 1 + w; độ trễ tăng đúng w chu kỳ.
- Hiệu `lat` giữa pipe11 và pipe00 bằng 2 chu kỳ: một thanh ghi phía yêu cầu, một thanh ghi phía đáp ứng.
- `paddr=1a13fffc`: `PADDR` mang đủ 32 bit; target tự cắt bit thấp.
- `SUMMARY transactions=55 mismatches=0` ở cả hai log.

---

## 6. Ví dụ 3 — Burst AXI4: địa chỉ từng beat

| Mục | Nội dung |
|---|---|
| Mục tiêu | Đo địa chỉ từng beat của burst FIXED, INCR, WRAP và byte strobe của beat đầu khi địa chỉ không thẳng hàng |
| Mục đích | Kiểm chứng [1, mục 5.4.7] và công thức địa chỉ beat của đặc tả AXI [4, mục A3.4.2] trên hàm `axi_pkg::beat_addr` của thư viện AXI dùng trong PULPissimo |
| RTL được đo | `_deps/axi/src/axi_pkg.sv` (`beat_addr`, `wrap_boundary`), `_deps/axi/src/axi_sim_mem.sv` (bộ nhớ AXI4 mô phỏng); manager AXI4 viết trong testbench |
| Đại lượng cần đo | (1) `rtl_addr`: địa chỉ mà `axi_sim_mem` ghi/đọc ở mỗi beat; (2) `axi_pkg::beat_addr`; (3) `spec`: địa chỉ tính theo công thức của đặc tả, viết độc lập trong testbench; (4) `strb`; (5) chu kỳ bắt tay AW, W, B, AR, R |
| Công cụ đo | Testbench (dòng `BURST`, `beat`), `run_sv/axi_burst.csv`, GTKWave |
| Phương pháp đo | 38 burst: 11 burst định hướng (W1–W5, R1–R5, R3b) và 27 burst quét (WRAP2, WRAP4, WRAP8, WRAP16 với các độ lệch địa chỉ đầu khác nhau; INCR 1 tới 16 beat). Mỗi beat so ba giá trị địa chỉ; dữ liệu đọc so với dữ liệu đã ghi |

**Bước 6.1.** Chuyển sang thư mục ví dụ:

```bash
cd ../axi-burst
```

**Bước 6.2.** Biên dịch và chạy:

```bash
make sim RUN_DIR=run_sv
```

Kết quả đúng: dòng cuối `PASS`. Makefile tạo bản dẫn xuất `run_sv/axi_sim_mem_vlt.sv` (sửa dòng 117–118, khác biệt ghi trong `run_sv/axi_sim_mem_vlt.diff`) vì Verilator 5.028 báo lỗi nội bộ ở dòng khởi tạo mảng kết hợp của file gốc.

**Bước 6.3.** Xem 11 burst định hướng:

```bash
grep -A4 '^BURST [WR][0-9]' run_sv/sim.log
```

**Bước 6.4.** Xem dòng tổng kết:

```bash
grep '^SUMMARY' run_sv/sim.log
```

**Kỳ vọng kết quả phép đo**

Công thức, với kích thước beat 4 byte và địa chỉ đầu A:
- INCR: beat i có địa chỉ ⌊A/4⌋·4 + 4i, riêng beat 0 giữ A.
- WRAP với N beat: biên khối B = ⌊A/(4N)⌋·4N; địa chỉ tăng 4, khi chạm B + 4N thì quay về B.
- FIXED: mọi beat dùng A.

| Burst | Địa chỉ đầu | Địa chỉ 4 beat kỳ vọng | `strb` beat 0 |
|---|---|---|---|
| `W2 INCR4` | 0x2000 | 0x2000, 0x2004, 0x2008, 0x200C | 1111 |
| `W3 WRAP4` | 0x300C | 0x300C, 0x3000, 0x3004, 0x3008 | 1111 |
| `W4 FIXED4` | 0x4000 | 0x4000, 0x4000, 0x4000, 0x4000 | 1111 |
| `W5 INCR4` không thẳng hàng | 0x5006 | 0x5006, 0x5008, 0x500C, 0x5010 | 1100 |

Các điểm cần kiểm tra:
- Mỗi dòng `beat` có `rtl_addr` = `axi_pkg::beat_addr` = `spec`.
- Định thời của `W2`: `AW@15`, `W@16,17,18,19`, `B@21`: một địa chỉ cho cả burst, bốn beat dữ liệu liên tiếp, một đáp ứng B. Định thời của `R2`: `AR@60`, `R@61,62,63,64`. Khoảng cách giữa W cuối và B phụ thuộc mô hình `axi_sim_mem`, không phải đặc tả.
- `SUMMARY bursts=38 beats=274 mismatches=0`.

---

## 7. Ví dụ 4 — Cầu TCDM → AXI4 của PULPissimo

| Mục | Nội dung |
|---|---|
| Mục tiêu | Đo số giao dịch AXI sinh ra từ các yêu cầu TCDM, độ dài burst, số yêu cầu đang chờ tối đa, và độ trễ `req` → `gnt`, `req` → `r_valid` |
| Mục đích | Kiểm chứng tham số của cầu `axi_from_mem` trong `soc_interconnect.sv` của PULPissimo (`MaxRequests` = 2): mỗi yêu cầu TCDM thành một giao dịch AXI một beat, FIXED; cầu không dùng burst của AXI |
| RTL được đo | `_deps/axi/src/axi_from_mem.sv`, `axi_lite_from_mem.sv`, `axi_lite_to_axi.sv`; subordinate AXI có độ trễ và backpressure điều khiển được viết trong testbench |
| Đại lượng cần đo | (1) `req@`, `gnt@`, `rvalid@` của từng yêu cầu; (2) `req->rvalid`; (3) `err`; (4) số AR, AW, W; (5) `non_single_beat`: số giao dịch có `len` ≠ 0; (6) `max_outstanding` |
| Công cụ đo | Testbench (dòng `REQ`, `SUMMARY`), `run_sv/axi_from_mem.csv`, GTKWave |
| Phương pháp đo | 10 yêu cầu định hướng (D1–D6) với độ trễ subordinate 1 hoặc 4 chu kỳ, `ar_ready` = 0 hai chu kỳ, `w_ready` = 0 một chu kỳ, đáp ứng SLVERR và DECERR; sau đó 400 yêu cầu với độ trễ và `ready` ngẫu nhiên (SEED = 1). Monitor đếm mọi bắt tay AR, AW, W và kiểm tra `len`, `burst` |

**Bước 7.1.** Chuyển sang thư mục ví dụ:

```bash
cd ../tcdm-axi-from-mem
```

**Bước 7.2.** Biên dịch và chạy:

```bash
make sim RUN_DIR=run_sv
```

Kết quả đúng: dòng cuối `PASS`.

**Bước 7.3.** Xem các yêu cầu định hướng:

```bash
grep '^REQ' run_sv/sim.log
```

**Bước 7.4.** Xem dòng tổng kết:

```bash
grep '^SUMMARY' run_sv/sim.log
```

**Kỳ vọng kết quả phép đo**

Theo RTL: `axi_lite_to_axi.sv` dòng 39–54 gán `burst` = FIXED, `last` = 1 và để `len` = 0 (giá trị `default`); FIFO trong `axi_lite_from_mem.sv` sâu `MaxRequests` = 2.

| Yêu cầu | Điều kiện | `req@` | `gnt@` | `rvalid@` | `req->rvalid` | `err` |
|---|---|---|---|---|---|---|
| `D1 read lat1` | subordinate trễ 1 | 7 | 7 | 8 | 1 | 0 |
| `D3 read ar_ready=0 x2` | `ar_ready` = 0 hai chu kỳ | 22 | 24 | 25 | 3 | 0 |
| `D4 write w_ready=0 x1` | `w_ready` = 0 một chu kỳ | 29 | 30 | 31 | 2 | 0 |
| `D5 read#1 lat4` | subordinate trễ 4 | 35 | 35 | 39 | 4 | 0 |
| `D5 read#2 lat4` | như trên | 36 | 36 | 40 | 4 | 0 |
| `D5 read#3 lat4` | đã có 2 yêu cầu chờ | 37 | 40 | 44 | 7 | 0 |
| `D6 read SLVERR` | subordinate trả SLVERR | 48 | 48 | 49 | 1 | 1 |
| `D6 write DECERR` | subordinate trả DECERR | 53 | 53 | 54 | 1 | 1 |

Các điểm cần kiểm tra:
- Khi không có backpressure, `gnt` cùng chu kỳ với `req`, và `req->rvalid` bằng độ trễ của subordinate: cầu không thêm chu kỳ.
- `D5 read#3`: `gnt` chậm 3 chu kỳ (37 → 40) vì FIFO đã chứa 2 yêu cầu; `gnt@40` đến ngay sau `rvalid@39` của yêu cầu #1.
- `SUMMARY mem_requests=410 axi_ar=214 axi_aw=196 axi_w=196 non_single_beat=0 max_outstanding=2 responses=410 mismatches=0`: số AR + AW bằng số yêu cầu, không có giao dịch nhiều beat.

---

## 8. Xem dạng sóng bằng GTKWave

**Bước 8.1.** Trong thư mục của một ví dụ, mở VCD của lần chạy gần nhất:

```bash
make wave
```

Ví dụ 2 mở `pipe11.vcd`. Mở cấu hình kia bằng lệnh:

```bash
gtkwave run_sv/pipe00.vcd &
```

**Bước 8.2.** Trong GTKWave: chọn module testbench ở khung SST bên trái, chọn tín hiệu, bấm `Append`. Đặt hai marker (chuột trái, chuột giữa) tại hai sườn lên; khoảng cách hiển thị ở thanh trên chia cho chu kỳ xung nhịp là số chu kỳ.

| Ví dụ | Tín hiệu nên thêm (scope `tb_*`) |
|---|---|
| 1 AHB-Lite | `HCLK`, `HADDR`, `HTRANS`, `HBURST`, `HWRITE`, `HWDATA`, `HRDATA`, `HREADY`, `HSEL_S0`, `HSEL_S1` |
| 2 APB | `clk`, `psel_vec`, `penable`, `pwrite`, `pready`, `pslverr`, `paddr`, `prdata` |
| 3 AXI burst | `clk`, `mon_w_valid`, `mon_w_addr`, `mon_w_last`, `mon_r_valid`, `mon_r_addr`, `mon_r_last` |
| 4 TCDM → AXI | `clk`, `mem_req`, `mem_gnt`, `mem_addr`, `mem_rsp_valid`, `mem_rsp_error` |

Các kênh AXI ở ví dụ 2, 3, 4 được dump dạng struct đóng gói (`axi_req`, `axi_resp`, `req`, `rsp`); GTKWave hiển thị mỗi struct thành một vector. Từng trường (`aw_valid`, `aw_len`, `w_strb`, `ar_ready`…) có cột riêng trong file CSV của ví dụ.

Đọc bảng CSV theo chu kỳ, mỗi dòng một sườn lên (dùng được cả khi không có giao diện đồ hoạ):

```bash
column -s, -t run_sv/ahb_lite.csv | head -20
```

Tên file CSV của từng ví dụ: `ahb_lite.csv`, `apb_pipe11.csv`, `axi_burst.csv`, `axi_from_mem.csv`.

## 9. Lỗi thường gặp

| Thông báo | Nguyên nhân | Cách xử lý |
|---|---|---|
| `Thiếu mã nguồn trong .../_deps` hoặc `Thiếu .../lab_files.zip` | Chưa chạy bước 3.3 | `bash ../fetch-deps.sh` |
| `verilator: command not found` | Chưa kích hoạt môi trường | Bước 2.3 và 2.5 |
| `fatal: unable to access 'https://github.com/...'` | Không truy cập được GitHub | Kiểm tra mạng, proxy; chạy lại bước 3.3 |
| Dòng cuối `FAIL` | Phiên bản Verilator khác 5.028, hoặc testbench đã bị sửa | `verilator --version`; xem dòng `MISMATCH` trong `run_sv/sim*.log` |
| `gtkwave: cannot open display` | Không có giao diện đồ hoạ | Đọc CSV theo bước 8.2 |

Chạy lại một ví dụ với tên thư mục mới để giữ kết quả cũ: `make sim RUN_DIR=run_sv2`. Lệnh `make clean` chuyển các thư mục `run_*` vào `_archive/`, không xoá.

## 10. Bản ghi kiểm chứng của giảng viên

| Mục | Giá trị |
|---|---|
| Ngày chạy | 27/10/2026 |
| Máy | Ubuntu 26.04 x86_64 |
| Công cụ | Verilator 5.028 (conda-forge, build 0), môi trường tạo bằng lệnh ở bước 2.4 |
| Mã nguồn bên thứ ba | `fetch-deps.sh` kéo từ GitHub: axi `9402c8a`, common_cells `0d67563`, kit Arm `54ca0bd` |
| Lệnh | Bước 3.3, sau đó `make sim RUN_DIR=run_sv` trong từng thư mục ví dụ, trên bản sao sạch chỉ gồm các file của bản nén `ET5340-Tuan07-ViDu-Bus.zip` |
| Kết quả | 4/4 PASS; `sim*.log` và `*.csv` trùng từng dòng với lần chạy ghi trong `guide.md` của từng ví dụ (`run_20261026_2229/`), trừ dòng thống kê thời gian chạy của Verilator. Lần chạy trong repo: `<ví dụ>/run_20261027/` |

| Ví dụ | `SUMMARY` |
|---|---|
| 1 `ahb-lite-incr` | `transfers=18 mismatches=0` |
| 2 `apb-axi-lite-to-apb` | `transactions=55 mismatches=0` (pipe11 và pipe00) |
| 3 `axi-burst` | `bursts=38 beats=274 mismatches=0` |
| 4 `tcdm-axi-from-mem` | `mem_requests=410 axi_ar=214 axi_aw=196 axi_w=196 non_single_beat=0 max_outstanding=2 responses=410 mismatches=0` |
