// This block passes input samples between two clock domains using a small asynchronous
// FIFO. Gray-coded pointers keep the read and write positions safe to synchronize.
module fir_sync #(
    parameter integer DW  = 16,
    parameter integer AW  = 3
)(
    input  wire            rstn,
    input  wire            clk_w,
    input  wire            clk_r,
    input  wire            we,
    input  wire [DW-1:0]   wdata,
    input  wire            re,
    output wire [DW-1:0]   rdata,
    output wire            empty,
    output wire            full
);
    localparam integer PW = AW + 1;
    reg  [DW-1:0] mem [0:(1<<AW)-1];
    reg  [PW-1:0] wbin, wgray, rbin, rgray;
    reg  [PW-1:0] wq1, wq2;
    reg  [PW-1:0] rq1, rq2;
    wire [PW-1:0] wbin_nx, wgray_nx, rbin_nx, rgray_nx;
    wire          winc, rinc;
    function [PW-1:0] gray;
        input [PW-1:0] b;
        begin
            gray = b ^ (b >> 1);
        end
    endfunction
    assign winc     = we && !full;
    assign rinc     = re && !empty;
    assign wbin_nx  = wbin  + {{(PW-1){1'b0}}, winc};
    assign wgray_nx = gray(wbin_nx);
    assign rbin_nx  = rbin  + {{(PW-1){1'b0}}, rinc};
    assign rgray_nx = gray(rbin_nx);
    // Full is detected by inverting the two highest synchronized Gray bits.
    assign full  = (wgray == {~rq2[PW-1], ~rq2[PW-2], rq2[PW-3:0]});
    assign empty = (rgray == wq2);
    assign rdata = mem[rbin[AW-1:0]];
    always @(posedge clk_w or negedge rstn) begin
        if (!rstn) begin
            wbin <= {PW{1'b0}};
            wgray <= {PW{1'b0}};
            rq1   <= {PW{1'b0}};
            rq2   <= {PW{1'b0}};
        end else begin
            if (winc) mem[wbin[AW-1:0]] <= wdata;
            wbin  <= wbin_nx;
            wgray <= wgray_nx;
            rq1   <= rgray;
            rq2   <= rq1;
        end
    end
    always @(posedge clk_r or negedge rstn) begin
        if (!rstn) begin
            rbin <= {PW{1'b0}};
            rgray <= {PW{1'b0}};
            wq1  <= {PW{1'b0}};
            wq2  <= {PW{1'b0}};
        end else begin
            rbin  <= rbin_nx;
            rgray <= rgray_nx;
            wq1   <= wgray;
            wq2   <= wq1;
        end
    end
endmodule
