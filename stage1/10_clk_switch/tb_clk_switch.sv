// tb_clk_switch.sv：clk_switch 的简单自检查 testbench
// 用法（在 WSL 中执行）：
//   cd /mnt/e/ic_verif/stage1/10_clk_switch && cmd.exe /c run.bat tb_clk_switch
//   带种子：cmd.exe /c run.bat tb_clk_switch 123
`timescale 1ns / 1ps
module tb_clk_switch;

  localparam real T_CLK0 = 10.0;  // clk0 周期（ns）
  localparam real T_CLK1 = 16.0;  // clk1 周期（ns），和 clk0 不成整数倍

  logic clk0;
  logic clk1;
  logic rst;
  logic sel;
  logic clk_out;

  clk_switch u_dut (.clk0(clk0), .clk1(clk1), .rst(rst), .sel(sel), .clk_out(clk_out));
  real pre_time;//clk_out上一次时钟沿到达的时间
  real d_time;//clk_out上一次时钟沿和当前时钟沿到达的时间差，用于统计是否产生毛刺
  int error_cnt = 0;
  real time1,time2;
  int switch_cnt = 0;//sel 真正发生变化（切换）的次数，汇总用

  //统计切换次数：复位释放后 sel 每变化一次算一次切换（随机时 sel 可能和原来相同，不算）
  always @(sel) begin
    if(rst===1'b0) switch_cnt++;
  end

  //超时保护：DUT 卡住、clk_out 不翻转时，check 会一直等边沿，靠这里结束仿真
  initial begin
    #1000000;
    $display("ERROR timeout");
    $finish;
  end

  // TODO：产生 clk0、clk1 两个时钟（周期见上面的参数，两个时钟的起始相位不同）
  initial begin
    clk0=0;
    forever #(T_CLK0/2) clk0=~clk0;
  end
  initial begin
    clk1=0;
    //保证起始相位不同
    #(T_CLK1/4);
    forever #(T_CLK1/2) clk1=~clk1;
  end

  // TODO：毛刺检查：测量 clk_out 每一段高电平和低电平的宽度，
  //       比两个时钟里较短的半个周期还窄就报错（打印时间和宽度） 
  always @(clk_out or posedge rst) begin//上升沿和下降沿都需要触发
    if(rst!==0) begin//复位的时候不需要检查但是需要记录这一个时钟沿的到达时间（rst是X的时候也需要进入）
      //0 时刻 rst 可能还没被赋值、仍是 X，这时 clk_out 从 X 变 0 触发检查。如果不把 X 当复位处理，pre_time=0 会算出 d_time=0，误报一个毛刺
      pre_time<=$time;
    end
    else begin 
      pre_time<=$time;
      d_time = $time - pre_time;
      if(d_time < (T_CLK0<T_CLK1 ? T_CLK0 : T_CLK1)/2) begin
        error_cnt++;
        $display("time:%0d,d_time:%0.3f",$time,d_time);
      end
    end
  end

  // TODO：稳定检查：每次切换后等 clk_out 稳定下来，测几个周期，周期应等于当前选中时钟的周期
  task automatic check(real T_clk_out);
    time1=0;time2=0;
    repeat(5) begin
      @(posedge clk_out);//记录第一次上升沿的时间
      time1 = $time;
      @(posedge clk_out);//记录第二次上升沿的时间
      time2 = $time;
      //比较周期是否等于当前选中时钟的周期
      if((time2-time1)!=T_clk_out) begin
        error_cnt++;
      end
    end
  endtask

  initial begin
    int seed = 1;
    $value$plusargs("seed=%0d",seed);
    $display("seed=%0d",seed);
    process::self.srandom(seed);
    // TODO：主流程
    //       1. 复位，检查复位期间 clk_out = 0
    rst=1'b1;sel=0;
    repeat(2) @(posedge clk1);
    if(clk_out!==0) error_cnt++;
    //       2. sel = 0 → 1 → 0 各切换一次，每次切换后做稳定检查
    @(negedge clk0);
    rst=1'b0;                                        // 先只释放复位，sel 保持 0
    repeat(3) @(posedge clk0); repeat(3) @(posedge clk1);//先在旧时钟域关门，再在新时钟域开门，为两个时钟域都留足充足的时间
    check(T_CLK0);

    sel=1;                                           // 0 → 1
    repeat(3) @(posedge clk0); repeat(3) @(posedge clk1);   // 两个时钟域都等够，切换完成
    check(T_CLK1);

    sel=0;                                           // 1 → 0
    repeat(3) @(posedge clk0); repeat(3) @(posedge clk1);
    check(T_CLK0);
    //       3. 随机时刻切换 sel 若干次（时刻不和任何时钟沿对齐，支持 +seed= 传种子）
    repeat (100) begin 
      #($urandom_range(1,999)/100.0);              //随机等 0.01～9.99 ns，sel 不和时钟沿对齐
      sel = $urandom();
      repeat(3) @(posedge clk0); repeat(3) @(posedge clk1);
      if(sel===1) check(T_CLK1);
      else check(T_CLK0);
    end
    //       4. 打印一行汇总：全部正确打印 PASS 和切换次数，否则打印 ERROR 和错误个数；加超时
    if(error_cnt==0) $display("PASS seed:%0d,switchCnt:%0d", seed, switch_cnt);
    else             $display("ERROR seed:%0d,errCnt:%0d,switchCnt:%0d", seed, error_cnt, switch_cnt);
  $finish;
  end
endmodule
