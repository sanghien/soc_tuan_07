# Burst AXI4: FIXED, INCR, WRAP trên axi_sim_mem — guide

Trạng thái: `đã kiểm chứng` bằng Verilator 5.028 (2026-10-26; chạy lại 2026-10-27 với môi trường conda mới và `_deps` kéo từ GitHub, mục 4). Hướng dẫn cho sinh viên, từng lệnh: [`../HUONG-DAN-SV.md`](../HUONG-DAN-SV.md).

## 1. Mục tiêu / Objective

Buổi 7, phần AXI4 burst. Ví dụ ghi và đọc burst 1 beat, INCR4, WRAP4, FIXED4 và INCR4 bắt đầu không căn lề. Địa chỉ từng beat do mô hình bộ nhớ tính bằng `axi_pkg::beat_addr` của pulp-platform/axi, được so với công thức của đặc tả AXI (ARM IHI 0022, mục A3.4.2 "Burst address"). Công thức này được cài đặt độc lập trong testbench (`spec_addr`).

RTL ghim:

| Thành phần | Phiên bản | Commit | File |
|---|---|---|---|
| pulp-platform/axi | v0.39.3 | `9402c8a` | `src/axi_pkg.sv` (`aligned_addr` dòng 126, `wrap_boundary` dòng 134, `beat_addr` dòng 166–196), `src/axi_sim_mem.sv` |

`axi_sim_mem` là mô hình hành vi (không tổng hợp được). Số chu kỳ AW→W→B và AR→R trong ví dụ là hành vi của mô hình này, không phải của một slave RTL trong PULPissimo. `axi_pkg::beat_addr` là hàm tổng hợp được; trong repo axi ghim, ngoài `axi_sim_mem` và `axi_test`, hàm này còn được `axi_dw_upsizer.sv` dùng.

Khác với brief ban đầu, ví dụ không dùng driver `axi_test::axi_driver` vì `axi_test.sv` không dịch được bằng Verilator 5.028 (mục 4). Master AXI4 được viết trực tiếp trong testbench: đổi kích thích tại cạnh xuống, xác định handshake tại cạnh lên.

## 2. Công cụ / Tools

| Công cụ | Phiên bản | Cài đặt |
|---|---|---|
| Verilator | 5.028 2024-08-21 (conda-forge) | Môi trường conda `et5340`: `conda create -n et5340 -c conda-forge --override-channels verilator=5.028 make git unzip gtkwave` (gói kéo theo g++) |
| GTKWave | 3.3.121 (conda-forge) | Cùng môi trường |
| Mã nguồn bên thứ ba | xem mục 1 | `bash ../fetch-deps.sh` → `../_deps/` (không commit) |

## 3. Chạy / Run

```bash
cd 04-Vi-du/tuan-07/axi-burst
make sim                 # Verilator
make wave                # gtkwave run_*/axi_burst.vcd
make clean               # chuyển run_*/ vào _archive/ cục bộ
```

Điều kiện chạy:

- clock 10 ns; AXI 32 bit địa chỉ, 32 bit dữ liệu, ID 4 bit; `AxSIZE` = 2 (4 byte/beat); `BREADY`/`RREADY` = 1 trong suốt burst.
- `axi_sim_mem`: `ApplDelay` = 2 ns, `AcqDelay` = 8 ns, `UninitializedData` = "zeros".
- `--timescale 1ns/1ps` gán timescale cho `axi_sim_mem.sv`, vốn không khai báo timescale. Thiếu cờ này, `ApplDelay`/`AcqDelay` truyền từ tb (đơn vị ns) bị hiểu theo đơn vị mặc định của module, làm mô hình chốt AW hai lần.
- Bản dẫn xuất cho Verilator: Verilator 5.028 dừng với `Internal Error ... V3Width.cpp:7074: Node has no type` tại `axi_sim_mem.sv` dòng 117 (`axi_pkg::resp_t rerr[addr_t] = '{default: axi_pkg::RESP_OKAY};`). Makefile tạo `run_*/axi_sim_mem_vlt.sv` bằng `sed`, bỏ phần khởi tạo ở dòng 117–118. Diff lưu ở `run_*/axi_sim_mem_vlt.diff` (đúng 2 dòng thay đổi). Trong Verilator (kiểu 2 trạng thái), đọc khoá chưa tồn tại trả 0 = `RESP_OKAY`, cùng giá trị với khởi tạo gốc. Repo không chứa bản sao mã.
- Địa chỉ beat lấy từ biến nội `i_mem.mon_w` / `i_mem.mon_r` (`monitor_t`, `axi_sim_mem.sv` dòng 105–113). Biến được gán từ `axi_pkg::beat_addr` ở dòng 158 (W) và 230 (R). Cổng `mon_*_o` gán bằng `<= #(ApplDelay)` (dòng 317–330) cho giá trị sai trên Verilator 5.028, nên testbench không dùng.

Đầu ra:

- `run_<YYYYMMDD_HHMM>/`: `sim.log`, `build.log`, `axi_burst.vcd` (chỉ 11 burst có hướng W1–W5, R1–R3), `axi_sim_mem_vlt.{sv,diff}`;
- `waves/axi_burst.csv` (được commit): giá trị theo chu kỳ của W1–W5, R1–R3. `cycle` là số thứ tự cạnh lên; giá trị lấy mẫu ngay trước cạnh đó. Cột `mon_w_addr`/`mon_r_addr` là địa chỉ beat do `axi_pkg::beat_addr` tính, hợp lệ khi `mon_w_valid`/`mon_r_valid` = 1.

## 4. Bản ghi kiểm chứng / Verification record

| Ngày chạy | Commit repo | Lệnh | Log | Kết quả |
|---|---|---|---|---|
| 2026-10-26 | `e878312` (+ thay đổi chưa commit trong thư mục này) | `make sim` (Verilator 5.028, SEED=1) | `run_20261026_2229/sim.log` | PASS, 38 burst, 274 beat, 0 mismatch |
| 2026-10-26 | `e878312` | bản tb dùng `axi_test::axi_driver` | `_archive/run_20261026_2215_axi_test_verilator_err/build.log` | Verilator 5.028 không dịch được `axi_test.sv`: `Can't find typedef: 'semaphore'` (dòng 750), `'mailbox'` (dòng 1843), "virtual interface never assigned any actual interface" (dòng 38, 1554, 1717), "Static variable initializer is dependent on automatic variable" (dòng 1040) |
| 2026-10-27 | `e878312` (+ thay đổi chưa commit) | Môi trường conda mới, `_deps` kéo từ GitHub: `bash ../fetch-deps.sh`; `make sim RUN_DIR=run_20261027` | `run_20261027/sim.log` | PASS; log và CSV trùng từng dòng với `run_20261026_2229/` |

Kiểm tra:

- Với mỗi beat ghi, địa chỉ do mô hình tính, giá trị `axi_pkg::beat_addr` gọi trực tiếp và `spec_addr` phải bằng nhau.
- Số beat W đúng `AxLEN + 1`; `BRESP` = OKAY.
- Với mỗi beat đọc: địa chỉ khớp `spec_addr`; `RLAST` chỉ ở beat cuối; dữ liệu khớp (bỏ qua byte ngoài strobe).
- Đọc chéo: sau WRAP4 ghi tại 0x300C, đọc INCR4 tại 0x3000 phải trả beat 1, 2, 3, 0 của WRAP4 (R3b). Sau FIXED4 ghi tại 0x4000, đọc trả dữ liệu của beat cuối cho cả 4 beat (R4).
- Quét: WRAP2/4/8/16 tại 11 địa chỉ bắt đầu khác nhau trong vùng wrap, và INCR1…INCR16.

## 5. Phân tích kết quả / Result analysis

Địa chỉ beat (`run_20261026_2229/sim.log`), `AxSIZE` = 2:

| Burst | `AxADDR` | `AxLEN` | Beat 0 | Beat 1 | Beat 2 | Beat 3 |
|---|---|---|---|---|---|---|
| W1 INCR, 1 beat | 0x1000 | 0 | 0x1000 | – | – | – |
| W2 INCR4 | 0x2000 | 3 | 0x2000 | 0x2004 | 0x2008 | 0x200C |
| W3 WRAP4 | 0x300C | 3 | 0x300C | 0x3000 | 0x3004 | 0x3008 |
| W4 FIXED4 | 0x4000 | 3 | 0x4000 | 0x4000 | 0x4000 | 0x4000 |
| W5 INCR4 không căn lề | 0x5006 | 3 | 0x5006 (WSTRB 1100) | 0x5008 | 0x500C | 0x5010 |

So với đặc tả (IHI 0022, A3.4.2):

- `Aligned_Address = INT(Start_Address / Number_Bytes) × Number_Bytes`.
- INCR: `Address_N = Aligned_Address + (N − 1) × Number_Bytes` với N ≥ 2. W5 bắt đầu ở 0x5006, beat 2 về địa chỉ căn lề 0x5008.
- WRAP: `Wrap_Boundary = INT(Start_Address / (Number_Bytes × Burst_Length)) × (Number_Bytes × Burst_Length)` = 0x3000 cho W3. Khi địa chỉ đạt `Wrap_Boundary + Number_Bytes × Burst_Length` = 0x3010, địa chỉ quay về 0x3000.
- FIXED: mọi beat dùng `Start_Address`.

Cả 274 beat (38 burst) khớp ba nguồn: mô hình, `axi_pkg::beat_addr` và `spec_addr`.

Cơ chế trong `axi_pkg.sv`:

- `beat_addr` (dòng 166–196) trả `aligned_addr(addr, size) + i_beat * num_bytes(size)` (dòng 179) cho INCR/WRAP khi `i_beat` ≠ 0.
- Với WRAP, nếu kết quả ≥ `wrap_boundary + num_bytes × (len + 1)`, hàm trừ `num_bytes × (len + 1)` (dòng 191–192).
- `wrap_boundary` (dòng 134–163) dịch phải rồi dịch trái `size + log2(len + 1)` bit thay cho phép chia và nhân, hợp lệ vì `len + 1` ∈ {2, 4, 8, 16}.
- FIXED và beat 0 trả nguyên `addr` (dòng 174).

Số chu kỳ (hành vi của mô hình `axi_sim_mem`, không phải slave RTL):

| Burst | AW/AR handshake | Beat W/R | B |
|---|---|---|---|
| W1 1 beat | 8 | 9 | 11 |
| W2 INCR4 | 15 | 16, 17, 18, 19 | 21 |
| W3 WRAP4 | 25 | 26–29 | 31 |
| R2 INCR4 | 60 | 61, 62, 63, 64 | – |
| R3 WRAP4 | 68 | 69–72 | – |

- Mô hình bật `WREADY` chỉ khi đã có AW trong hàng đợi (`axi_sim_mem.sv` dòng 149–152). Vì vậy beat W đầu được nhận 1 chu kỳ sau AW, dù master đặt `WVALID` cùng lúc với `AWVALID`.
- B xuất 2 chu kỳ sau beat W cuối (hàng đợi `b_queue`, dòng 199–202).
- R xuất beat đầu 1 chu kỳ sau AR, sau đó mỗi chu kỳ một beat khi `RREADY` = 1 (dòng 224–270).
- Burst N beat chiếm N chu kỳ trên kênh dữ liệu, so với N giao dịch đơn, mỗi giao dịch cần một handshake địa chỉ riêng.

Giới hạn:

- Độ trễ là của mô hình hành vi `axi_sim_mem`, không đại diện cho bộ nhớ hay crossbar của PULPissimo.
- Chỉ dùng `AxSIZE` = độ rộng bus (4 byte); không có narrow transfer; master không chèn chờ, slave không áp lực ngược.
- Burst không vượt biên 4 KB.
- Trên Verilator dùng bản dẫn xuất của `axi_sim_mem.sv` (mục 3).

## 6. Số liệu trích lên slide / Numbers used on slides

| Slide | Số liệu | Nguồn (log ở mục 4) |
|---|---|---|
| INCR4 | 0x2000, 0x2004, 0x2008, 0x200C | `run_20261026_2229/sim.log` W2; `waves/axi_burst.csv` chu kỳ 15–21 |
| WRAP4 | start 0x300C → 0x300C, 0x3000, 0x3004, 0x3008; `Wrap_Boundary` = 0x3000 | W3, R3, R3b; CSV chu kỳ 25–31, 68–72 |
| FIXED4 | 4 beat cùng 0x4000; đọc lại trả dữ liệu beat cuối | W4, R4 |
| INCR không căn lề | 0x5006 (WSTRB 1100), 0x5008, 0x500C, 0x5010 | W5, R5 |
| Công thức `beat_addr` | 274/274 beat khớp đặc tả A3.4.2 | dòng `SUMMARY` |
| Định thời burst | INCR4: AW@15, W@16–19, B@21; AR@60, R@61–64 | W2, R2 |
