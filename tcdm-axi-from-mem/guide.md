# axi_from_mem: cầu TCDM (req/gnt/rvalid) sang AXI4 trong PULPissimo — guide

Trạng thái: `đã kiểm chứng` bằng Verilator 5.028 (2026-10-26; chạy lại 2026-10-27 với môi trường conda mới và `_deps` kéo từ GitHub, mục 4). Hướng dẫn cho sinh viên, từng lệnh: [`../HUONG-DAN-SV.md`](../HUONG-DAN-SV.md).

## 1. Mục tiêu / Objective

Buổi 7, phần giao thức TCDM và chuyển đổi TCDM → AXI trong `soc_interconnect` của PULPissimo. Các điểm cần xác nhận:

- mỗi yêu cầu `req/gnt/rvalid` thành đúng một giao dịch AXI một beat (`AxLEN` = 0, `AxBURST` = FIXED, `WLAST` = 1);
- số chu kỳ từ `req` tới `rvalid`;
- giới hạn `MaxRequests` = 2 yêu cầu đang chờ;
- ánh xạ lỗi AXI sang `mem_rsp_error` (`r_opc`).

RTL ghim:

| Thành phần | Phiên bản | Commit | File |
|---|---|---|---|
| pulp-platform/axi | v0.39.3 | `9402c8a` | `src/axi_from_mem.sv`, `src/axi_lite_from_mem.sv`, `src/axi_lite_to_axi.sv`, `src/axi_pkg.sv` |
| pulp-platform/common_cells | v1.35.0 | `0d67563` | `src/fifo_v3.sv`, `src/cf_math_pkg.sv` |
| pulp_soc (tham số) | v5.0.1 | `bf65372` | `rtl/pulp_soc/soc_interconnect.sv` dòng 252–276 (`i_lint2axi_bridge`), dòng 43 (`AXI_MASTER_ID_WIDTH` = 1) |

Tham số như PULPissimo: `MemAddrWidth` = `AxiAddrWidth` = `DataWidth` = 32, `MaxRequests` = 2, `AxiProt` = 0, cache = 0.

Master TCDM và AXI slave viết trong testbench. Master giữ `req` tới khi có `gnt` và gửi yêu cầu kế tiếp ngay chu kỳ sau. Slave có các tham số:

- `AR/AW/W_READY` cấu hình được;
- R/B hợp lệ sau `cfg_lat` chu kỳ kể từ handshake;
- `RRESP`/`BRESP` cấu hình được;
- bộ nhớ byte; ô chưa ghi trả mẫu `byte_addr ^ 0x3C`.

## 2. Công cụ / Tools

| Công cụ | Phiên bản | Cài đặt |
|---|---|---|
| Verilator | 5.028 2024-08-21 (conda-forge) | Môi trường conda `et5340`: `conda create -n et5340 -c conda-forge --override-channels verilator=5.028 make git unzip gtkwave` (gói kéo theo g++) |
| GTKWave | 3.3.121 (conda-forge) | Cùng môi trường |
| Mã nguồn bên thứ ba | xem mục 1 | `bash ../fetch-deps.sh` → `../_deps/` (không commit) |

## 3. Chạy / Run

```bash
cd 04-Vi-du/tuan-07/tcdm-axi-from-mem
make sim                 # Verilator
make sim SEED=5          # đổi seed phần quét ngẫu nhiên
make wave
make clean               # chuyển run_*/ vào _archive/ cục bộ
```

Điều kiện chạy:

- clock 10 ns; reset 5 chu kỳ.
- Giao dịch có hướng D1–D6 được ghi vào VCD/CSV.
- Quét ngẫu nhiên gồm 400 yêu cầu (ghi/đọc, `be` ngẫu nhiên) tại 16 từ địa chỉ. Trong 1500 chu kỳ, mỗi chu kỳ `AR/AW/W_READY` = 0 với xác suất 1/4 và `cfg_lat` ngẫu nhiên 1–6.

Đầu ra:

- `run_<YYYYMMDD_HHMM>/`: `sim.log`, `build.log`, `axi_from_mem.vcd`;
- `waves/axi_from_mem.csv` (được commit): chu kỳ 6–56 (D1–D6). `cycle` là số thứ tự cạnh lên, giá trị lấy mẫu ngay trước cạnh đó. Cột `outstanding` là số yêu cầu đã `gnt` nhưng chưa `rvalid`, tính trước cạnh lên.

## 4. Bản ghi kiểm chứng / Verification record

| Ngày chạy | Commit repo | Lệnh | Log | Kết quả |
|---|---|---|---|---|
| 2026-10-26 | `e878312` (+ thay đổi chưa commit trong thư mục này) | `make sim` (Verilator 5.028, SEED=1) | `run_20261026_2229/sim.log` | PASS, 410 yêu cầu mem → 214 AR + 196 AW/196 W, 0 giao dịch nhiều beat, tối đa 2 yêu cầu đang chờ, 410 phản hồi, 0 mismatch |
| 2026-10-27 | `e878312` (+ thay đổi chưa commit) | Môi trường conda mới, `_deps` kéo từ GitHub: `bash ../fetch-deps.sh`; `make sim RUN_DIR=run_20261027` | `run_20261027/sim.log` | PASS; log và CSV trùng từng dòng với `run_20261026_2229/` |

Kiểm tra:

- số AR + số AW = số yêu cầu mem được `gnt`; số AW = số W;
- mọi AR/AW có `len` = 0, `burst` = FIXED, `size` = 2; mọi W có `last` = 1;
- phản hồi về đúng thứ tự; dữ liệu đọc khớp mô hình tham chiếu (theo `be`);
- `mem_rsp_error` = 1 khi và chỉ khi slave trả SLVERR/DECERR;
- số yêu cầu đang chờ không vượt `MaxRequests`.

## 5. Phân tích kết quả / Result analysis

Giao dịch có hướng (`run_20261026_2229/sim.log`):

| Giao dịch | Slave | req | gnt | rvalid | req→rvalid (chu kỳ) | err |
|---|---|---|---|---|---|---|
| D1 đọc 0x1C000100 | ready = 1, `cfg_lat` = 1 | 7 | 7 | 8 | 1 | 0 |
| D2 ghi 0x1C000104 | ready = 1, `cfg_lat` = 1 | 12 | 12 | 13 | 1 | 0 |
| D2b đọc lại 0x1C000104 | như trên | 17 | 17 | 18 | 1 | 0, rdata 0xCAFE0001 |
| D3 đọc, `AR_READY` = 0 hai chu kỳ | | 22 | 24 | 25 | 3 | 0 |
| D4 ghi `be` = 0011, `W_READY` = 0 một chu kỳ | | 29 | 30 | 31 | 2 | 0 |
| D5 đọc #1, `cfg_lat` = 4 | | 35 | 35 | 39 | 4 | 0 |
| D5 đọc #2 | | 36 | 36 | 40 | 4 | 0 |
| D5 đọc #3 | | 37 | 40 | 44 | 7 | 0 |
| D6 đọc, `RRESP` = SLVERR | | 48 | 48 | 49 | 1 | 1 |
| D6 ghi, `BRESP` = DECERR | | 53 | 53 | 54 | 1 | 1 |

Cơ chế trong RTL:

- `axi_from_mem` (`axi_from_mem.sv` dòng 24) là nối tiếp của `axi_lite_from_mem` (dòng 85) và `axi_lite_to_axi` (dòng 109).
- `axi_lite_to_axi` gán hằng `size` = `AxiSize` (= 2 với 32 bit), `burst` = `BURST_FIXED`, `len` = 0 (`default: '0`) cho AW/AR (dòng 39–64) và `last` = 1 cho W (dòng 52). Vì vậy mỗi yêu cầu mem thành một giao dịch AXI một beat (410/410 trong log).
- Đọc (`axi_lite_from_mem.sv` dòng 122–126): `ar_valid` = `mem_req_i && !fifo_full`, `mem_gnt_o` = `ar_ready` cùng chu kỳ (tổ hợp). Cầu không thêm chu kỳ ở pha yêu cầu; `gnt` trễ đúng bằng số chu kỳ `AR_READY` = 0 (D3: 2 chu kỳ).
- Ghi (dòng 127–168): AW và W được đặt cùng lúc. Khi chỉ một trong hai được nhận, cờ `aw_sent_q`/`w_sent_q` (dòng 173–174) ghi nhớ kênh đã gửi, và `gnt` chỉ bật khi kênh còn lại được nhận (D4: AW nhận ở chu kỳ 29, W ở chu kỳ 30, `gnt` ở 30).
- Phản hồi (dòng 179–211): `fifo_v3` sâu `MaxRequests` = 2, `FALL_THROUGH` = 0, lưu loại từng yêu cầu (đọc/ghi) để chọn `r_ready` hoặc `b_ready` theo thứ tự (dòng 199–200).
  - `mem_rsp_valid_o` = `(b_valid && b_ready) || (r_valid && r_ready)` (dòng 210–211) và `mem_rsp_rdata_o` = `r.data` (dòng 202) là tổ hợp, nên `rvalid` phía mem trùng chu kỳ R/B phía AXI.
  - Với slave trả sau 1 chu kỳ, `req→rvalid` = 1 chu kỳ: cầu không thêm độ trễ trên đường phản hồi.
- Giới hạn yêu cầu đang chờ (D5): sau 2 `gnt` (chu kỳ 35, 36), FIFO đầy. `ar_valid` bị chặn (`waves/axi_from_mem.csv` chu kỳ 37–39: `mem_req` = 1, `ar_valid` = 0).
  - Phản hồi #1 về ở chu kỳ 39 và lấy một phần tử khỏi FIFO ở cạnh 39. Yêu cầu #3 được `gnt` ở chu kỳ 40, nên `req→rvalid` = 7 thay vì 4.
  - Băng thông đọc bị giới hạn ở 2 yêu cầu / độ trễ slave.
- `mem_rsp_error_o` = 1 khi `RRESP`/`BRESP` ∈ {SLVERR, DECERR} (dòng 204–206).

So với giao thức TCDM của PULP:

- `gnt` cùng chu kỳ với `req` khi đích sẵn sàng;
- `rvalid` ở chu kỳ sau `gnt` khi đích có độ trễ 1 chu kỳ, như SRAM L2;
- phía AXI mỗi truy cập tốn một handshake địa chỉ và một handshake dữ liệu riêng; không gộp burst.

Giới hạn:

- AXI slave là mô hình trong testbench; độ trễ thật phụ thuộc crossbar `axi_xbar` và đích phía sau trong PULPissimo, không đo ở đây.
- Mô phỏng RTL mức chu kỳ.
- Không mô phỏng `tcdm_error_slave` hay bộ demux L2 phía trước cầu.

## 6. Số liệu trích lên slide / Numbers used on slides

| Slide | Số liệu | Nguồn (log ở mục 4) |
|---|---|---|
| TCDM→AXI một beat | 410/410 yêu cầu → AXI `len` = 0, FIXED, `size` = 2, `WLAST` = 1 | dòng `SUMMARY` |
| Độ trễ cầu | đọc/ghi: `gnt` cùng chu kỳ `req`, `rvalid` sau 1 chu kỳ với slave trễ 1 | D1, D2; `waves/axi_from_mem.csv` chu kỳ 7–13 |
| Áp lực ngược | `AR_READY` = 0 hai chu kỳ → `gnt` trễ 2 chu kỳ | D3 |
| Ghi tách AW/W | AW@29, W@30, `gnt`@30 | D4 |
| `MaxRequests` = 2 | yêu cầu #3: req@37, gnt@40, rvalid@44 (7 chu kỳ) | D5; CSV chu kỳ 35–44 |
| Lỗi | SLVERR/DECERR → `mem_rsp_error` = 1 | D6 |
