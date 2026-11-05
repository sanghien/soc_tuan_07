# Makefile — ví dụ tuần 7: burst AXI4 (FIXED, INCR, WRAP) trên axi_sim_mem (pulp-platform/axi v0.39.3)
#   make sim               # Verilator (mặc định)
#   make wave              # gtkwave VCD của lần chạy gần nhất
#   make clean             # chuyển run_*/ vào _archive/ cục bộ (gitignored), không xoá
TOOL      ?= verilator
SEED      ?= 1
DEPS      ?= $(abspath ../_deps)
VERILATOR ?= verilator
RUN_DIR   ?= run_$(shell date +%Y%m%d_%H%M)
RUN_DIR   := $(RUN_DIR)
NAME      := axi_burst
TOP       := tb_axi_burst

AXI_DIR ?= $(DEPS)/axi
CC_DIR  ?= $(DEPS)/common_cells

INCDIRS := +incdir+$(AXI_DIR)/include +incdir+$(CC_DIR)/include
# axi_test.sv (axi_driver) không dịch được bằng Verilator 5.028: semaphore, mailbox, virtual interface
# không gán (log: _archive/run_20261026_2215_axi_test_verilator_err/build.log). Master AXI4 viết trong tb.
RTL := \
  $(AXI_DIR)/src/axi_pkg.sv \
  $(AXI_DIR)/src/axi_sim_mem.sv
# Verilator 5.028 báo "Internal Error ... V3Width.cpp:7074: Node has no type" tại axi_sim_mem.sv dòng 117
# (khởi tạo mảng kết hợp '{default: axi_pkg::RESP_OKAY}). Nhánh Verilator dịch một bản dẫn xuất trong
# $(RUN_DIR) (không commit): bỏ phần khởi tạo của dòng 117-118. Với kiểu 2 trạng thái của Verilator,
# đọc khoá chưa có trả 0 = RESP_OKAY, cùng giá trị với khởi tạo gốc.
SIMMEM_VLT = $(RUN_DIR)/axi_sim_mem_vlt.sv
RTL_VLT := $(AXI_DIR)/src/axi_pkg.sv $(SIMMEM_VLT)
TB := $(TOP).sv

VFLAGS := --binary --timing --trace -j 0 --timescale 1ns/1ps +define+COMMON_CELLS_ASSERTS_OFF \
          -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT --top-module $(TOP) $(INCDIRS)

.PHONY: sim wave clean check-deps sim-verilator

sim: check-deps sim-$(TOOL)

check-deps:
	@test -d $(AXI_DIR)  || { echo "Thiếu mã nguồn trong $(DEPS). Chạy: bash ../fetch-deps.sh"; exit 2; }

sim-verilator:
	@mkdir -p $(RUN_DIR) waves
	@$(VERILATOR) --version > $(RUN_DIR)/tool_version.txt
	@sed -E '117,118s/ = .\{default: axi_pkg::RESP_OKAY\};/;/' $(AXI_DIR)/src/axi_sim_mem.sv > $(SIMMEM_VLT)
	@diff $(AXI_DIR)/src/axi_sim_mem.sv $(SIMMEM_VLT) > $(RUN_DIR)/axi_sim_mem_vlt.diff; test $$(grep -c '^[<>]' $(RUN_DIR)/axi_sim_mem_vlt.diff) -eq 4
	@$(VERILATOR) $(VFLAGS) -Wno-TIMESCALEMOD --Mdir $(RUN_DIR)/obj $(RTL_VLT) $(TB) > $(RUN_DIR)/build.log 2>&1 || { tail -20 $(RUN_DIR)/build.log; exit 1; }
	@$(RUN_DIR)/obj/V$(TOP) +SEED=$(SEED) +VCD=$(RUN_DIR)/$(NAME).vcd +CSV=$(RUN_DIR)/$(NAME).csv > $(RUN_DIR)/sim.log 2>&1; \
	  grep -E '^(SUMMARY|TIMEOUT)' $(RUN_DIR)/sim.log; echo "log: $(RUN_DIR)/sim.log"
	@if grep -qx PASS $(RUN_DIR)/sim.log && [ $$(stat -c%s $(RUN_DIR)/$(NAME).csv) -lt 51200 ]; then \
	  cp $(RUN_DIR)/$(NAME).csv waves/$(NAME).csv; echo PASS; else echo FAIL; exit 1; fi

wave:
	@f=$$(ls -1d run_*/ 2>/dev/null | tail -1); gtkwave $${f}$(NAME).vcd &

clean:
	@mkdir -p _archive; for d in run_*/; do [ -d "$$d" ] && mv "$$d" _archive/; done; echo "run_*/ -> _archive/ (không xoá)"
