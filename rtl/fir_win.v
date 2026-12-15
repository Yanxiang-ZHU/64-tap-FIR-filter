// fir_win.v
// The P=8 sample window. New samples land in rotating banks, so an accept only
// shifts one bank instead of the whole window; the read side undoes the
// rotation with an index add. P=8 only: the rotation counter is 3 bits.
module fir_win #(
    parameter integer P = 8,
    parameter integer K = 8
)(
    input  wire clk,
    input  wire rstn,
    input  wire we,
    input  wire signed [15:0] din,
    input  wire [2:0] gidx,
    output wire signed [P*16-1:0]  xg
);
    reg signed [15:0] bank [0:P-1][0:K-1];
    reg [2:0]  rot;
    wire [2:0] rsel = we ? (rot - 3'd1) : rot;
    wire [2:0] wbnk = rot - 3'd1;
    integer b, e, p;
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            rot <= 3'd0;
            for (b = 0; b < P; b = b + 1)
                for (e = 0; e < K; e = e + 1) 
                    bank[b][e] <= 16'sd0;
        end else if (we) begin
            rot <= wbnk;
            for (e = K-1; e > 0; e = e - 1)
                bank[wbnk][e] <= bank[wbnk][e - 1];
            bank[wbnk][0] <= din;
        end
    end
    reg [P*16-1:0] xg_r;
    always @(*) begin
        for (p = 0; p < P; p = p + 1) begin
            // tap 0 on the accept cycle reads din: the write has not landed yet
            if ((p == 0) && we && (gidx == 3'd0))
                xg_r[p*16 +: 16] = din;
            else
                xg_r[p*16 +: 16] = bank[(p + rsel) % P][gidx];
        end
    end
    assign xg = xg_r;
endmodule
