/* tb_fir_sync.v -- unit test for the dual-clock FIFO (fir_sync). The core
   regression can't catch a broken full flag (a gap-free stream never fills), so
   these tests hit fill/drain, ordered streaming, and stall recovery directly. */
`timescale 1ns / 1ps
module tb_fir_sync;
    integer dump_en;
    initial begin
        dump_en = $test$plusargs("VCD");
        if (dump_en) begin
            $dumpfile("sim/tb_fir_sync.vcd");
            $dumpvars(0, tb_fir_sync);
        end
    end
    localparam integer DW = 16;
    localparam integer AW = 3;
    localparam integer DEPTH = (1 << AW);
    reg  rstn, clkw, clkr;
    reg  we, re;
    reg  [DW-1:0] wdata;
    wire [DW-1:0] rdata;
    wire empty, full;
    // +define+GATE: the synthesized netlist has DW/AW fixed, so skip the params.
`ifdef GATE
    fir_sync dut (
`else
    fir_sync #(.DW(DW),
        .AW(AW)) dut (
`endif
        .rstn(rstn),
        .clk_w(clkw),
        .clk_r(clkr),
        .we(we),
        .wdata(wdata),
        .re(re),
        .rdata(rdata),
        .empty(empty),
        .full(full)
    );
    initial begin
        clkw = 1'b0;
        forever #5.0   clkw = ~clkw;
    end
    initial begin
        clkr = 1'b0; #0.31;
        forever #0.625 clkr = ~clkr;
    end
    integer wr_cnt;
    integer rd_exp;
    integer errors;
    integer nread;
    reg  prod_en;
    always @(*) begin
        we    = prod_en && !full;
        wdata = wr_cnt[DW-1:0];
    end
    always @(posedge clkw) begin
        if (rstn && we && !full) wr_cnt <= wr_cnt + 1;
    end
    reg  cons_en;
    always @(*) re = cons_en && !empty;
    always @(posedge clkr) begin
        if (rstn && re && !empty) begin
            nread <= nread + 1;
            if (rdata !== rd_exp[DW-1:0]) begin
                $display("FAIL order: got %0d expected %0d after %0d reads",
                         rdata, rd_exp, nread);
                errors = errors + 1;
            end
            rd_exp <= rd_exp + 1;
        end
    end
    task reset_dut;
        begin
            prod_en = 1'b0; cons_en = 1'b0;
            rstn    = 1'b0;
            wr_cnt  = 0; rd_exp = 0; nread = 0;
            repeat (4) @(posedge clkw);
            @(negedge clkw); rstn = 1'b1;
            repeat (4) @(posedge clkw);
        end
    endtask
    integer i, seed;
    initial begin
        errors = 0; seed = 32'h5eed_1234;
        reset_dut;
        if (empty !== 1'b1 || full !== 1'b0) begin
            $display("FAIL A: after reset empty=%b full=%b", empty, full);
            errors = errors + 1;
        end
        cons_en = 1'b0;
        prod_en = 1'b1;
        repeat (DEPTH + 4) @(posedge clkw);
        if (wr_cnt != DEPTH) begin
            $display("FAIL A: accepted %0d words, expected %0d", wr_cnt, DEPTH);
            errors = errors + 1;
        end
        if (full !== 1'b1) begin
            $display("FAIL A: full not asserted at depth");
            errors = errors + 1;
        end
        prod_en = 1'b0;
        rd_exp = 0; nread = 0;
        cons_en = 1'b1;
        repeat (DEPTH * 4) @(posedge clkr);
        if (nread != DEPTH) begin
            $display("FAIL A: read %0d words, expected %0d", nread, DEPTH);
            errors = errors + 1;
        end
        cons_en = 1'b0;
        repeat (8) @(posedge clkr);
        if (empty !== 1'b1) begin
            $display("FAIL A: empty not asserted after draining");
            errors = errors + 1;
        end
        $display(" Test A: %0d words in, %0d out, full/empty flags correct",
                 DEPTH, nread);
        reset_dut;
        cons_en = 1'b1;
        for (i = 0; i < 600; i = i + 1) begin
            prod_en = (($random(seed) & 32'h3) != 0);
            @(posedge clkw);
        end
        prod_en = 1'b0;
        repeat (64) @(posedge clkr);
        cons_en = 1'b0;
        if (wr_cnt != rd_exp || nread != wr_cnt) begin
            $display("FAIL B: wrote %0d, read %0d, expected %0d",
                     wr_cnt, nread, rd_exp);
            errors = errors + 1;
        end
        if (wr_cnt < 200) begin
            $display("FAIL B: only %0d words moved, test is not exercising the FIFO",
                     wr_cnt);
            errors = errors + 1;
        end
        $display(" Test B: %0d words streamed in order, no loss, no duplication",
                 nread);
        reset_dut;
        prod_en = 1'b1;
        cons_en = 1'b0;
        repeat (200) @(posedge clkw);
        prod_en = 1'b0;
        cons_en = 1'b1;
        repeat (200) @(posedge clkr);
        prod_en = 1'b1;
        repeat (200) @(posedge clkw);
        prod_en = 1'b0;
        repeat (200) @(posedge clkr);
        cons_en = 1'b0;
        if (wr_cnt != rd_exp || nread != wr_cnt) begin
            $display("FAIL C: wrote %0d, read %0d, expected %0d",
                     wr_cnt, nread, rd_exp);
            errors = errors + 1;
        end
        $display(" Test C: %0d words survived a 200-cycle stall then burst", nread);
        $display(" depth %0d, clkw 100 MHz, clkr 800 MHz", DEPTH);
        if (errors == 0) $display(" RESULT: PASS");
        else             $display(" RESULT: FAIL (%0d)", errors);
        $finish;
    end
    initial begin
        #5000000;
        $display("ERROR: timeout");
        $finish;
    end
endmodule
