// This testbench checks the registered coefficient memory, including address mapping
// and read timing. It also verifies that writes do not disturb other reads.
`timescale 1ns / 1ps
module tb_fir_cmem_r;
    integer dump_en;
    initial begin
        dump_en = $test$plusargs("VCD");
        if (dump_en) begin
            $dumpfile("sim/tb_fir_cmem_r.vcd");
            $dumpvars(0, tb_fir_cmem_r);
        end
    end
    localparam integer P  = 8;
    localparam integer K  = 8;
    localparam integer NW = 64;
    reg clk;
    reg we;
    reg [5:0] waddr;
    reg signed [15:0] wdata;
    reg [2:0] gidx;
    wire signed [P*16-1:0] cg;
    // GATE: see tb_fir_win.v -- the netlist carries fixed parameters.
`ifdef GATE
    fir_cmem_r dut (
`else
    fir_cmem_r #(.P(P),
        .K(K)) dut (
`endif
        .clk(clk),
        .we(we),
        .waddr(waddr),
        .wdata(wdata),
        .gidx(gidx),
        .cg(cg)
    );
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end
    reg signed [15:0] coef [0:NW-1];
    integer errors, i, p, j;
    integer seed;
    task check_group;
        input integer jj;
        begin
            @(negedge clk);
            gidx = jj[2:0];
            @(negedge clk);
            for (p = 0; p < P; p = p + 1) begin
                if (cg[p*16 +: 16] !== coef[p + P*jj]) begin
                    $display("FAIL group=%0d bank=%0d got %0d exp %0d",
                             jj, p, cg[p*16 +: 16], coef[p + P*jj]);
                    errors = errors + 1;
                end
            end
        end
    endtask
    initial begin
        errors = 0; seed = 32'hc0de_1234;
        we = 0; waddr = 0; wdata = 0; gidx = 0;
        for (i = 0; i < NW; i = i + 1) begin
            coef[i] = $random(seed);
            if (coef[i] == -16'sd32768) coef[i] = 16'sd32767;
        end
        repeat (2) @(negedge clk);
        for (i = 0; i < NW; i = i + 1) begin
            @(negedge clk);
            we    = 1'b1;
            waddr = i[5:0];
            wdata = coef[i];
        end
        @(negedge clk);
        we = 1'b0;
        for (j = 0; j < K; j = j + 1) check_group(j);
        @(negedge clk);
        waddr = 6'd0; wdata = 16'sd1234; we = 1'b1;
        gidx  = 3'd5;
        @(negedge clk);
        we = 1'b0;
        @(negedge clk);
        for (p = 0; p < P; p = p + 1) begin
            if (cg[p*16 +: 16] !== coef[p + P*5]) begin
                $display("FAIL read disturbed bank=%0d", p);
                errors = errors + 1;
            end
        end
        coef[0] = 16'sd1234;
        check_group(0);
        if (cg[0 +: 16] !== 16'sd1234) begin
            $display("FAIL write-through got %0d exp 1234", cg[0 +: 16]);
            errors = errors + 1;
        end
        $display(" capacity %0d x 16b in %0d banks x %0d entries", P*K, P, K);
        $display(" transpose: bank(i mod %0d), entry(i div %0d)", P, P);
        $display(" read data registered: 1 cycle late");
        if (errors == 0) $display(" RESULT: PASS");
        else             $display(" RESULT: FAIL (%0d)", errors);
        $finish;
    end
endmodule
