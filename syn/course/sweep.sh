#!/bin/bash
#-----------------------------------------------------------------------------
# sweep.sh -- design-space sweep for the FIR ALU, one variable at a time
#
#   CSEE W4823 Advanced Logic Design -- FIR project, Report #2
#
#   Run from the project root on a machine that has dc_shell:
#       bash syn/course/sweep.sh params    # PW x ACCW, two-stage
#       bash syn/course/sweep.sh pipes     # 2 / 3 / 4 stages at the default width
#       bash syn/course/sweep.sh all
#
#   Writes one CSV per group into out/ and prints the table the report needs.
#   Each point gets its own output directory, so nothing overwrites anything.
#-----------------------------------------------------------------------------
set -u
cd "$(dirname "$0")/../.." || exit 1

DC=${DC:-dc_shell}
OUT=out
mkdir -p $OUT

run_dc () {   # run_dc <tag> <rtl> <top> <PW> <ACCW>
    local tag="$1" rtl="$2" top="$3" pw="$4" accw="$5"
    echo "--- $tag  (PW=$pw ACCW=$accw)" >&2
    $DC -f syn/course/alu_dc.tcl -x \
        "set RTL_FILE $rtl; set TOP $top; set PW $pw; set ACCW $accw; \
         set OUT_DIR $OUT/$tag" > $OUT/${tag}.dc.log 2>&1
    awk -v t="$tag" -v p="$pw" -v a="$accw" \
        '/RESULT  area/{area=$4} /RESULT  wns/{wns=$4} \
         END{if(area==""){area="ERR"} if(wns==""){wns="ERR"}
             printf "%s,%s,%s,%s,%s\n", t,p,a,area,wns}' \
        $OUT/${tag}.dc.log
}

sweep_params () {
    echo "tag,PW,ACCW,area,wns_1.25ns" > $OUT/sweep_params.csv
    for pw in 16 20 24 32; do
        for accw in 26 32; do
            run_dc "pw${pw}_aw${accw}" rtl/fir_alu.v fir_alu $pw $accw \
                >> $OUT/sweep_params.csv
        done
    done
    echo; column -s, -t $OUT/sweep_params.csv 2>/dev/null || cat $OUT/sweep_params.csv
}

sweep_pipes () {
    echo "tag,stages,area,wns_1.25ns" > $OUT/sweep_pipes.csv
    run_dc pipe2 rtl/fir_alu.v           fir_alu        20 32 \
        | awk -F, '{printf "pipe2,2,%s,%s\n",$4,$5}' >> $OUT/sweep_pipes.csv
    run_dc pipe3 rtl/alt/fir_alu_pipe3.v fir_alu_pipe3  20 32 \
        | awk -F, '{printf "pipe3,3,%s,%s\n",$4,$5}' >> $OUT/sweep_pipes.csv
    run_dc pipe4 rtl/alt/fir_alu_pipe4.v fir_alu_pipe4  20 32 \
        | awk -F, '{printf "pipe4,4,%s,%s\n",$4,$5}' >> $OUT/sweep_pipes.csv
    echo; column -s, -t $OUT/sweep_pipes.csv 2>/dev/null || cat $OUT/sweep_pipes.csv
}

case "${1:-all}" in
  params) sweep_params ;;
  pipes)  sweep_pipes  ;;
  all)    sweep_params ; sweep_pipes ;;
  *)      echo "usage: $0 {params|pipes|all}" ; exit 2 ;;
esac

cat <<'EOF'

Next:
  * re-run the gate-level simulation for every variant you keep
  * for the variant you report, run syn/course/alu_pt.tcl to get real
    PrimeTime timing and VCD-annotated power
  * pack out/ and send it back
EOF
