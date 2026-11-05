# Makefile — ví dụ tuần 7: cầu TCDM (req/gnt/rvalid) -> AXI4 axi_from_mem của PULPissimo (pulp-platform/axi v0.39.3)
#   make sim               # Verilator (mặc định)
#   make wave              # gtkwave VCD của lần chạy gần nhất
#   make clean             # chuyển run_*/ vào _archive/ cục bộ (gitignored), không xoá
TOOL      ?= verilator
SEED      ?= 1
DEPS      ?= $(abspath ../_deps)
VERILATOR ?= verilator
RUN_DIR   ?= run_$(shell date +%Y%m%d_%H%M)
RUN_DIR   := $(RUN_DIR)
NAME      := axi_from_mem
TOP       := tb_axi_from_mem

AXI_DIR ?= $(DEPS)/axi
CC_DIR  ?= $(DEPS)/common_cells

INCDIRS := +incdir+$(AXI_DIR)/include +incdir+$(CC_DIR)/include
RTL := \
  $(CC_DIR)/src/cf_math_pkg.sv \
  $(CC_DIR)/src/fifo_v3.sv \
  $(AXI_DIR)/src/axi_pkg.sv \
  $(AXI_DIR)/src/axi_lite_from_mem.sv \
  $(AXI_DIR)/src/axi_lite_to_axi.sv \
  $(AXI_DIR)/src/axi_from_mem.sv
TB := $(TOP).sv

VFLAGS := --binary --timing --trace -j 0 --timescale 1ns/1ps +define+COMMON_CELLS_ASSERTS_OFF \
          -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT --top-module $(TOP) $(INCDIRS)

.PHONY: sim wave clean check-deps sim-verilator

sim: check-deps sim-$(TOOL)

check-deps:
	@test -d $(AXI_DIR) -a -d $(CC_DIR) || { echo "Thiếu mã nguồn trong $(DEPS). Chạy: bash ../fetch-deps.sh"; exit 2; }

sim-verilator:
	@mkdir -p $(RUN_DIR) waves
	@$(VERILATOR) --version > $(RUN_DIR)/tool_version.txt
	@$(VERILATOR) $(VFLAGS) -Wno-TIMESCALEMOD --Mdir $(RUN_DIR)/obj $(RTL) $(TB) > $(RUN_DIR)/build.log 2>&1 || { tail -20 $(RUN_DIR)/build.log; exit 1; }
	@$(RUN_DIR)/obj/V$(TOP) +SEED=$(SEED) +VCD=$(RUN_DIR)/$(NAME).vcd +CSV=$(RUN_DIR)/$(NAME).csv > $(RUN_DIR)/sim.log 2>&1; \
	  grep -E '^(SUMMARY|TIMEOUT)' $(RUN_DIR)/sim.log; echo "log: $(RUN_DIR)/sim.log"
	@if grep -qx PASS $(RUN_DIR)/sim.log && [ $$(stat -c%s $(RUN_DIR)/$(NAME).csv) -lt 51200 ]; then \
	  cp $(RUN_DIR)/$(NAME).csv waves/$(NAME).csv; echo PASS; else echo FAIL; exit 1; fi

wave:
	@f=$$(ls -1d run_*/ 2>/dev/null | tail -1); gtkwave $${f}$(NAME).vcd &

clean:
	@mkdir -p _archive; for d in run_*/; do [ -d "$$d" ] && mv "$$d" _archive/; done; echo "run_*/ -> _archive/ (không xoá)"
