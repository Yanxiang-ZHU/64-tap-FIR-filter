
`timescale 1ns/1ps
module t_period;
  localparam P=8,K=8,PW=20;
  reg clk1=0, clk2=0, rstn=0, dv=0; reg signed [15:0] din=0, cin=0; reg [5:0] caddr=0; reg cload=0;
  wire signed [15:0] dout; wire dvalid;
  always #5 clk1=~clk1;
  initial begin #0.31; forever #0.625 clk2=~clk2; end
  fir_core #(.P(P),.K(K),.PW(PW)) u(.rstn(rstn),.clk1(clk1),.clk2(clk2),.din(din),.din_valid(dv),
    .cin(cin),.caddr(caddr),.cload(cload),.dout(dout),.dout_valid(dvalid));
  integer nacc=0, nout=0, nclk=0, i, seed=7;
  real t_acc0, t_acc_last, t_out0, t_out_last;
  always @(posedge clk2) begin
    nclk = nclk + 1;
    if (u.smp_accept) begin
      if (nacc==0) t_acc0 = $realtime;
      t_acc_last = $realtime; nacc = nacc + 1;
    end
    if (dvalid) begin
      if (nout==0) t_out0 = $realtime;
      t_out_last = $realtime; nout = nout + 1;
    end
  end
  initial begin
    #50 rstn=1;
    @(negedge clk2);
    for(i=0;i<64;i=i+1) begin cin=i; caddr=i[5:0]; cload=1; @(negedge clk2); end
    cload=0;
    repeat(20) @(negedge clk2);
    for(i=0;i<1001;i=i+1) begin @(negedge clk1); din=$random(seed); dv=1; end
    @(negedge clk1); dv=0;
    repeat(40) @(negedge clk2);
    $display("accepts=%0d  outputs=%0d", nacc, nout);
    $display("accept period = %.4f ns  (%.2f clk2 cycles)", (t_acc_last-t_acc0)/(nacc-1), (t_acc_last-t_acc0)/(nacc-1)/1.25);
    $display("output period = %.4f ns  (%.2f clk2 cycles)", (t_out_last-t_out0)/(nout-1), (t_out_last-t_out0)/(nout-1)/1.25);
    $display("throughput = %.2f MS/s", 1000.0/((t_out_last-t_out0)/(nout-1)));
    $display("latency accept->output = %.4f ns", t_out0-t_acc0);
    $finish;
  end
endmodule
