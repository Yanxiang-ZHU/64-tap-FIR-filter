// This testbench checks the floating-point FIR model with impulse, gain, and
// steady-input cases. It reports any output that differs from the expected value.
`timescale 1ns / 1ps
module tb_fir_golden;
    localparam integer N = 64;
    localparam real TOL = 1.0e-6;
    reg clk1, clk2, rst_n, dv, cload;
    reg signed [15:0] din, cin;
    reg [5:0] caddr;
    real yout;
    reg yvalid;
    reg signed [15:0] c [0:N-1];
    integer i, s;
    fir_golden #(.N(N)) dut (
        .rst_n(rst_n),
        .clk1(clk1),
        .clk2(clk2),
        .din_valid(dv),
        .din(din),
        .cin(cin),
        .caddr(caddr),
        .cload(cload),
        .yout(yout),
        .yvalid(yvalid)
    );
    initial begin
        clk1 = 1'b0;
        clk2 = 1'b0;
    end
    always #5 clk1 = ~clk1;
    always #0.625 clk2 = ~clk2;
    real o [0:255];
    integer n;
    integer h;
    reg signed [15:0] hist [0:255];
    integer e;
    real v, er, mx;
    always @(posedge clk1) begin
        if (yvalid && n < 256) begin
            o[n] = yout;
            n = n + 1;
        end
    end
    task reset;
        begin
            dv = 1'b0;
            din = 16'sd0;
            rst_n = 1'b0;
            repeat (6) @(negedge clk1);
            rst_n = 1'b1;
            repeat (2) @(negedge clk1);
            n = 0;
            h = 0;
        end
    endtask
    task load;
        begin
            @(negedge clk2);
            for (i = 0; i < N; i = i + 1) begin
                cin = c[i];
                caddr = i[5:0];
                cload = 1;
                @(negedge clk2);
            end
            cload = 0;
        end
    endtask
    task push;
        input signed [15:0] value;
        begin
            @(negedge clk1);
            din = value;
            dv = 1;
            hist[h] = value;
            h = h + 1;
        end
    endtask
    task stop;
        begin
            @(negedge clk1);
            dv = 0;
            din = 16'sd0;
        end
    endtask
    initial begin
        $dumpfile("sim/dump_golden.vcd");
        $dumpvars(0, tb_fir_golden);
        e = 0;
        n = 0;
        h = 0;
        s = 32'h9012_3456;
        rst_n = 1'b0;
        dv = 1'b0;
        cload = 0;
        din = 16'sd0;
        cin = 16'sd0;
        caddr = 6'd0;
        for (i = 0; i < N; i=i+1) begin
            c[i] = $random(s);
            if (c[i] == -16'sd32768)
                c[i] = 16'sd32767;
        end
        load;
        reset;
        push(16'sd16384);
        stop;
        for (i = 0; i < N + 8; i = i + 1)
            push(16'sd0);
        stop;
        repeat (4) @(negedge clk1);
        mx = 0.0;
        for (i = 0; i < N; i = i + 1) begin
            v = 0.5 * ($itor(c[i]) / 32768.0);
            er = o[i] - v;
            if (er < 0.0) er = -er;
            if (er > mx) mx = er;
            if (er > TOL) begin
                e = e + 1;
            end
        end
        if (n != N + 9) begin
            $display("  FAIL test1: expected %0d outputs, saw %0d", N + 9, n);
            e = e + 1;
        end
        reset;
        for (i = 0; i < N; i = i + 1)
            c[i] = 16'sd0;
        c[0] = 16'sd8192;
        load;
        reset;
        for (i = 0; i < 40; i = i + 1)
            push($random(s));
        stop;
        repeat (4) @(negedge clk1);
        mx = 0.0;
        if (n != 40) begin
            $display("  FAIL test2: expected 40 outputs, saw %0d", n);
            e = e + 1;
        end
        for (i = 0; i < 40; i = i + 1) begin
            v = 0.25 * ($itor(hist[i]) / 32768.0);
            er = o[i] - v;
            if (er < 0.0) er = -er;
            if (er > mx) mx = er;
            if (er > TOL) begin
                $display("  FAIL test2 gain n=%0d got %.9f expected %.9f",
                         i, o[i], v);
                e = e + 1;
            end
        end
        reset;
        for (i = 0; i < N; i = i + 1)
            c[i] = 16'sd1024;
        load;
        reset;
        for (i = 0; i < N + 16; i = i + 1)
            push(16'sd2048);
        stop;
        repeat (4) @(negedge clk1);
        mx = 0.0;
        for (i = N - 1; i < n; i = i + 1) begin
            er = o[i] - 0.125;
            if (er < 0.0) er = -er;
            if (er > mx) mx = er;
            if (er > TOL) begin
                $display("  FAIL test3 dc n=%0d got %.9f expected 0.125", i, o[i]);
                e = e + 1;
            end
        end
        for (i = 1; i < N - 1; i = i + 1) begin
            if (o[i] <= o[i-1]) begin
                $display("  FAIL test3 ramp n=%0d: %.9f then %.9f",
                         i, o[i-1], o[i]);
                e = e + 1;
            end
        end
        if (e == 0) $display("SUCCESS");
        else        $display("FAIL (%0d check(s))", e);
        $finish;
    end
endmodule
