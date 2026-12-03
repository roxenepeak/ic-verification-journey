// tb_skid_buffer.sv：skid_buffer 的简单自检查 testbench
// 用法（在 WSL 中执行）：
//   cd /mnt/e/ic_verif/stage1/09_skid_buffer && cmd.exe /c run.bat tb_skid_buffer
//   带种子：cmd.exe /c run.bat tb_skid_buffer 123
// 例化 DW = 8 的 skid buffer
`timescale 1ns / 1ps
module tb_skid_buffer;

  localparam int DW = 8;

  logic          clk;
  logic          rst;
  logic          in_valid;
  logic          in_ready;
  logic [DW-1:0] in_data;
  logic          out_valid;
  logic          out_ready;
  logic [DW-1:0] out_data;

  skid_buffer #(.DW(DW)) u_dut (
    .clk(clk), .rst(rst),
    .in_valid(in_valid), .in_ready(in_ready), .in_data(in_data),
    .out_valid(out_valid), .out_ready(out_ready), .out_data(out_data)
  );

  logic [DW-1:0] data_fifo[$];//记录上游握手成功时候的数据
  logic [DW-1:0] temp_out_data;
  int error_cnt = 0;
  int out_cnt = 0;   //下游握手成功的次数（传输个数）
  logic pre_out_valid,pre_out_ready;
  logic [DW-1:0] pre_out_data;

  // TODO：产生时钟
  initial begin
     clk = 0;
     forever #10 clk = ~clk;
  end

  // 【新增】超时：DUT 卡住（比如 in_ready 一直为 0）时 send_data 会一直等，到时间强制结束
  initial begin
    #1ms;
    $display("ERROR 超时：仿真 1ms 还没结束");
    $finish;
  end

  // TODO：上游驱动：按握手规则发数据（in_valid 拉高后，没握手成功前 in_valid 和 in_data 保持不变）
  //       in_valid 出现的概率可调
  task automatic send_data(int valid_prob);
    @(negedge clk);
    in_valid = ($urandom_range(99,0)<valid_prob);//控制出现概率
    in_data = $urandom();
    //不正常的情况，需要等待握手
    while(in_ready!==1'b1) @(negedge clk);//为啥不用上升沿：用上升沿如果需要等待则会空一个周期才会将in_valid置0，无法保证连续发送
    //正常情况是下一个上升沿过后in_valid置0，保证能连续发送
    @(posedge clk);
    #1;
    in_valid = 0;
  endtask

  // TODO：下游驱动：out_ready 随机，出现的概率可调
  task automatic receive_data(int ready_prob);
    @(negedge clk);
    out_ready = ($urandom_range(99,0)<ready_prob);
    @(posedge clk);
    #1;
    out_ready = 0;
  endtask

  // TODO：记分板：上游握手成功时记下数据；下游握手成功时按顺序比对，不对就报错并打印实际值和期望值
  // TODO：每拍检查协议：out_valid = 1 且 out_ready = 0 时，下一拍 out_valid 仍为 1、out_data 不变
  always @(posedge clk) begin
    if(rst) begin //清空数据队列
      data_fifo.delete();
      pre_out_valid <= 0;
    end
    else begin 
      //下游取出数据，需要先取出数据再记下数据，因为当拍记下的数据当拍不能取出（data_fifo是阻塞赋值，如果先记下数据，下游可能会取出当拍计入的数据）
      if(out_valid===1'b1&&out_ready===1'b1) begin//out_valid=1才说明取出的数据有效
        out_cnt++;
        temp_out_data = data_fifo.pop_front();
        if(temp_out_data!==out_data) begin 
          error_cnt++;
          $display("ERROR %0t: out_data:%0d exp_data:%0d", $time, out_data, temp_out_data);
        end
      end
      //上游记下数据
      if(in_valid===1'b1&&in_ready===1'b1) begin 
        data_fifo.push_back(in_data);
      end
      //每拍的协议检查
      pre_out_valid<=out_valid;
      pre_out_ready<=out_ready;
      pre_out_data<=out_data;//采用非阻塞赋值，这拍末尾写入，方便这拍比较
      if(pre_out_valid===1'b1&&pre_out_ready===1'b0) begin
        if(out_valid!==1'b1||out_data!==pre_out_data) error_cnt++;
      end
    end
  end


  initial begin 
    int seed = 1;
    int cnt_before;   //满吞吐段开始前的传输个数
    //上游发完之后需要通知下游，上游没有发送完下游不能停止接收
    //如果上游没有发送完，下游停止接收了，in_ready=0发送不进去会导致一直卡在send_data函数中
    int send_done = 0;//上游发完的标志
    $value$plusargs("seed=%0d",seed);
    $display("seed=%0d",seed);
    process::self.srandom(seed);
    // TODO：主流程
    //       1. 复位，检查复位后 out_valid = 0、in_ready = 1
    rst=1'b1;in_data=0;in_valid=0;out_ready=0;
    repeat(2) @(posedge clk);
    if(out_valid!==0||in_ready!==1) error_cnt++;
    @(negedge clk);
    rst = 1'b0;
    //       2. 满吞吐：上游一直有数据、下游一直 ready，连续传若干个数据，检查每拍都能传一个
    cnt_before = out_cnt;
    fork
      repeat(50) send_data(100);
      repeat(50) receive_data(100);
    join
    //50 拍里第 1 拍数据还没到输出，应该正好出来 49 个；半吞吐的 DUT 只有 25 个左右
    if(out_cnt - cnt_before != 49) begin
      error_cnt++;
      $display("ERROR 满吞吐：50 拍只传了 %0d 个，期望 49 个", out_cnt - cnt_before);
    end
    //       3. 下游反压：下游 ready 随机，上游一直有数据
    fork
      begin repeat(50) send_data(100); send_done = 1; end
      while(send_done!==1) receive_data(50);
    join
    send_done=0;
    //       4. 两边都随机：上游 valid 和下游 ready 都随机，共传约 1000 个数据（支持 +seed= 传种子）
    fork
      begin repeat(2000) send_data(50); send_done =1; end
      while(send_done!==1) receive_data(50);
    join
    send_done=0;
    //       5. 结束：停止发送，等所有数据从下游出来，检查记分板里没有剩余
    repeat(2000) receive_data(100);
    if(data_fifo.size()!==0) error_cnt++;
    //       6. 打印一行汇总：全部正确打印 PASS，否则打印 ERROR 和错误个数；加超时，卡住也要结束
    if(error_cnt == 0) $display("PASS seed:%0d,transCnt:%0d", seed, out_cnt);  
    else               $display("ERROR seed:%0d,errCnt:%0d", seed, error_cnt);
    $finish;
  end
endmodule