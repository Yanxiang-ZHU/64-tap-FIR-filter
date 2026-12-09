// This block stores the latest P*K samples in banks and returns one group of P samples
// each cycle. Rotating the banks avoids shifting the full window on every input.
module fir_win #(
    parameter integer P = 8,
    parameter integer K = 8
)(
    input  wire                    clk,
    input  wire                    rstn,
    input  wire                    we,
    input  wire signed [15:0]      din,
    input  wire [2:0]              gidx,
    output wire signed [P*16-1:0]  xg
);
    reg signed [15:0] bank [0:P-1][0:K-1];
    reg        [2:0]  rot;
    wire [2:0] rsel = we ? (rot - 3'd1) : rot;
    wire [2:0] wbnk = rot - 3'd1;
    integer b, e, p;
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            rot <= 3'd0;
            for (b = 0; b < P; b = b + 1)
                for (e = 0; e < K; e = e + 1) bank[b][e] <= 16'sd0;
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
            if ((p == 0) && we && (gidx == 3'd0))
                xg_r[p*16 +: 16] = din;
            else
                xg_r[p*16 +: 16] = bank[(p + rsel) % P][gidx];
        end
    end
    assign xg = xg_r;
endmodule
