`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 09.11.2026 12:41:51
// Design Name: 
// Module Name: gpio
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


/////////////////////////
//THIS IS THE FINAL ONE//
/////////////////////////


//COMMON FOR EACH MEMBER
`default_nettype none
`include "rv16_defs.vh"

module gpio #(
    parameter DEBOUNCE_CYCLES = 500000,
    parameter REFRESH_CYCLES = 50000
) (
    input wire clk, rst,
    input wire req, we,
    input wire [15:0] addr, wdata,
    input wire [1:0] be,
    output reg [15:0] rdata,
    output wire ready,
    input wire [15:0] sw,
    input wire [4:0] btn,
    output reg [15:0] led,
    output reg [6:0] seg,
    output reg dp,
    output reg [3:0] an,
    output wire irq
);

    reg [15:0] sw_s1, sw_s2;
    reg [4:0] btn_s1, btn_s2, btn_db, btn_edge, btn_ie;
    reg [15:0] seg_data, seg_ctrl;
    wire wr_btn_edge;
wire wr_btn_ie;
wire [15:0] bus_wdata;
wire [1:0] bus_be;
wire        wr_led, wr_seg_data, wr_seg_ctrl;


assign bus_wdata = wdata;
assign bus_be = be;

assign ready = req; // BUS READY
wire [15:0] addr_aligned = {addr[15:1], 1'b0};
/* verilator lint_off UNUSEDSIGNAL */
wire _unused_addr0 = addr[0];   //Above special symbol is only for  verilator check
/* verilator lint_on UNUSEDSIGNAL */

//Deccoding address for each from input
assign wr_led = req && we && (addr_aligned == 16'h8000);
assign wr_btn_ie = req && we && (addr_aligned == 16'h8008);
assign wr_btn_edge = req && we && (addr_aligned == 16'h8006);
assign wr_seg_data = req && we && (addr_aligned == 16'h800A);
assign wr_seg_ctrl = req && we && (addr_aligned == 16'h800C);



//Multiplexer according to addr_aligned that is after removing bit 0
always @(*) begin
    rdata = 16'h0000;
    case(addr_aligned) 
        16'h8000:rdata = led;
        16'h8002:rdata = sw_s2;
        16'h8004:rdata = {11'b0,btn_db[4:1],1'b0};
        16'h8006:rdata = {11'b0, btn_edge};
        16'h8008:rdata = {11'b0, btn_ie};
        16'h800A:rdata = seg_data;
        16'h800C:rdata = seg_ctrl;
        default:rdata=16'h0000;
    endcase
end


//Led inputs
always @(posedge clk) begin
if (rst) begin 
    led<= 16'h0000;
end
else if (wr_led) begin
    if (bus_be[0]) led[7:0] <= bus_wdata[7:0];
    if (bus_be[1]) led[15:8] <= bus_wdata[15:8];
end
end

//switch synchronizer
always @(posedge clk) begin
    if (rst) begin
        sw_s1 <= 16'b0;
        sw_s2 <= 16'b0;
    end
    else begin
        sw_s1 <= sw;
        sw_s2 <= sw_s1;
    end
end


 // Member 3: Button synchronizer
    always @(posedge clk) begin
        if (rst) begin
            btn_s1 <= 5'b00000;
            btn_s2 <= 5'b00000;
        end
        else begin
            btn_s1 <= btn;
            btn_s2 <= btn_s1;
        end
    end

    //This all for width truncation error of verilator
    localparam integer c_width =
        (DEBOUNCE_CYCLES <= 1) ? 1 : $clog2(DEBOUNCE_CYCLES);
    localparam [c_width-1:0] DEB_ZERO = {c_width{1'b0}};
    localparam [c_width-1:0] DEB_ONE  = {{(c_width-1){1'b0}}, 1'b1};
   localparam [31:0]        DEB_MAX_FULL = DEBOUNCE_CYCLES - 1;
localparam [c_width-1:0] DEB_MAX      = DEB_MAX_FULL[c_width-1:0];
    
//Debouncer 
    reg [c_width-1:0] debounce_count [0:4];

    genvar i;

    generate
        for (i = 0; i < 5; i = i + 1) begin : debouncer

         always @(posedge clk) begin
                if (rst) begin
                    debounce_count[i] <= DEB_ZERO;
                    btn_db[i] <= 1'b0;
               end
                else begin
                    if (btn_s2[i] == btn_db[i]) begin
                        debounce_count[i] <= DEB_ZERO;
                    end
                    else if (debounce_count[i] >= DEB_MAX) begin
                        btn_db[i] <= btn_s2[i];
                        debounce_count[i] <=DEB_ZERO;
                    end
                    else begin
                        debounce_count[i] <= debounce_count[i] + DEB_ONE;
                    end
                end
            end

        end
    endgenerate

    // Member 4: Button edge detection and interrupt logic
    reg [4:0] btn_db_prev;
    wire [4:0] rising_edges;
    wire [4:0] clear_mask;

    assign rising_edges = btn_db & ~btn_db_prev;

    assign clear_mask = (wr_btn_edge && bus_be[0])
                      ? bus_wdata[4:0] : 5'b00000;

    assign irq = |(btn_edge & btn_ie);

    always @(posedge clk) begin
        if (rst) begin
            btn_db_prev <= 5'b00000;
            btn_edge    <= 5'b00000;
            btn_ie      <= 5'b00000;
        end
        else begin
            btn_db_prev <= btn_db;

            btn_edge <= (btn_edge & ~clear_mask) | rising_edges;

            if (wr_btn_ie && bus_be[0])
                btn_ie <= bus_wdata[4:0];
        end
    end
    
    
    
    
    // Member 5(By Bhavesh)
    //Same all this for width trucation error
  localparam integer ref_width =
      (REFRESH_CYCLES <= 1) ? 1 : $clog2(REFRESH_CYCLES);
  localparam [ref_width-1:0] REF_ZERO     = {ref_width{1'b0}};
  localparam [ref_width-1:0] REF_ONE      = {{(ref_width-1){1'b0}}, 1'b1};
  localparam [31:0]          REF_MAX_FULL = REFRESH_CYCLES - 1;
  localparam [ref_width-1:0] REF_MAX      = REF_MAX_FULL[ref_width-1:0];

  reg [ref_width-1:0] refresh_count;
  reg [1:0]           digit_sel;
  reg [3:0]           cur_nibble;
  reg                 cur_blank, cur_dp;
  reg [6:0]           seg_decoded;

  always @(posedge clk) begin
    if (rst) begin
      refresh_count <= REF_ZERO;
      digit_sel     <= 2'b00;
    end else if (refresh_count >= REF_MAX) begin
      refresh_count <= REF_ZERO;
      digit_sel     <= digit_sel + 2'b01;
    end else begin
      refresh_count <= refresh_count + REF_ONE;
    end
  end
    
    
 
  always@(posedge clk) begin
    
    
    if(rst) begin
      seg_data <= 16'h0000; 
      seg_ctrl <= 16'h0000;
    end
    else begin
    
    if(wr_seg_data) begin
      if(bus_be[0]) begin
        seg_data[7:0] <= bus_wdata[7:0];
      end
      if(bus_be[1]) begin
        seg_data[15:8] <= bus_wdata[15:8];
      end
    end
   
    if(wr_seg_ctrl) begin
      if(bus_be[0]) begin
        seg_ctrl[7:0] <= bus_wdata[7:0];
      end
      if(bus_be[1]) begin
        seg_ctrl[15:8] <= bus_wdata[15:8];
      end
    end
  end
  end
    
    always@(*) begin
  case(digit_sel) 
    2'b00 : begin
    cur_nibble[3:0] = seg_data[3:0];
    cur_blank = seg_ctrl[4];
    cur_dp = seg_ctrl[8];
    end
    2'b01 : begin
    cur_nibble[3:0] = seg_data[7:4];
    cur_blank = seg_ctrl[5];
    cur_dp = seg_ctrl[9];
    end
            
    2'b10 : begin 
    cur_nibble[3:0] = seg_data[11:8];
    cur_blank = seg_ctrl[6];
    cur_dp = seg_ctrl[10];
    end
    2'b11 : begin
    cur_nibble[3:0] = seg_data[15:12];
    cur_blank = seg_ctrl[7];
    cur_dp = seg_ctrl[11];
    end   
    default: begin
    cur_nibble = 4'h0;
    cur_blank = 1'b1;
    cur_dp = 1'b0;
    end
    endcase
  end
    
always@(*) begin
      
case(cur_nibble) 
  4'h0: seg_decoded = 7'b1000000;
  4'h1: seg_decoded = 7'b1111001;
  4'h2: seg_decoded = 7'b0100100;
  4'h3: seg_decoded = 7'b0110000;
  4'h4: seg_decoded = 7'b0011001;
  4'h5: seg_decoded = 7'b0010010;
  4'h6: seg_decoded = 7'b0000010;
  4'h7: seg_decoded = 7'b1111000;
  4'h8: seg_decoded = 7'b0000000;
  4'h9: seg_decoded = 7'b0010000;
  4'hA: seg_decoded = 7'b0001000;
  4'hB: seg_decoded = 7'b0000011;
  4'hC: seg_decoded = 7'b1000110;
  4'hD: seg_decoded = 7'b0100001;
  4'hE: seg_decoded = 7'b0000110;
  4'hF: seg_decoded = 7'b0001110; 
  
  default: seg_decoded = 7'b1111111;
  endcase
    end
      //dp,seg,an is registered so it should be taken from flip flop so we used posedge of clk rather then always(*)
     always @(posedge clk) begin
   if (rst) begin
       an  <= 4'b1111;
       seg <= 7'b1111111;
       dp  <= 1'b1;
   end else begin
       an  <= 4'b1111;
       seg <= 7'b1111111;
       dp  <= 1'b1;
       if (seg_ctrl[0] && !cur_blank) begin
      case (digit_sel)
       2'd0: an <= 4'b1110;
       2'd1: an <= 4'b1101;
       2'd2: an <= 4'b1011;
       2'd3: an <= 4'b0111;
       default: an <= 4'b1111;
      endcase
      seg <= seg_decoded;
      dp  <= ~cur_dp;
       end
   
    end
end
endmodule

`default_nettype wire

