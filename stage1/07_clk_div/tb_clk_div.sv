// tb_clk_div.sv：clk_div 的简单自检查 testbench
// 用法（在 WSL 中执行）：
//   cd /mnt/e/ic_verif/stage1/07_clk_div && cmd.exe /c run.bat tb_clk_div
// 同时例化 N = 2、3、4、5、7 五个分频器，检查每个输出的周期和高电平时间
`timescale 1ns / 1ps
module tb_clk_div;

  localparam real T_CLK = 10.0;  // 输入时钟周期（ns）

  logic clk;
  logic rst;
  logic clk_out_2, clk_out_3, clk_out_4, clk_out_5, clk_out_7;
  logic is_error_2=0,is_error_3=0,is_error_4=0,is_error_5=0,is_error_7=0;  // 复位检查是否出错

  clk_div #(.N(2)) u_div2 (.clk(clk), .rst(rst), .clk_out(clk_out_2));
  clk_div #(.N(3)) u_div3 (.clk(clk), .rst(rst), .clk_out(clk_out_3));
  clk_div #(.N(4)) u_div4 (.clk(clk), .rst(rst), .clk_out(clk_out_4));
  clk_div #(.N(5)) u_div5 (.clk(clk), .rst(rst), .clk_out(clk_out_5));
  clk_div #(.N(7)) u_div7 (.clk(clk), .rst(rst), .clk_out(clk_out_7));

  // TODO：产生输入时钟（周期 T_CLK）
  initial begin
    clk=0;
    forever #(T_CLK/2) clk=~clk;
  end

  // TODO：对每个分频输出，测量它的周期和高电平时间，和期望值比较
  //       期望：周期 = N * T_CLK，高电平时间 = N * T_CLK / 2
  //       每个输出至少连续检查 10 个周期；不对就报错并打印实际值和期望值
  localparam int CHECK_NUM = 10;                // 每个输出检查的周期数
  int err_2=0,err_3=0,err_4=0,err_5=0,err_7=0;  // 测量错误次数
  int chk_2=0,chk_3=0,chk_4=0,chk_5=0,chk_7=0;  // 实际检查的周期数

  // 两个实数差的绝对值：比较时间时允许一点舍入误差
  function automatic real diff(real a, real b);
    return (a > b) ? (a - b) : (b - a);
  endfunction

  // 测量一个分频输出：MEASURE(被测信号, 分频系数N, 错误计数变量, 检查周期计数变量)
  //
  // 为什么用宏而不用 task：
  //   原来写成 task automatic measure(ref logic sig, ...)，Vivado xsim 编译报错
  //   "variable 'clk_out_2' might have multiple concurrent drivers"：
  //   clk_out_2 已被 u_div2 的输出端口连续驱动，ref 参数在 task 里可写，xsim 把它也算成一个驱动。
  //   改成 const ref 能编过，但 xsim 不会因 ref 参数上的变化唤醒 @(posedge sig)，一个周期都测不到。
  //   用宏展开后，@(posedge clk_out_2) 直接写在 initial 块里，不经过 task 参数，xsim 能正确处理。
  //
  // 宏的写法注意：
  //   每行末尾 \ 续行；宏体里不能写 // 注释（会把后面续上的内容一起注释掉）
  //   局部变量在 begin 块里声明，5 次展开各有一份，互不干扰
  //   期望高电平用 N * T_CLK / 2，不能写 N/2*T_CLK（N/2 按整数算，3/2=1）
  //   流程：先等第一个上升沿记时间，之后每轮 下降沿 -> 上升沿，
  //         周期 = 两个上升沿之差，高电平 = 下降沿 - 前一个上升沿
  `define MEASURE(SIG, N, ERR, CHK) \
  begin \
    realtime t_rise_prev, t_rise, t_fall; \
    realtime exp_period, exp_high; \
    exp_period = N * T_CLK; \
    exp_high   = N * T_CLK / 2; \
    @(posedge SIG); \
    t_rise_prev = $realtime; \
    repeat(CHECK_NUM) begin \
      @(negedge SIG); t_fall = $realtime; \
      @(posedge SIG); t_rise = $realtime; \
      CHK++; \
      if (diff(t_rise - t_rise_prev, exp_period) > 0.001) begin \
        ERR++; \
        $display("ERROR N=%0d 周期：实际 %0.3f ns，期望 %0.3f ns（时间 %0t）", N, t_rise - t_rise_prev, exp_period, $time); \
      end \
      if (diff(t_fall - t_rise_prev, exp_high) > 0.001) begin \
        ERR++; \
        $display("ERROR N=%0d 高电平：实际 %0.3f ns，期望 %0.3f ns（时间 %0t）", N, t_fall - t_rise_prev, exp_high, $time); \
      end \
      t_rise_prev = t_rise; \
    end \
  end

  initial begin
    int total_err;
    // TODO：复位几个周期；复位期间检查 5 个输出都为 0
    rst=1'b1;
    repeat(2) @(posedge clk);
    if(clk_out_2!==0) is_error_2=1;   // 用 !== 0，X 也会报错
    if(clk_out_3!==0) is_error_3=1;
    if(clk_out_4!==0) is_error_4=1;
    if(clk_out_5!==0) is_error_5=1;
    if(clk_out_7!==0) is_error_7=1;
    // TODO：释放复位，跑足够长的时间，让每个输出都测满 10 个周期
    @(negedge clk);
    rst = 1'b0;

    // 5 个测量并行跑，同时设超时：谁先结束就往下走（join_any）
    // 输出卡住不翻转时，MEASURE 会一直等，靠超时结束仿真
    // N=7 测满约 77 拍，超时给 200 拍
    fork
      begin
        fork
          `MEASURE(clk_out_2, 2, err_2, chk_2)
          `MEASURE(clk_out_3, 3, err_3, chk_3)
          `MEASURE(clk_out_4, 4, err_4, chk_4)
          `MEASURE(clk_out_5, 5, err_5, chk_5)
          `MEASURE(clk_out_7, 7, err_7, chk_7)
        join
      end
      begin
        repeat(200) @(posedge clk);
        $display("ERROR 超时：有分频输出没有测满 %0d 个周期", CHECK_NUM);
      end
    // join_any：任意一个分支结束就往下走（join 等全部，join_none 不等）
    // disable fork：杀掉 fork 出来还没结束的分支
    // 配合使用 = 测量和超时谁先完成用谁，另一个取消
    join_any
    disable fork;   // 结束还在跑的另一个分支
    
    // 没测满也算错
    if(chk_2<CHECK_NUM) err_2++;
    if(chk_3<CHECK_NUM) err_3++;
    if(chk_4<CHECK_NUM) err_4++;
    if(chk_5<CHECK_NUM) err_5++;
    if(chk_7<CHECK_NUM) err_7++;

    // TODO：打印每个分频器的检查结果，最后打印一行汇总（全部正确打印 PASS，否则打印 ERROR 和错误个数）
    $display("N=2：复位检查错误 %0b，检查周期数 %0d，测量错误 %0d", is_error_2, chk_2, err_2);
    $display("N=3：复位检查错误 %0b，检查周期数 %0d，测量错误 %0d", is_error_3, chk_3, err_3);
    $display("N=4：复位检查错误 %0b，检查周期数 %0d，测量错误 %0d", is_error_4, chk_4, err_4);
    $display("N=5：复位检查错误 %0b，检查周期数 %0d，测量错误 %0d", is_error_5, chk_5, err_5);
    $display("N=7：复位检查错误 %0b，检查周期数 %0d，测量错误 %0d", is_error_7, chk_7, err_7);
    total_err = is_error_2 + is_error_3 + is_error_4 + is_error_5 + is_error_7
              + err_2 + err_3 + err_4 + err_5 + err_7;
    if(total_err == 0)
      $display("PASS div2Chk:%0d,div3Chk:%0d,div4Chk:%0d,div5Chk:%0d,div7Chk:%0d", chk_2, chk_3, chk_4, chk_5, chk_7);
    else
      $display("ERROR errCnt:%0d,div2Err:%0d,div3Err:%0d,div4Err:%0d,div5Err:%0d,div7Err:%0d",
               total_err, is_error_2+err_2, is_error_3+err_3, is_error_4+err_4, is_error_5+err_5, is_error_7+err_7);
    $finish;
  end

endmodule
