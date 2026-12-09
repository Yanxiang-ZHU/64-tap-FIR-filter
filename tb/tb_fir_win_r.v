// This testbench checks the sample groups produced by the registered-output window. It
// also checks that the new sample appears in the first group.
`timescale 1ns / 1ps
module tb_fir_win_r;
    integer dump_en;
    initial begin
        dump_en = $test$plusargs("VCD");
        if (dump_en) begin
            $dumpfile("sim/tb_fir_win_r.vcd");
            $dumpvars(0, tb_fir_win_r);
        end
    end
    localparam integer P  = 8;
    localparam integer K  = 8;
    localparam integer NS = 200;
    reg clk, rstn;
    reg we;
    reg signed [15:0] din;
    reg [2:0] gidx;
    wire signed [P*16-1:0] xg;
    // GATE: the synthesized netlist has the parameters baked in (tb_fir_win.v).
`ifdef GATE
    fir_win_r dut (
`else
    fir_win_r #(.P(P),
        .K(K)) dut (
`endif
        .clk(clk),
        .rstn(rstn),
        .we(we),
        .din(din),
        .gidx(gidx),
        .xg(xg)
    );
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end
    reg signed [15:0] stim [0:NS-1];
    integer errors, n, p, j, seed;
    function signed [15:0] xs;
        input integer idx;
        begin
            if (idx < 0 || idx >= NS) xs = 16'sd0;
            else                      xs = stim[idx];
        end
    endfunction
    task drive;
        input integer nidx;
        input integer jj;
        integer exp_n;
        begin
            @(negedge clk);
            if (nidx >= 0) begin we = 1'b1; din = stim[nidx]; end
            else           begin we = 1'b0; din = 16'sd0;      end
            gidx = jj[2:0];
            @(negedge clk);
            exp_n = (nidx >= 0) ? nidx : n;
            for (p = 0; p < P; p = p + 1) begin
                if (xg[p*16 +: 16] !== xs(exp_n - p - P*jj)) begin
                    $display("FAIL n=%0d j=%0d port=%0d got %0d exp %0d",
                             exp_n, jj, p, xg[p*16 +: 16], xs(exp_n - p - P*jj));
                    errors = errors + 1;
                end
            end
            we = 1'b0;
        end
    endtask
    initial begin
        errors = 0; seed = 32'h1357_9bdf;
        we = 0; din = 0; gidx = 0; rstn = 1;
        for (n = 0; n < NS; n = n + 1) begin
            stim[n] = $random(seed);
            if (stim[n] === -16'sd32768) stim[n] = 16'sd32767;
        end
        rstn = 0; repeat (2) @(negedge clk);
        if (xg !== {P*16{1'b0}}) begin
            $display("FAIL reset xg=%h", xg); errors = errors + 1;
        end
        rstn = 1; @(negedge clk);
        for (n = 0; n < NS; n = n + 1) begin
            drive(n, 0);
            for (j = 1; j < K; j = j + 1) drive(-1, j);
        end
        $display(" samples pushed %0d, group reads checked %0d (1 cycle late)",
                 NS, NS*K);
        if (errors == 0) $display(" RESULT: PASS");
        else             $display(" RESULT: FAIL (%0d)", errors);
        $finish;
    end
endmodule
