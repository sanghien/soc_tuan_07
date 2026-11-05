# Makefile — ví dụ tuần 7: AHB-Lite, pha địa chỉ/dữ liệu chồng lấn, INCR4, HREADY = 0
# RTL AHBDCD/AHBMUX/AHB2MEM lấy từ Arm Introduction to SoC Design Education Kit (bản quyền Arm, EULA giáo dục):
# Makefile giải nén lab_files.zip vào $(RUN_DIR)/kit (gitignored); repo không chứa mã của Arm.
#   make sim               # Verilator (mặc định)
#   make wave              # gtkwave VCD của lần chạy gần nhất
#   make clean             # chuyển run_*/ vào _archive/ cục bộ (gitignored), không xoá
TOOL      ?= verilator
SEED      ?= 1
DEPS      ?= $(abspath ../_deps)
KIT_ROOT  ?= $(DEPS)/Introduction-to-SoC-Design-Education-Kit
KIT_ZIP   ?= $(KIT_ROOT)/CortexM0_DesignStart/contents/Module04_AMBA3AHBLiteBusArchitecture/Lab01_CortexM0AHBLiteImplementation/lab_files.zip
VERILATOR ?= verilator
RUN_DIR   ?= run_$(shell date +%Y%m%d_%H%M)
RUN_DIR   := $(RUN_DIR)
NAME      := ahb_lite
TOP       := tb_ahb_lite

KIT_DIR  = $(RUN_DIR)/kit/lab_files/FPGA
RTL      = $(KIT_DIR)/AHB_BUS/AHBDCD.v $(KIT_DIR)/AHB_BUS/AHBMUX.v $(KIT_DIR)/AHB_BRAM/AHB2BRAM.v
TB := $(TOP).sv

VFLAGS := --binary --timing --trace -j 0 --timescale 1ns/1ps \
          -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT --top-module $(TOP)

.PHONY: sim wave clean check-deps sim-verilator

sim: check-deps sim-$(TOOL)

check-deps:
	@test -f "$(KIT_ZIP)" || { echo "Thiếu $(KIT_ZIP). Chạy: bash ../fetch-deps.sh"; exit 2; }

sim-verilator:
	@mkdir -p $(RUN_DIR) waves
	@$(VERILATOR) --version > $(RUN_DIR)/tool_version.txt
	@unzip -oq "$(KIT_ZIP)" -d $(RUN_DIR)/kit && sha256sum "$(KIT_ZIP)" > $(RUN_DIR)/kit_zip.sha256
	@cp $(KIT_DIR)/AHB_BRAM/code.hex $(RUN_DIR)/code.hex
	@$(VERILATOR) $(VFLAGS) -Wno-TIMESCALEMOD --Mdir $(RUN_DIR)/obj $(RTL) $(TB) > $(RUN_DIR)/build.log 2>&1 || { tail -20 $(RUN_DIR)/build.log; exit 1; }
	@cd $(RUN_DIR) && ./obj/V$(TOP) +SEED=$(SEED) +VCD=$(NAME).vcd +CSV=$(NAME).csv > sim.log 2>&1; cd - >/dev/null; \
	  grep -E '^(SUMMARY|TIMEOUT)' $(RUN_DIR)/sim.log; echo "log: $(RUN_DIR)/sim.log"
	@if grep -qx PASS $(RUN_DIR)/sim.log && [ $$(stat -c%s $(RUN_DIR)/$(NAME).csv) -lt 51200 ]; then \
	  cp $(RUN_DIR)/$(NAME).csv waves/$(NAME).csv; echo PASS; else echo FAIL; exit 1; fi

wave:
	@f=$$(ls -1d run_*/ 2>/dev/null | tail -1); gtkwave $${f}$(NAME).vcd &

clean:
	@mkdir -p _archive; for d in run_*/; do [ -d "$$d" ] && mv "$$d" _archive/; done; echo "run_*/ -> _archive/ (không xoá)"
