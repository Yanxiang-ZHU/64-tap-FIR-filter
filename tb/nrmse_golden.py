import csv
import math
import sys

PREFIX = sys.argv[1] if len(sys.argv) > 1 else "sim"
COEF = PREFIX + "/core32_coef.csv"
STREAM = PREFIX + "/core32_stream.csv"


def spec_y(hist, coef):
    """fixed-point spec: exact Q2.30 products, round to Q2.18, exact sum,
    round to Q7.9, saturate.  Ties toward +infinity (add half, shift)."""
    s = 0
    for i in range(64):
        p = hist[i] * coef[i]               # exact, Python int
        s += (p + 2048) >> 12               # arithmetic shift, floor
    y = (s + 256) >> 9
    if y > 32767:
        y = 32767
    if y < -32768:
        y = -32768
    return y


def main():
    coef = [int(v) for v in open(COEF).read().split(",") if v.strip()]
    assert len(coef) == 64, len(coef)

    rows = list(csv.DictReader(open(STREAM)))
    xs = [int(r["x_q15"]) for r in rows]
    ys = [int(r["y_q79"]) for r in rows]
    n = len(xs)
    print("samples            : %d" % n)

    hist = [0] * 64
    mism = 0
    ys_spec = []
    for k in range(n):
        hist = [xs[k]] + hist[:63]
        v = spec_y(hist, coef)
        ys_spec.append(v)
        if v != ys[k]:
            mism += 1
            if mism <= 5:
                print("  spec mismatch at %d: rtl %d spec %d" % (k, ys[k], v))
    print("fixed-point check  : %d/%d bit exact (%d mismatches)"
          % (n - mism, n, mism))

    import struct

    def struct_f32(v):
        return struct.unpack("f", struct.pack("f", v))[0]

    c32 = [struct_f32(coef[i] / 32768.0) for i in range(64)]
    histf = [0.0] * 64
    golden = []
    for k in range(n):
        x32 = struct_f32(xs[k] / 32768.0)
        histf = [x32] + histf[:63]
        acc = 0.0
        for i in range(64):
            acc = struct_f32(acc + struct_f32(histf[i] * c32[i]))
        golden.append(acc)

    errs = [ys[k] / 512.0 - golden[k] for k in range(n)]
    se = sum(e * e for e in errs) / n
    rmse = math.sqrt(se)
    span = max(golden) - min(golden)
    nrmse = rmse / span * 100.0 if span > 0 else 0.0
    maxe = max(abs(e) for e in errs)



    print("golden range : [%.8f, %.8f]" % (min(golden), max(golden)))
    print("rtl range : [%.8f, %.8f]" % (min(ys) / 512.0, max(ys) / 512.0))
    print("RMSE : %.9f" % rmse)
    print("NRMSE (range) : %.6f %%" % nrmse)
    print("max |error| : %.9f  (~%.3f Q7.9 LSB)" % (maxe, maxe / (1 / 512.0)))
    sat = sum(1 for v in ys if v == 32767 or v == -32768)
    print("saturated outputs  : %d" % sat)
    print("RESULT: %s" % ("PASS" if mism == 0 else "FAIL"))



if __name__ == "__main__":
    main()
