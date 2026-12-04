// clk_switch.v：无毛刺时钟切换（glitch-free clock mux），在两个异步时钟之间切换
// 端口说明：
//   clk0    ：时钟 0
//   clk1    ：时钟 1（和 clk0 没有固定的频率、相位关系，互为异步）
//   rst     ：异步复位，高有效
//   sel     ：选择信号，0 选 clk0，1 选 clk1；可以在任意时刻变化（和两个时钟都不同步）
//   clk_out ：输出时钟
// 规格：
//   1. 稳定时：sel = 0 时 clk_out 和 clk0 一样，sel = 1 时 clk_out 和 clk1 一样
//   2. 无毛刺：切换过程中 clk_out 不能出现比两个时钟里较短的半个周期还窄的高电平或低电平
//   3. 切换过程中 clk_out 可以保持一段时间的低电平，之后再输出新时钟
//   4. 复位期间 clk_out = 0；复位释放后按 sel 输出对应的时钟
`timescale 1ns / 1ps
module clk_switch (
  input  wire clk0,
  input  wire clk1,
  input  wire rst,
  input  wire sel,
  output wire clk_out
);
  // TODO：按上面的规格实现（输出端口的 wire/reg 类型可以按需要修改）
  reg en0,en1;//对应时钟的门信号
  reg sync_sel0,sync_sel1,sync_en0,sync_en1;//同步后的选择信号和门信号

  //由于采用异步时钟，需要多一级上升沿寄存器，保证时钟间的同步
  //将clk1的信号同步到clk0（sel也需要同步，en1同步过去是sync_en1,sel同步过去是sync_sel0）
   always @(posedge clk0 or posedge rst) begin
    if(rst) begin
      sync_sel0<=0;
      sync_en1<=0;
    end
    else begin
      sync_sel0<=sel;
      sync_en1<=en1;
    end
  end
  //将sel和clk0的信号同步到clk1
  always @(posedge clk1 or posedge rst) begin 
    if(rst) begin
      sync_sel1<=0;
      sync_en0<=0;
    end
    else begin
      sync_sel1<=sel;
      sync_en0<=en0;
    end
  end

  //在下降沿的时候处理关门和开门
  //clk0
  always @(negedge clk0 or posedge rst) begin
    if(rst) begin
      en0<=0;
    end
    else begin
      //关门
      if(sync_sel0) begin
        en0<=0;
      end
      //开门
      if(!sync_sel0&&!sync_en1) begin
        en0<=1;
      end
    end
  end
  //clk1
  always @(negedge clk1 or posedge rst) begin
    if(rst) begin
      en1<=0;
    end
    else begin
      //关门
      if(!sync_sel1) begin
        en1<=0;
      end
      //开门
      if(sync_sel1&&!sync_en0) begin
        en1<=1;
      end
    end
  end

  //最终输出
  assign clk_out = (clk0 & en0) | (clk1 & en1);

endmodule
