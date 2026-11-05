#!/usr/bin/env bash
# fetch-deps.sh — kéo mã nguồn bên thứ ba cho các ví dụ tuần 7 vào _deps/ (không commit), đúng commit ghim.
#   pulp-platform/axi          9402c8a (v0.39.3)  — commit PULPissimo bfc3d9a ghim trong Bender.lock
#   pulp-platform/common_cells 0d67563 (v1.35.0)  — như trên
#   arm-university/Introduction-to-SoC-Design-Education-Kit 54ca0bd — chỉ lấy lab_files.zip của Module04 (Arm EULA)
# Chạy: bash fetch-deps.sh   (từ thư mục 04-Vi-du/tuan-07)
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p _deps

fetch() {  # fetch <thư mục> <url> <commit> [đường dẫn sparse]
  local dir="_deps/$1" url="$2" rev="$3" path="${4:-}"
  if [ ! -d "$dir/.git" ]; then
    git clone -q --filter=blob:none --no-checkout "$url" "$dir"
  fi
  if [ -n "$path" ]; then
    git -C "$dir" sparse-checkout set --no-cone "$path"
  fi
  git -C "$dir" checkout -q "$rev"
  echo "$1: $(git -C "$dir" rev-parse --short=7 HEAD)"
}

fetch axi          https://github.com/pulp-platform/axi.git          9402c8a9ce0a7b5253c3c29e788612d771e8b5d6
fetch common_cells https://github.com/pulp-platform/common_cells.git 0d67563b6b592549542544f1abc0f43e5d4ee8b4
fetch Introduction-to-SoC-Design-Education-Kit \
      https://github.com/arm-university/Introduction-to-SoC-Design-Education-Kit.git \
      54ca0bdc5276a63d245e1c7af077196c3fbdbed6 \
      CortexM0_DesignStart/contents/Module04_AMBA3AHBLiteBusArchitecture/Lab01_CortexM0AHBLiteImplementation/lab_files.zip
echo "Xong: _deps/"
