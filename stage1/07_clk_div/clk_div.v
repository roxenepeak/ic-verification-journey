// clk_div.v：任意整数分频器，输出 50% 占空比
// 参数：
//   N ：分频系数，整数，N >= 2，可以是偶数也可以是奇数
// 端口说明：
//   clk     ：输入时钟
//   rst     ：同步复位，高有效
//   clk_out ：分频后的时钟
// 规格：
//   1. clk_out 的周期 = N 个 clk 周期
//   2. clk_out 的占空比严格为 50%：高电平时间 = 低电平时间 = N/2 个 clk 周期（N 为奇数时是“几个半”周期）
//   3. 同一个模块要同时支持 N 为偶数和 N 为奇数
//   4. 复位期间 clk_out = 0；复位释放后开始分频
`timescale 1ns / 1ps
module clk_div #(
  parameter N = 3
) (
  input  wire clk,
  input  wire rst,
  output wire clk_out
);
  // TODO：按上面的规格实现（输出端口的 wire/reg 类型可以按需要修改）
  reg clk_out_even;
  wire clk_out_odd;//奇偶分频后的时钟
  integer count_even=0,count_odd=0;

  assign clk_out = (N%2==0)?clk_out_even:clk_out_odd;
  //偶分频
  //偶分频很简单，每次打N/2拍让输出时钟翻转即可
  always @(posedge clk) begin 
    if(rst) begin
      clk_out_even<=0;
      count_even<=0;
    end
    else begin 
      if(count_even==(N/2-1)) begin 
        count_even<=0;
        clk_out_even<=~clk_out_even;
      end
      else count_even<=count_even+1;
    end
  end

  //奇分频
  //奇分频且需要占空比为50%有点麻烦
  //需要先产生clk_p，高电平（N-1）/2拍，低电平（N+1）/2拍
  reg clk_p,clk_n;
  always @(posedge clk) begin
    if(rst) begin
      clk_p<=0;
      count_odd<=0;
    end
    else begin 
      if(clk_p) begin//如果clk_p是高，计数（N-1）/2拍翻转
        if(count_odd==(N-1)/2-1) begin
          count_odd<=0;
          clk_p<=0;
        end
        else count_odd<=count_odd+1;
      end
      else begin//如果clk_p是低，计数（N+1）/2拍翻转 
        if(count_odd==(N+1)/2-1) begin 
          count_odd<=0;
          clk_p<=1;
        end
        else count_odd<=count_odd+1;
      end
    end
  end
  //再将clk_p打一拍得到clk_n（注意这里是下降沿打一拍）
  always @(negedge clk) begin 
    if(rst) clk_n<=0;
    else clk_n<=clk_p;
  end
  //最后输出的结果就是clk_p和clk_n取或
  assign clk_out_odd=clk_p|clk_n;  
endmodule
