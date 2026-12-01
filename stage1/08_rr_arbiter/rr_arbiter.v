// rr_arbiter.v：N 路轮转（Round-Robin）仲裁器
// 参数：
//   N ：请求路数，N >= 2
// 端口说明：
//   clk   ：时钟
//   rst   ：同步复位，高有效
//   req   ：N 路请求，req[i] = 1 表示第 i 路请求使用资源
//   grant ：授权结果，one-hot；grant[i] = 1 表示这一拍把资源给第 i 路
// 规格：
//   1. grant 是组合输出：同一拍内根据 req 和当前优先级给出结果
//   2. grant 只能是 one-hot 或全 0；只能授权给正在请求的那一路；有请求时一定要授权一路
//   3. 优先级轮转：内部记录“当前最高优先级是第几路”，从这一路开始按 i, i+1, ..., N-1, 0, ..., i-1 的顺序找第一个请求
//   4. 某一拍授权给第 k 路后，下一拍最高优先级变为第 k+1 路（k = N-1 时回到第 0 路）；这一拍没有授权时，优先级不变
//   5. 复位后最高优先级是第 0 路
`timescale 1ns / 1ps
module rr_arbiter #(
  parameter N = 4
) (
  input  wire         clk,
  input  wire         rst,
  input  wire [N-1:0] req,
  output wire [N-1:0] grant
);
  // TODO：按上面的规格实现（输出端口的 wire/reg 类型可以按需要修改）
  /*
  //双倍拼接法
  reg [N-1:0] pri;//指针（独热码）
  wire [2*N-1:0] double_req;
  wire [2*N-1:0] double_grant;

  assign double_req = {2{req}};
  //其实和固定优先级仲裁的式子很像，就是将1换成了pri（pri是N位，高位零扩展到2N位）
  assign double_grant = double_req & (~double_req + pri);
  //最终结果取double_grant中有1的一边（double_grant也是独热码）
  assign grant = double_grant[2*N-1:N] | double_grant[N-1:0];
  //修改指针到grant的高一位（grant循环左移一位）
  always @(posedge clk) begin
    if(rst) pri<=1;
    else if(grant) pri<={grant[N-2:0],grant[N-1]};
    //没有授权的时候优先级不变
  end
  */

  //掩码法（及两个固定优先级仲裁器）
  reg [N-1:0] pri;//指针（独热码）
  wire [N-1:0] mask;//第一次固定优先仲裁的掩码，指针及以上的才能选取
  wire [N-1:0] mask_req;//屏蔽掉指针以下之后的 req
  
  assign mask = ~(pri-1);//pri:0100->mask:1100 
  assign mask_req = mask & req;
  //如果mask_req不是0，就说明不需要第二次固定优先级仲裁（用mask_req做固定优先级仲裁）
  //如果mask_req是0，就说明需要第二次固定优先级仲裁（用req做固定优先级仲裁）
  assign grant = (mask_req==0) ? (req & (~req+1)) : (mask_req & (~mask_req+1));
  //修改指针到grant的高一位（grant循环左移一位）
  always @(posedge clk) begin
    if(rst) pri<=1;
    else if(grant) pri<={grant[N-2:0],grant[N-1]};
    //没有授权的时候优先级不变
  end
endmodule
