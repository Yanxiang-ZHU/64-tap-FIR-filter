
cd "/mnt/d/Columbia/4823 Logic/64-tap FIR filter"
SRC="tb/fir_golden.v tb/fir_core_ref.v tb/tb_fir_ref.v"
run() { ./sim/r.vvp $@ | awk '/NRMSE  average/{a=$5} /NRMSE  worst/{w=$5} /max abs error/{gsub(/\(/,"",$6); p=$6} /RESULT/{r=$2} END{print a"\t"w"\t"p"\t"r}'; }
echo "### PW"
for pw in 16 20 24 32; do
  iverilog -g2012 -o sim/r.vvp -s tb_fir_ref -Ptb_fir_ref.PW=$pw $SRC 2>/dev/null
  printf "PW=%s\t%s\n" "$pw" "$(run +SEED=4823)"
done
echo "### SEED"
iverilog -g2012 -o sim/r.vvp -s tb_fir_ref $SRC 2>/dev/null
for s in 1 2 3 4 5 6 7 8 9 10; do printf "seed=%s\t%s\n" "$s" "$(run +SEED=$s)"; done
echo "### PHASE"
for ph in 0 0.15 0.31 0.47 0.625 0.78 0.94 1.10; do printf "ph=%s\t%s\n" "$ph" "$(run +SEED=4823 +PHASE=$ph)"; done
