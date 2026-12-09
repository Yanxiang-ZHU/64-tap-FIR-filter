#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# CSEE W4823 64-tap FIR filter -- full RTL regression
#
#   ./scripts/run_all.sh              run every testbench, fail on any error
#   ./scripts/run_all.sh -v           also echo the per-test log
#
# Requires Icarus Verilog (iverilog + vvp) on PATH.  Optionally runs Verilator
# lint first when verilator is available.
# ---------------------------------------------------------------------------
set -u
cd "$(dirname "$0")/.."
mkdir -p sim/log

VERBOSE=0
[ "${1:-}" = "-v" ] && VERBOSE=1

RTL="rtl/fir_alu.v rtl/fir_cmem.v rtl/fir_win.v rtl/fir_sync.v rtl/fir_core.v"
FAIL=0
PASS=0

run() {                     # run <name> <top> <sources> [plusargs...]
    local name="$1" top="$2" src="$3"; shift 3
    local log="sim/log/${name}.log"
    if ! iverilog -g2012 -o "sim/${name}.vvp" -s "$top" $src > "$log" 2>&1; then
        echo "  BUILD FAIL  $name"; FAIL=$((FAIL+1)); return
    fi
    if ./"sim/${name}.vvp" "$@" >> "$log" 2>&1 && \
       grep -qE "RESULT: PASS|^SUCCESS$" "$log"; then
        echo "  PASS        $name"; PASS=$((PASS+1))
    else
        echo "  FAIL        $name   (see $log)"; FAIL=$((FAIL+1))
    fi
    [ $VERBOSE -eq 1 ] && sed -n '/====/,$p' "$log"
    return 0
}

echo
echo "=== 1. lint ================================================="
if command -v verilator >/dev/null 2>&1; then
    verilator --lint-only -Wall -Wno-UNUSEDSIGNAL -Wno-WIDTHEXPAND \
        --top-module fir_core $RTL && echo "  PASS        verilator lint"
else
    echo "  SKIP        verilator not installed"
fi

echo
echo "=== 2. block level =========================================="
run tb_fir_alu  tb_fir_alu  "rtl/fir_alu.v tb/tb_fir_alu.v"
run tb_fir_cmem tb_fir_cmem "rtl/fir_cmem.v tb/tb_fir_cmem.v"
run tb_fir_win  tb_fir_win  "rtl/fir_win.v tb/tb_fir_win.v"
run tb_fir_sync tb_fir_sync "rtl/fir_sync.v tb/tb_fir_sync.v"

echo
echo "=== 2b. ALU pipeline variants (Report #2) ==================="
# The same latency-agnostic bench drives every pipeline depth.  -P and -D must
# come before the source list on the iverilog command line.
vrun() {                    # vrun <name> <opts> <rtl sources> [plusargs...]
    local name="$1" opts="$2" src="$3"; shift 3
    local log="sim/log/${name}.log"
    if ! iverilog -g2012 $opts -o "sim/${name}.vvp" -s tb_fir_alu_pipe \
            $src tb/tb_fir_alu_pipe.v > "$log" 2>&1; then
        echo "  BUILD FAIL  $name"; FAIL=$((FAIL+1)); return
    fi
    if ./"sim/${name}.vvp" "$@" >> "$log" 2>&1 && \
       grep -q "RESULT: PASS" "$log"; then
        echo "  PASS        $name"; PASS=$((PASS+1))
    else
        echo "  FAIL        $name   (see $log)"; FAIL=$((FAIL+1))
    fi
}

vrun alu_pipe2_rtl  "-Ptb_fir_alu_pipe.LAT=2" "rtl/fir_alu.v"
vrun alu_pipe3_rtl  "-Ptb_fir_alu_pipe.LAT=3 -DUSE_PIPE3" "rtl/alt/fir_alu_pipe3.v"
vrun alu_pipe4_rtl  "-Ptb_fir_alu_pipe.LAT=4 -Ptb_fir_alu_pipe.LAT_ACC=2 -DUSE_PIPE4" "rtl/alt/fir_alu_pipe4.v"

if [ -f syn/out/gate_pipe2.v ] && [ -f syn/lib/cells_sim.v ]; then
    vrun alu_pipe2_gate "-Ptb_fir_alu_pipe.LAT=2 -DGATE" "syn/out/gate_pipe2.v syn/lib/cells_sim.v"
    vrun alu_pipe4_gate "-Ptb_fir_alu_pipe.LAT=4 -Ptb_fir_alu_pipe.LAT_ACC=2 -DGATE -DUSE_PIPE4" "syn/out/gate_pipe4.v syn/lib/cells_sim.v"
else
    echo "  SKIP        gate-level (run bash syn/ppa_run.sh first)"
fi

echo
echo "=== 3. reference model (Report #1) =========================="
run tb_fir_golden tb_fir_golden "tb/fir_golden.v tb/tb_fir_golden.v"
run tb_fir_ref  tb_fir_ref  "tb/fir_core_ref.v tb/fir_golden.v tb/tb_fir_ref.v"

echo
echo "=== 4. full core ============================================"
run tb_fir_core tb_fir_core "$RTL tb/fir_golden.v tb/tb_fir_core.v"
run tb_core_s1  tb_fir_core "$RTL tb/fir_golden.v tb/tb_fir_core.v" +SEED=1
run tb_core_s2  tb_fir_core "$RTL tb/fir_golden.v tb/tb_fir_core.v" +SEED=987654321
run tb_core_gap tb_fir_core "$RTL tb/fir_golden.v tb/tb_fir_core.v" +GAPS +SEED=424242
run tb_fullscale tb_fir_fullscale "$RTL tb/tb_fir_fullscale.v"

echo
echo "=== 5. clk2 phase sweep (CDC robustness) ===================="
for PH in 0.0 0.15 0.31 0.47 0.625 0.78 0.94 1.10; do
    run "tb_ph_${PH}" tb_fir_core "$RTL tb/fir_golden.v tb/tb_fir_core.v" +PHASE=$PH
done

echo
echo "============================================================="
echo "  passed: $PASS    failed: $FAIL"
echo "============================================================="
[ $FAIL -eq 0 ] || exit 1
