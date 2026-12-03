// skid_buffer.v：valid/ready 握手打拍（skid buffer），上下游之间插一级寄存器
// 参数：
//   DW ：数据位宽
// 端口说明：
//   clk       ：时钟
//   rst       ：同步复位，高有效
//   in_valid  ：上游数据有效
//   in_ready  ：本模块能接收上游数据
//   in_data   ：上游数据
//   out_valid ：本模块输出数据有效
//   out_ready ：下游能接收数据
//   out_data  ：输出给下游的数据
// 规格：
//   1. 握手规则：同一拍 valid && ready 为 1 时，这一拍完成一次传输（上下游两侧都是）
//   2. in_ready、out_valid、out_data 三个输出都必须由寄存器直接驱动，
//      不能和 out_ready、in_valid 有组合逻辑通路（目的：切断 ready 和 valid 两条组合路径）
//   3. 满吞吐：上游一直有数据、下游一直 ready 时，每拍都能传输一个数据
//   4. 不丢、不重复、不乱序
//   5. out_valid = 1 且 out_ready = 0 时，下一拍 out_valid 保持 1、out_data 保持不变
//   6. 复位后：out_valid = 0，in_ready = 1
`timescale 1ns / 1ps
module skid_buffer #(
  parameter DW = 8
) (
  input  wire          clk,
  input  wire          rst,
  // 上游
  input  wire          in_valid,
  output wire          in_ready,
  input  wire [DW-1:0] in_data,
  // 下游
  output wire          out_valid,   // 由主寄存器的 valid1 直接驱动
  input  wire          out_ready,
  output wire [DW-1:0] out_data     // 由主寄存器的 data1 直接驱动
);
  // TODO：按上面的规格实现（输出端口的 wire/reg 类型可以按需要修改）
  // 本质就是一个能存两个数据的 FIFO：
  //   data1 是主寄存器，直接寄存器输出给下游；data2 是 skid 寄存器，下游卡住时接住上游多送来的那一个数据
  reg [DW-1:0] data1,data2;//存储数据的寄存器
  reg valid1,valid2;//存储数据的寄存器的空满判断标志（1 = 有数据）

  // skid 为空就能收；in_ready 只由寄存器 valid2 决定，不看 out_ready → ready 的组合路径被切断
  // 两个寄存器都满时 in_ready=0，上游按握手协议保持 in_valid 和 in_data 不变，数据不会丢
  assign in_ready  = !valid2;
  assign out_valid = valid1;        // 输出直接来自主寄存器，valid/data 方向也是寄存器输出
  assign out_data  = data1;
  
  always @(posedge clk) begin
    if(rst) begin
      // 清空两个寄存器：out_valid=0，in_ready=1，能接收上游数据
      valid1<=1'b0;
      valid2<=1'b0;
    end
    else begin
      // 进、出、挪都放在同一个 always 块里，按"主寄存器这拍能不能腾出位置"分两种情况
      // （非阻塞赋值：这一拍写入的数据在拍末才生效，判断用的都是这拍开始时的值）
      if(!valid1 || (valid1 && out_ready)) begin// data1为空或者下拍会被取走（主寄存器没有卡住）
        if(valid2) begin//如果data2中有数据需要移到data1中，因为取数据都是从主寄存器取（这个情况上游是不会写入数据的，因为两个寄存器都满了）（主要是为了保证不会乱序）
          data1<=data2;
          valid1<=1'b1;
          valid2<=1'b0;
        end
        else if(in_valid && in_ready) begin//如果data2没数据，判断当前上游是否需要写入数据，如果要写入直接写入data1
          data1<=in_data;
          valid1<=1'b1;
        end
        else begin//如果没数据且不需要写入置空即可
          valid1<=1'b0;
        end
      end
      else begin//主寄存器卡住，用skid寄存器接住数据
        //data1有数据且这一怕不会被取走，如果需要写入直接写入data2即可（如果data2有数据，更上游不会写入）
        if(in_valid && in_ready) begin
          data2<=in_data;
          valid2<=1'b1;
        end
      end
    end
  end
endmodule
