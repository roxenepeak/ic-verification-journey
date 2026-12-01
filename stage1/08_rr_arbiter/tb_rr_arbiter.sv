// tb_rr_arbiter.sv：rr_arbiter 的简单自检查 testbench
// 用法（在 WSL 中执行）：
//   cd /mnt/e/ic_verif/stage1/08_rr_arbiter && cmd.exe /c run.bat tb_rr_arbiter
//   带种子：cmd.exe /c run.bat tb_rr_arbiter 123
// 例化 N = 4 的仲裁器
`timescale 1ns / 1ps
module tb_rr_arbiter;

  localparam int N = 4;

  logic         clk;
  logic         rst;
  logic [N-1:0] req;
  logic [N-1:0] grant;

  int error_cnt = 0;
  int check_cnt = 0;   // 检查次数

  rr_arbiter #(.N(N)) u_dut (.clk(clk), .rst(rst), .req(req), .grant(grant));

  // TODO：产生时钟
  initial begin
    clk = 0;
    forever #10 clk = ~clk;//时钟周期20ns
  end
  // TODO：参考模型：按规格算出每一拍期望的 grant，并维护期望的优先级
  //dut中采用掩码法，tb采用双倍拼接法
  wire [2*N-1:0] double_req;
  wire [2*N-1:0] double_grant;
  wire [N-1:0] exp_grant;
  reg [N-1:0] pri;
  assign double_req = {2{req}};
  assign double_grant = double_req & (~double_req+pri);
  assign exp_grant = double_grant[2*N-1:N] | double_grant[N-1:0];
  always @(posedge clk) begin 
    if(rst) pri<=1;
    else if(exp_grant) pri<={exp_grant[N-2:0],exp_grant[N-1]}; 
  end
  // TODO：每一拍检查
  //       1. grant 和参考模型一致
  //       2. grant 是 one-hot 或全 0；只授权给正在请求的路；有请求时一定有授权
  //       不对就报错并打印 req、grant 实际值和期望值
  task automatic check();
      check_cnt++;
      if (grant !== exp_grant                    // 和参考模型不一致
      || (req === 0 && grant !== 0)          // 没请求却授权了
      || (req !== 0 && grant === 0)          // 有请求却没授权
      || !$onehot0(grant)) begin             // 不是独热码（多位为 1）
      error_cnt++;
      $display("ERROR %0t req:%b grant:%b exp_grant:%b", $time, req, grant, exp_grant);
    end
  endtask

  initial begin 
    int seed = 1;
    $value$plusargs("seed=%0d",seed);
    $display("seed=%0d",seed);
    process::self.srandom(seed);
    // TODO：主流程
    //       1. 复位
    rst=1'b1;req=0;
    repeat(2) @(posedge clk);
    check();
    //       2. 定向：每次只有一路请求（4 路各测一次），grant 应等于那一路
    @(negedge clk);
    rst=1'b0;req = 4'd1;
    @(posedge clk);
    check();
    @(negedge clk);
    rst=1'b0;req = 4'd2;
    @(posedge clk);
    check();
    @(negedge clk);
    rst=1'b0;req = 4'd4;
    @(posedge clk);
    check();
    @(negedge clk);
    rst=1'b0;req = 4'd8;
    @(posedge clk);
    check();
    //       3. 定向：4 路一直同时请求，连续若干拍，grant 应按 0 -> 1 -> 2 -> 3 -> 0 轮转
    @(negedge clk);
    rst=1'b0;req = 4'b1111;
    repeat(5) begin
      @(posedge clk);
      check();
    end
    //       4. 定向：只有两路一直请求（比如第 1 路和第 3 路），两路应交替得到授权
    @(negedge clk);
    rst=1'b0;req=4'b1010;
    repeat(5) begin
      @(posedge clk);
      check();
    end
    //       5. 随机：req 随机若干百拍（支持 +seed= 传种子）
    repeat(500) begin
      @(negedge clk);
      rst=1'b0;req=$urandom();
      @(posedge clk);
      check();
    end
    //       6. 打印一行汇总：全部正确打印 PASS 和检查次数，否则打印 ERROR 和错误个数
    if (error_cnt == 0) $display("PASS seed:%0d,checkCnt:%0d", seed, check_cnt);
    else                $display("ERROR seed:%0d,errCnt:%0d,checkCnt:%0d", seed, error_cnt, check_cnt);
  $finish;
  end
endmodule
