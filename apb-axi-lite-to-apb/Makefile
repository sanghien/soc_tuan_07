# Makefile — ví dụ tuần 7: axi_lite_to_apb (AXI4-Lite -> APB4) của pulp-platform/axi v0.39.3
#   make sim               # Verilator (mặc định): cấu hình PULPissimo (PipeReq=1, PipeResp=1) và cấu hình không pipeline
#   make wave              # mở VCD của lần chạy gần nhất bằng gtkwave
#   make clean             # chuyển run_*/ vào _archive/ cục bộ (gitignored), không xoá
TOOL      ?= verilator
SEED      ?= 1
DEPS      ?= $(abspath ../_deps)
VERILATOR ?= verilator
RUN_DIR   ?= run_$(shell date +%Y%m%d_%H%M)
RUN_DIR   := $(RUN_DIR)

AXI_DIR ?= $(DEPS)/axi
CC_DIR  ?= $(DEPS)/common_cells
TOP     := tb_axi_lite_to_apb_pulp

INCDIRS := +incdir+$(AXI_DIR)/include +incdir+$(CC_DIR)/include
RTL := \
  $(CC_DIR)/src/cf_math_pkg.sv \
  $(CC_DIR)/src/lzc.sv \
  $(CC_DIR)/src/rr_arb_tree.sv \
  $(CC_DIR)/src/spill_register_flushable.sv \
  $(CC_DIR)/src/spill_register.sv \
  $(CC_DIR)/src/fifo_v3.sv \
  $(CC_DIR)/src/fall_through_register.sv \
  $(CC_DIR)/src/addr_decode_dync.sv \
  $(CC_DIR)/src/addr_decode.sv \
  $(AXI_DIR)/src/axi_pkg.sv \
  $(AXI_DIR)/src/axi_lite_to_apb.sv
TB := $(TOP).sv

VFLAGS := --binary --timing --trace -j 0 +define+COMMON_CELLS_ASSERTS_OFF -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT \
          --top-module $(TOP) $(INCDIRS)

.PHONY: sim wave clean check-deps sim-verilator

sim: check-deps sim-$(TOOL)

check-deps:
	@test -d $(AXI_DIR) -a -d $(CC_DIR) || { echo "Thiếu mã nguồn trong $(DEPS). Chạy: bash ../fetch-deps.sh"; exit 2; }

# Hai cấu hình: pipe11 = như soc_peripherals.sv (PULPissimo); pipe00 = fall-through, không thanh ghi pipeline
sim-verilator:
	@mkdir -p $(RUN_DIR) waves
	@$(VERILATOR) --version > $(RUN_DIR)/tool_version.txt
	@for cfg in 11 00; do \
	  pr=$${cfg%?}; ps=$${cfg#?}; \
	  $(VERILATOR) $(VFLAGS) -GPipeReq=$$pr -GPipeResp=$$ps --Mdir $(RUN_DIR)/obj_pipe$$cfg \
	    $(RTL) $(TB) > $(RUN_DIR)/build_pipe$$cfg.log 2>&1 || { tail -20 $(RUN_DIR)/build_pipe$$cfg.log; exit 1; }; \
	  $(RUN_DIR)/obj_pipe$$cfg/V$(TOP) +SEED=$(SEED) +VCD=$(RUN_DIR)/pipe$$cfg.vcd \
	    +CSV=$(RUN_DIR)/apb_pipe$$cfg.csv > $(RUN_DIR)/sim_pipe$$cfg.log 2>&1; \
	  if grep -qx PASS $(RUN_DIR)/sim_pipe$$cfg.log && [ $$(stat -c%s $(RUN_DIR)/apb_pipe$$cfg.csv) -lt 51200 ]; then \
	    cp $(RUN_DIR)/apb_pipe$$cfg.csv waves/apb_pipe$$cfg.csv; fi; \
	  echo "== pipe$$cfg: $$(grep -E '^(SUMMARY|PASS|FAIL)' $(RUN_DIR)/sim_pipe$$cfg.log | tr '\n' ' ')  log: $(RUN_DIR)/sim_pipe$$cfg.log"; \
	done
	@if ! grep -qx FAIL $(RUN_DIR)/sim_pipe*.log && [ $$(grep -lx PASS $(RUN_DIR)/sim_pipe*.log | wc -l) -eq 2 ]; then echo PASS; else echo FAIL; exit 1; fi

wave:
	@f=$$(ls -1d run_*/ 2>/dev/null | tail -1); gtkwave $${f}pipe11.vcd &

clean:
	@mkdir -p _archive; for d in run_*/; do [ -d "$$d" ] && mv "$$d" _archive/; done; echo "run_*/ -> _archive/ (không xoá)"
