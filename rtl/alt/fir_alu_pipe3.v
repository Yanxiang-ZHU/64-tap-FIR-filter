// This arithmetic unit multiplies and accumulates one group of taps per cycle, then
// rounds and saturates the result. Its three pipeline stages shorten the combinational
// paths.
module fir_alu_pipe3 #(
    parameter integer P    = 8,
    parameter integer PW   = 20,
    parameter integer ACCW = 32
)(
    input  wire                     clk,
    input  wire                     rstn,
    input  wire                     start,
    input  wire                     last,
    input  wire signed [P*16-1:0]   xg,
    input  wire signed [P*16-1:0]   cg,
    output reg  signed [ACCW-1:0]   acc_o,
    output reg  signed [15:0]       y,
    output reg                      y_valid
);
    localparam integer PSH = 30 - (PW - 2);
    localparam integer OSH = (PW - 2) - 9;
    wire signed [PW-1:0] prodw [0:P-1];
    genvar gi;
    generate
        for (gi = 0; gi < P; gi = gi + 1) begin : g_mac
            wire signed [15:0] x_i = xg[gi*16 +: 16];
            wire signed [15:0] c_i = cg[gi*16 +: 16];
            wire signed [31:0] p30 = x_i * c_i;
            if (PSH > 0) begin : g_round
                /* verilator lint_off UNUSEDSIGNAL */
                wire signed [31:0] p30r = p30 + (32'sd1 <<< (PSH-1));
                /* verilator lint_on UNUSEDSIGNAL */
                assign prodw[gi] = p30r[PW+PSH-1 : PSH];
            end else begin : g_full
                assign prodw[gi] = p30[PW-1:0];
            end
        end
    endgenerate
    reg signed [PW-1:0] prod [0:P-1];
    reg                 start_s1, last_s1;
    integer i;
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            start_s1 <= 1'b0;
            last_s1  <= 1'b0;
            for (i = 0; i < P; i = i + 1) prod[i] <= {PW{1'b0}};
        end else begin
            start_s1 <= start;
            last_s1  <= last;
            for (i = 0; i < P; i = i + 1) prod[i] <= prodw[i];
        end
    end
    wire signed [PW:0]   s10 = prod[0] + prod[1];
    wire signed [PW:0]   s11 = prod[2] + prod[3];
    wire signed [PW:0]   s12 = prod[4] + prod[5];
    wire signed [PW:0]   s13 = prod[6] + prod[7];
    wire signed [PW+1:0] s20 = s10 + s11;
    wire signed [PW+1:0] s21 = s12 + s13;
    wire signed [PW+2:0] sum = s20 + s21;
    reg  signed [PW+2:0] sum_r;
    reg                  start_s2, last_s2;
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            start_s2 <= 1'b0;
            last_s2  <= 1'b0;
            sum_r    <= {(PW+3){1'b0}};
        end else begin
            start_s2 <= start_s1;
            last_s2  <= last_s1;
            sum_r    <= sum;
        end
    end
    wire signed [ACCW-1:0] sumx = {{(ACCW-(PW+3)){sum_r[PW+2]}}, sum_r};
    wire signed [ACCW-1:0] acc_sum = acc_o + sumx;
    wire signed [ACCW-1:0] half    = {{(ACCW-1){1'b0}}, 1'b1} <<< (OSH-1);
    wire signed [ACCW-1:0] acc_rnd = acc_sum + half;
    wire signed [ACCW-1:0] acc_sh  = acc_rnd >>> OSH;
    wire signed [15:0] y_sat = (acc_sh >  32'sd 32767) ?  16'sd 32767 :
                               (acc_sh < -32'sd 32768) ? -16'sd 32768 :
                                                         acc_sh[15:0];
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            acc_o   <= {ACCW{1'b0}};
            y       <= 16'sd0;
            y_valid <= 1'b0;
        end else begin
            y_valid <= 1'b0;
            if (last_s2) begin
                y       <= y_sat;
                y_valid <= 1'b1;
                acc_o   <= {ACCW{1'b0}};
            end else if (start_s2) begin
                acc_o   <= sumx;
            end else begin
                acc_o   <= acc_sum;
            end
        end
    end
endmodule
