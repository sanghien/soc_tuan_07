# axi_lite_to_apb: cầu AXI4-Lite sang APB4 của PULPissimo — guide

Trạng thái: `đã kiểm chứng` bằng Verilator 5.028 (2026-10-26; chạy lại 2026-10-27 với môi trường conda mới và `_deps` kéo từ GitHub, mục 4). Hướng dẫn cho sinh viên, từng lệnh: [`../HUONG-DAN-SV.md`](../HUONG-DAN-SV.md).

## 1. Mục tiêu / Objective

Buổi 7 (giao thức bus), phần APB và cầu AXI4-Lite → APB trong PULPissimo. Đo trên RTL được trích:

- số chu kỳ pha SETUP và ACCESS của một ghi và một đọc;
- ảnh hưởng của `PREADY` = 0 trong một chu kỳ;
- `PSLVERR` = 1 → `resp` = SLVERR (2'b10);
- địa chỉ ngoài bản đồ → DECERR (2'b11), không có `PSEL`, dữ liệu đọc 0xDEA110C8;
- `PADDR` mang đủ 32 bit địa chỉ AXI (không bị cắt thành offset).

RTL ghim:

| Thành phần | Phiên bản | Commit | File |
|---|---|---|---|
| pulp-platform/axi | v0.39.3 | `9402c8a` | `src/axi_lite_to_apb.sv`, `src/axi_pkg.sv` |
| pulp-platform/common_cells | v1.35.0 | `0d67563` | `rr_arb_tree`, `spill_register(_flushable)`, `fall_through_register`, `fifo_v3`, `addr_decode(_dync)`, `lzc`, `cf_math_pkg` |
| pulp_soc (tham số, bản đồ APB) | v5.0.1 | `bf65372` | `rtl/pulp_soc/soc_peripherals.sv` dòng 233–297 |
| pulpissimo (địa chỉ) | master | `bfc3d9a` | `hw/includes/soc_mem_map.svh` dòng 41–72 |

Testbench `tb_axi_lite_to_apb_pulp.sv` dùng 11 APB slave và bản đồ địa chỉ của PULPissimo (GPIO 0x1A10_1000 … CHIP_CTRL 0x1A12_0000–0x1A14_0000). Master AXI4-Lite điều khiển trực tiếp (không dùng lớp ngẫu nhiên của `axi_test`). APB slave là mô hình phản ứng: giữ `PREADY` = 0 trong `cfg_wait` chu kỳ đầu của ACCESS, `PRDATA` = `PADDR ^ 0xA5A5_0000`, `PSLVERR` theo `cfg_err`.

## 2. Công cụ / Tools

| Công cụ | Phiên bản | Cài đặt |
|---|---|---|
| Verilator | 5.028 2024-08-21 (conda-forge) | Môi trường conda `et5340`: `conda create -n et5340 -c conda-forge --override-channels verilator=5.028 make git unzip gtkwave` (gói kéo theo g++) |
| GTKWave | 3.3.121 (conda-forge) | Cùng môi trường |
| Mã nguồn bên thứ ba | xem mục 1 | `bash ../fetch-deps.sh` → `../_deps/` (không commit) |

## 3. Chạy / Run

```bash
cd 04-Vi-du/tuan-07/apb-axi-lite-to-apb
make sim                 # Verilator, hai cấu hình: pipe11 (PULPissimo) và pipe00
make sim SEED=7          # đổi seed cho phần quét ngẫu nhiên
make wave                # gtkwave run_*/pipe11.vcd
make clean               # chuyển run_*/ vào _archive/ cục bộ
```

Biến: `DEPS` (mặc định `../_deps`), `AXI_DIR`, `CC_DIR`, `VERILATOR` (mặc định `verilator` trong PATH), `SEED` (mặc định 1), `RUN_DIR`.

Điều kiện chạy:

- clock 10 ns; reset giữ 5 chu kỳ;
- `pipe11`: `PipelineRequest` = 1, `PipelineResponse` = 1, như `soc_peripherals.sv` dòng 282–283; `pipe00`: cả hai bằng 0;
- Verilator dịch với `+define+COMMON_CELLS_ASSERTS_OFF`, vì khối kiểm tra bản đồ địa chỉ trong `addr_decode_dync.sv` dòng 149 (`always @(addr_map_i ...) #0`) gây lỗi Verilator "Value too wide for 64-bits".

Đầu ra:

- `run_<YYYYMMDD_HHMM>/`: `sim_pipe{11,00}.log`, `build_pipe*.log`, `pipe{11,00}.vcd` (chỉ 9 giao dịch có hướng; `$dumpoff` sau đó), `tool_version.txt`;
- `waves/apb_pipe{11,00}.csv` (được commit): giá trị theo chu kỳ của 9 giao dịch có hướng. Cột `cycle` là số thứ tự cạnh lên; giá trị lấy mẫu ngay trước cạnh lên đó. `psel_vec` là vector 11 bit dạng hex (bit i = slave i).

## 4. Bản ghi kiểm chứng / Verification record

| Ngày chạy | Commit repo | Lệnh | Log | Kết quả |
|---|---|---|---|---|
| 2026-10-26 | `e878312` (+ thay đổi chưa commit trong thư mục này) | `make sim` (Verilator 5.028, SEED=1) | `run_20261026_2229/sim_pipe11.log` | PASS, 55 giao dịch, 0 mismatch |
| 2026-10-26 | `e878312` | `make sim` (cấu hình pipe00) | `run_20261026_2229/sim_pipe00.log` | PASS, 55 giao dịch, 0 mismatch |
| 2026-10-27 | `e878312` (+ thay đổi chưa commit) | Môi trường conda mới, `_deps` kéo từ GitHub: `bash ../fetch-deps.sh`; `make sim RUN_DIR=run_20261027` | `run_20261027/sim_pipe11.log`, `run_20261027/sim_pipe00.log` | PASS; log và CSV trùng từng dòng với `run_20261026_2229/` |

Kiểm tra cho mỗi giao dịch trong vùng địa chỉ:

- 1 chu kỳ SETUP (`PSEL` = 1, `PENABLE` = 0) và `1 + wait` chu kỳ ACCESS liền sau;
- `PSEL` đúng slave theo bản đồ; `PADDR` bằng đúng 32 bit địa chỉ AXI; `PADDR`/`PWRITE` giữ nguyên trong ACCESS; `PWDATA` đúng;
- `resp` = OKAY hoặc SLVERR theo `PSLVERR`; dữ liệu đọc đúng.

Kiểm tra cho địa chỉ ngoài bản đồ: không chu kỳ nào có `PSEL` = 1; `resp` = DECERR; dữ liệu đọc 0xDEA110C8.

Bộ giao dịch: 9 giao dịch có hướng (T1–T9) và 46 giao dịch quét. Phần quét gồm ghi và đọc ở địa chỉ đầu và cuối vùng của 11 slave, `wait` ngẫu nhiên 0–2, `PSLVERR` ngẫu nhiên, cùng hai lần đọc ngay dưới và ngay trên bản đồ.

## 5. Phân tích kết quả / Result analysis

Kết quả đo, `run_20261026_2229/sim_pipe11.log` và `sim_pipe00.log`. "hs" là chu kỳ bắt tay AW+W hoặc AR, "resp" là chu kỳ `BVALID`/`RVALID` = 1 (`BREADY`/`RREADY` = 1 suốt).

| Giao dịch | pipe11: hs / SETUP / ACCESS / resp | pipe11: hs→resp | pipe00: hs→resp | resp, dữ liệu |
|---|---|---|---|---|
| T1 ghi GPIO 0x1A10_1004, wait 0 | 7 / 8 / 9 / 10 | 3 | 1 | OKAY |
| T2 đọc UDMA 0x1A10_2008, wait 0 | 12 / 13 / 14 / 15 | 3 | 1 | OKAY, 0xBFB52008 |
| T3 ghi SOC_CTRL, `PREADY` = 0 một chu kỳ | 17 / 18 / 19–20 / 21 | 4 | 2 | OKAY |
| T4 đọc SOC_CTRL, `PREADY` = 0 một chu kỳ | 23 / 24 / 25–26 / 27 | 4 | 2 | OKAY |
| T5 đọc APB_TIMER, `PSLVERR` = 1 | 29 / 30 / 31 / 32 | 3 | 1 | SLVERR (2), dữ liệu vẫn chuyển 0xBFB5B000 |
| T6 ghi APB_TIMER, `PSLVERR` = 1 | 34 / 35 / 36 / 37 | 3 | 1 | SLVERR (2) |
| T7 đọc 0x1A10_8000 (khe giữa SOC_EVENT_GEN và INTERRUPT_CTRL) | 39 / – / – / 41 | 2 | 0 | DECERR (3), 0xDEA110C8, `PSEL` = 0 |
| T8 ghi 0x1A10_7FFC (ngoài bản đồ) | 43 / – / – / 45 | 2 | 0 | DECERR (3), `PSEL` = 0 |
| T9 đọc CHIP_CTRL 0x1A13_FFFC | 47 / 48 / 49 / 50 | 3 | 1 | OKAY, `PADDR` = 0x1A13FFFC |

So với đặc tả AMBA APB (IHI 0024):

- Mỗi truyền APB có đúng 1 chu kỳ SETUP và ít nhất 1 chu kỳ ACCESS. Mỗi chu kỳ `PREADY` = 0 kéo dài ACCESS thêm 1 chu kỳ (T3, T4: ACCESS 2 chu kỳ).
- `PADDR`, `PWRITE` và `PWDATA` giữ ổn định từ SETUP tới hết ACCESS.
- `PSLVERR` chỉ được xét ở chu kỳ cuối của ACCESS.

Tất cả khớp với kỳ vọng ở 55/55 giao dịch, ở cả hai cấu hình.

Cơ chế trong RTL (`axi_lite_to_apb.sv`, axi `9402c8a`):

- FSM hai trạng thái `Setup`/`Access`: enum dòng 93–96, `always_comb` dòng 282–357, thanh ghi trạng thái `FFLARN` dòng 359.
- Ở trạng thái `Setup`, khi có yêu cầu và địa chỉ giải mã hợp lệ, cầu xuất `psel` = 1, `penable` = 0 (dòng 299–312) và chuyển sang `Access`.
- `Access` xuất `penable` = 1 (dòng 326–336). Khi `pready` = 1, cầu tạo phản hồi và trở về `Setup` (dòng 337–352). `pslverr` ánh xạ sang `RESP_SLVERR`, nếu không thì `RESP_OKAY` (dòng 341–348).
- Địa chỉ không khớp quy tắc nào (`apb_dec_valid` = 0): cầu không xuất `psel`, trả `RESP_DECERR` ngay trong `Setup` (dòng 313–322). Dữ liệu đọc giữ giá trị mặc định 0xDEA110C8 (dòng 291).
- `paddr: apb_req.addr` (dòng 303, 329) truyền nguyên địa chỉ AXI 32 bit. Slave APB nhận địa chỉ tuyệt đối, ví dụ 0x1A13FFFC ở T9, và tự giải mã offset.
- `aw_ready`/`w_ready` chỉ bật khi cả AW và W cùng hợp lệ (dòng 131–132). Ghi và đọc đi qua `rr_arb_tree` (dòng 149) nên cầu xử lý một truyền APB tại một thời điểm.
- Độ trễ thêm của pipe11 so với pipe00 là 2 chu kỳ (3 so với 1; 2 so với 0 ở DECERR): 1 chu kỳ của `spill_register` trên đường yêu cầu (`gen_req_spill`, dòng 169) và 1 chu kỳ trên đường phản hồi (`gen_resp_spill`, dòng 200).
- Ở pipe00, `fall_through_register` (dòng 183, 227) cho SETUP trùng chu kỳ bắt tay AXI, và `BVALID`/`RVALID` trùng chu kỳ ACCESS cuối.

Giới hạn:

- Mô phỏng RTL mức chu kỳ, không có thông tin timing.
- Testbench chèn chu kỳ rỗi giữa các giao dịch, nên không đo thông lượng khi gửi liên tiếp. Ghi và đọc không chồng nhau, nên không đo trọng tài.
- `BREADY`/`RREADY` luôn bằng 1, nên không đo áp lực ngược từ master.
- Verilator tắt khối assertion `COMMON_CELLS_ASSERTS_OFF`. Các assertion giao thức APB của `test/tb_axi_lite_to_apb.sv` gốc không chạy; testbench này kiểm tra các điều kiện tương đương bằng monitor.

## 6. Số liệu trích lên slide / Numbers used on slides

| Slide | Số liệu | Nguồn (log ở mục 4) |
|---|---|---|
| APB ghi/đọc cơ bản | SETUP 1 chu kỳ, ACCESS 1 chu kỳ khi `PREADY` = 1 | `run_20261026_2229/sim_pipe11.log` T1, T2; `waves/apb_pipe11.csv` chu kỳ 6–16 |
| APB chờ | `PREADY` = 0 một chu kỳ → ACCESS 2 chu kỳ, độ trễ +1 | T3, T4; `waves/apb_pipe11.csv` chu kỳ 17–27 |
| Lỗi slave | `PSLVERR` = 1 → `BRESP`/`RRESP` = SLVERR (2'b10) | T5, T6 |
| Lỗi giải mã | ngoài bản đồ → DECERR (2'b11), không `PSEL`, `RDATA` = 0xDEA110C8 | T7, T8 |
| Độ trễ cầu PULPissimo | hs→resp 3 chu kỳ (pipe11), 1 chu kỳ (pipe00); DECERR 2 / 0 | `sim_pipe11.log`, `sim_pipe00.log` |
| `PADDR` 32 bit | `PADDR` = 0x1A13FFFC cho đọc CHIP_CTRL | T9 |
