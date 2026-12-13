`timescale 1ns / 1ps

module tb_gpio;

localparam integer DEB_CYC = 4;
localparam integer REF_CYC = 4;
    
reg clk;
reg rst;
reg req;
reg we;
reg [15:0]addr;
reg [15:0]wdata;
reg [1:0] be;
wire [15:0]rdata;
wire ready;
wire [31:0] bus_error_count;
reg negative_bus_test;
wire checker_rst = rst | negative_bus_test;
reg [15:0]sw;
reg [4:0] btn;
wire [15:0]led;
wire [6:0]seg;
wire dp;
wire [3:0]an;
wire irq;

integer pass_cnt;
integer fail_cnt;
integer cyc;
integer k;
reg [15:0] rd;
reg [3:0] n0, n1, n2, n3;

gpio #(.DEBOUNCE_CYCLES(DEB_CYC), .REFRESH_CYCLES (REF_CYC)) dut (
.clk  (clk),
.rst  (rst),
.req  (req),
.we   (we),
.addr (addr),
.wdata(wdata),
.be   (be),
.rdata(rdata),
.ready(ready),
.sw   (sw),
.btn  (btn),
.led  (led),
.seg  (seg),
.dp   (dp),
.an   (an),
.irq  (irq)
);

// T22-6: GPIO has no err port; the slave-local error input is tied low.
// Monitor every normal bus transaction, including across GPIO resets.
bus_checker #(.NAME("GPIO")) gpio_bus_checker (
    .clk(clk), .rst(checker_rst),
    .req(req), .we(we), .addr(addr), .wdata(wdata), .be(be),
    .rdata(rdata), .ready(ready), .err(1'b0),
    .error_count(bus_error_count)
);

// Generating 100 MHz clock (10 ns period)
initial clk = 1'b0;
always #5 clk = ~clk;

// Helper functions & tasks
function [6:0] expected_seg;
    input [3:0] nib;
    begin
        case (nib)
            4'h0:    expected_seg = 7'b1000000;
            4'h1:    expected_seg = 7'b1111001;
            4'h2:    expected_seg = 7'b0100100;
            4'h3:    expected_seg = 7'b0110000;
            4'h4:    expected_seg = 7'b0011001;
            4'h5:    expected_seg = 7'b0010010;
            4'h6:    expected_seg = 7'b0000010;
            4'h7:    expected_seg = 7'b1111000;
            4'h8:    expected_seg = 7'b0000000;
            4'h9:    expected_seg = 7'b0010000;
            4'hA:    expected_seg = 7'b0001000;
            4'hB:    expected_seg = 7'b0000011;
            4'hC:    expected_seg = 7'b1000110;
            4'hD:    expected_seg = 7'b0100001;
            4'hE:    expected_seg = 7'b0000110;
            4'hF:    expected_seg = 7'b0001110;
            default: expected_seg = 7'b1111111;
        endcase
    end
endfunction

task check16; //Compare two 16-bit values.
    input [255:0] label;
    input [15:0]  got;
    input [15:0]  exp;
    begin
        if (got === exp) begin
            pass_cnt = pass_cnt + 1;
        end else begin
            $display("FAIL [%0s] @%0t: got=0x%04h, exp=0x%04h", label, $time, got, exp);
            fail_cnt = fail_cnt + 1;
        end
    end
endtask

task check7; //Compare 7-bit values. Used primarily for checking the seven-segment display output.
    input [255:0] label;
    input [6:0]   got;
    input [6:0]   exp;
    begin
        if (got === exp) begin
            pass_cnt = pass_cnt + 1;
        end else begin
            $display("FAIL [%0s] @%0t: got=%7b, exp=%7b", label, $time, got, exp);
            fail_cnt = fail_cnt + 1;
        end
    end
endtask

task check4; //Compare 4-bit values. Used for checking Seven-segment anodes(an), Four-bit signals
    input [255:0] label;
    input [3:0]   got;
    input [3:0]   exp;
    begin
        if (got === exp) begin
            pass_cnt = pass_cnt + 1;
        end else begin
            $display("FAIL [%0s] @%0t: got=%4b, exp=%4b", label, $time, got, exp);
            fail_cnt = fail_cnt + 1;
        end
    end
endtask

task check1; //Compare single-bit signals. Used for ready, dp, irq.
    input [255:0] label;
    input         got;
    input         exp;
    begin
        if (got === exp) begin
            pass_cnt = pass_cnt + 1;
        end else begin
            $display("FAIL [%0s] @%0t: got=%b, exp=%b", label, $time, got, exp);
            fail_cnt = fail_cnt + 1;
        end
    end
endtask

task do_reset; //Reset the entire GPIO module.
    begin
        @(negedge clk);
        if (rst === 1'b0 && bus_error_count !== 32'd0) begin
            $display("FAIL [T22-6] bus_checker.error_count=%0d before reset @%0t", bus_error_count, $time);
            fail_cnt = fail_cnt + 1;
        end
        rst   = 1'b1;
        req   = 1'b0;
        we    = 1'b0;
        addr  = 16'h0000;
        wdata = 16'h0000;
        be    = 2'b00;
        sw    = 16'h0000;
        btn   = 5'b00000;
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;
        #1;
    end
endtask

task bus_write; //Write data into a GPIO register.
    input [15:0] t_addr;
    input [15:0] t_data;
    input [1:0]  t_be;
    begin
        @(negedge clk);
        req   = 1'b1;
        we    = 1'b1;
        addr  = t_addr;
        wdata = t_data;
        be    = t_be;
        #1;
        check1("bus_write_ready", ready, 1'b1);
        @(posedge clk);
        #1;
        req   = 1'b0;
        we    = 1'b0;
        addr  = 16'h0000;
        wdata = 16'h0000;
        be    = 2'b00;
    end
endtask

task bus_read; //Read data from a GPIO register.
    input  [15:0] t_addr;
    output [15:0] t_rdata;
    begin
        @(negedge clk);
        req  = 1'b1;
        we   = 1'b0;
        addr = t_addr;
        be   = t_addr[0] ? 2'b10 : 2'b11;
        #1;
        check1("bus_read_ready", ready, 1'b1);
        t_rdata = rdata;
        @(posedge clk);
        #1;
        req  = 1'b0;
        addr = 16'h0000;
        be   = 2'b00;
    end
endtask

task peek_reg; //Read a register without waiting for a clock edge.
    input  [15:0] t_addr;
    output [15:0] t_rdata;
    begin
        req  = 1'b1;
        we   = 1'b0;
        addr = t_addr;
        be   = t_addr[0] ? 2'b10 : 2'b11;
        #1;
        t_rdata = rdata;
        req  = 1'b0;
        addr = 16'h0000;
        be   = 2'b00;
    end
endtask

task sync_to_digit0; //This task synchronizes the testbench with the seven-segment display's digit-0 position.
    integer guard;
    begin
        guard = 0;
        while (an !== 4'b0111 && guard < 100) begin
            @(posedge clk); #1;
            guard = guard + 1;
        end
        while (an !== 4'b1110 && guard < 200) begin
            @(posedge clk); #1;
            guard = guard + 1;
        end
    end
endtask

// TEST CASES

initial begin
$dumpfile("tb_gpio.vcd");
$dumpvars(0, tb_gpio);

pass_cnt = 0;
fail_cnt = 0;
negative_bus_test = 1'b0;
rst = 1'b1;
req = 1'b0;
we = 1'b0;
addr = 16'h0000;
wdata = 16'h0000;
be = 2'b00;
sw = 16'h0000;
btn = 5'b00000;

#120;

// TESTCASE 1: Reset State

$display("TESTCASE 1: Reset State");
do_reset();
check1 ("rst_ready_idle", ready, 1'b0);
check16("rst_led_pin",    led,   16'h0000);
check4 ("rst_an_off",     an,    4'b1111);
check1 ("rst_dp_off",     dp,    1'b1);
check1 ("rst_irq_low",    irq,   1'b0);

bus_read(16'h8000, rd); check16("rst_rd_LED",      rd, 16'h0000);
bus_read(16'h8002, rd); check16("rst_rd_SW",       rd, 16'h0000);
bus_read(16'h8004, rd); check16("rst_rd_BTN",      rd, 16'h0000);
bus_read(16'h8006, rd); check16("rst_rd_BTN_EDGE", rd, 16'h0000);
bus_read(16'h8008, rd); check16("rst_rd_BTN_IE",   rd, 16'h0000);
bus_read(16'h800A, rd); check16("rst_rd_SEG_DATA", rd, 16'h0000);
bus_read(16'h800C, rd); check16("rst_rd_SEG_CTRL", rd, 16'h0000);

// TESTCASE 2: Bus Protocol, Spurious Writes & Read-Only/Unmapped Safety

$display("TESTCASE 2 (T22-1): Bus Protocol & Unmapped/RO Safety");
@(negedge clk);
req = 1'b0; we = 1'b1; addr = 16'h8000; wdata = 16'hFFFF; be = 2'b11;
#1; check1("spurious_wr_ready", ready, 1'b0);
@(posedge clk); #1;
we = 1'b0;
check16("spurious_wr_ignored", led, 16'h0000);

bus_write(16'h8002, 16'hDEAD, 2'b11);
bus_write(16'h8004, 16'hBEEF, 2'b11);
bus_write(16'h800E, 16'hCAFE, 2'b11);
bus_write(16'h9000, 16'h1234, 2'b11);
bus_read (16'h8002, rd); check16("ro_sw_unchanged",   rd, 16'h0000);
bus_read (16'h8004, rd); check16("ro_btn_unchanged",  rd, 16'h0000);
bus_read (16'h800E, rd); check16("unmapped_800E_rd0", rd, 16'h0000);
bus_read (16'h9000, rd); check16("unmapped_9000_rd0", rd, 16'h0000);
// T22-1: TOHOST accepts writes without affecting hardware
bus_write(16'h80FE, 16'h600D, 2'b11);
bus_read (16'h80FE, rd); check16("T22-1_tohost_rd0", rd, 16'h0000);

// TESTCASE 3: LED Register (Full, Byte-Enable & Odd-Address Access)

$display("TESTCASE 3 (T22-1): LED Register & Odd-Address Byte Enables");
bus_write(16'h8000, 16'hA55A, 2'b11);
check16("led_full_pin", led, 16'hA55A);
bus_read(16'h8000, rd); check16("led_full_rd", rd, 16'hA55A);

bus_write(16'h8000, 16'h1212, 2'b01);
check16("led_be01_pin", led, 16'hA512);

bus_write(16'h8001, 16'h3434, 2'b10);
check16("led_be10_pin", led, 16'h3412);

// Intentional illegal byte-enable robustness test, outside T22-6.
if (bus_error_count !== 32'd0) begin
    $display("FAIL [T22-6] bus_checker.error_count=%0d before negative test @%0t", bus_error_count, $time);
    fail_cnt = fail_cnt + 1;
end
negative_bus_test = 1'b1;
bus_write(16'h8000, 16'h9999, 2'b00);
negative_bus_test = 1'b0;
check16("led_be00_noop", led, 16'h3412);

bus_write(16'h8001, 16'h7878, 2'b10);
check16("led_odd_addr_wr", led, 16'h7812);
bus_read(16'h8001, rd); check16("led_odd_addr_rd", rd, 16'h7812);

// TESTCASE 4: Switch 2-FF Synchronizer Latency

$display("TESTCASE 4 (T22-2): Switch 2-FF Synchronizer");
@(negedge clk); sw = 16'hBEEF;

@(posedge clk); #1;
peek_reg(16'h8002, rd); check16("sw_1cyc_still_old", rd, 16'h0000);

@(posedge clk); #1;
peek_reg(16'h8002, rd); check16("sw_2cyc_updated", rd, 16'hBEEF);

bus_read(16'h8003, rd); check16("sw_odd_addr_rd", rd, 16'hBEEF);

@(negedge clk); sw = 16'h1357;
@(posedge clk); #1;
peek_reg(16'h8002, rd); check16("sw_toggle_1cyc", rd, 16'hBEEF);
@(posedge clk); #1;
peek_reg(16'h8002, rd); check16("sw_toggle_2cyc", rd, 16'h1357);

// TESTCASE 5: Button Debouncer (Glitch Rejection, Timing & bit0 Mask)

$display("TESTCASE 5 (T22-3): Button Debouncer");
do_reset();

// 5a: 3-cycle glitch (< DEB_CYC=4) must be rejected
@(negedge clk); btn = 5'b11111;
repeat (DEB_CYC - 1) @(posedge clk);
@(negedge clk); btn = 5'b00000;
repeat (DEB_CYC + 3) @(posedge clk); #1;
peek_reg(16'h8004, rd); check16("btn_glitch_rejected_val",  rd, 16'h0000);
peek_reg(16'h8006, rd); check16("btn_glitch_rejected_edge", rd, 16'h0000);

// 5b: Clean press on btn[1] (Up) - exact 6-cycle debounce, 7-cycle edge
@(negedge clk); btn = 5'b00010;
repeat (5) @(posedge clk); #1;
peek_reg(16'h8004, rd); check16("btn1_not_ready_5cyc", rd, 16'h0000);

@(posedge clk); #1;
peek_reg(16'h8004, rd); check16("btn1_debounced_6cyc", rd, 16'h0002);

@(posedge clk); #1;
peek_reg(16'h8006, rd); check16("btn1_edge_latched_7cyc", rd, 16'h0002);

// 5c: Press btn[4], btn[2], btn[0] while btn[1] held; bit 0 MUST read 0 at 0x8004
@(negedge clk); btn = 5'b10111;
repeat (DEB_CYC + 4) @(posedge clk); #1;
peek_reg(16'h8004, rd); check16("btn_rd_bit0_reads_zero", rd, 16'h0016);
peek_reg(16'h8006, rd); check16("btn_edges_4_2_1_0",      rd, 16'h0017);

// 5d: Release all buttons - falling edge must NOT set btn_edge
bus_write(16'h8006, 16'h1F1F, 2'b01);
@(negedge clk); btn = 5'b00000;
repeat (DEB_CYC + 4) @(posedge clk); #1;
peek_reg(16'h8004, rd); check16("btn_released_db",     rd, 16'h0000);
peek_reg(16'h8006, rd); check16("btn_falling_no_edge", rd, 16'h0000);

// TESTCASE 6: W1C Edge Clearing, Upper-Byte Isolation & Simultaneous Race

$display("TESTCASE 6 (T22-4): Edge Detection, W1C & Simultaneous Race");
@(negedge clk); btn = 5'b10100;
repeat (DEB_CYC + 4) @(posedge clk); #1;
peek_reg(16'h8006, rd); check16("w1c_initial_edges", rd, 16'h0014);

// Upper-byte writes (be=2'b10) must NOT clear btn_edge
bus_write(16'h8007, 16'hFFFF, 2'b10);
bus_write(16'h8007, 16'hFFFF, 2'b10);
bus_read (16'h8006, rd); check16("w1c_be10_no_clear", rd, 16'h0014);

// Partial clear: clear bit 2, keep bit 4
bus_write(16'h8006, 16'h0404, 2'b01);
bus_read (16'h8006, rd); check16("w1c_partial_clear", rd, 16'h0010);

bus_write(16'h8006, 16'h1010, 2'b01);
bus_read (16'h8006, rd); check16("w1c_full_clear", rd, 16'h0000);

@(negedge clk); btn = 5'b00000;
repeat (DEB_CYC + 4) @(posedge clk); #1;

// Simultaneous rising_edges[3] and W1C clear on bit 3 on exact same cycle
@(negedge clk); btn = 5'b01000;
repeat (6) @(posedge clk);
@(negedge clk);
req = 1'b1; we = 1'b1; addr = 16'h8006; wdata = 16'h0808; be = 2'b01;
@(posedge clk); #1;
req = 1'b0; we = 1'b0;
peek_reg(16'h8006, rd);
check16("w1c_simultaneous_edge_preserved", rd, 16'h0008);

// TESTCASE 7: Interrupt Enable (BTN_IE) & IRQ Logic

$display("TESTCASE 7 (T22-4): Interrupt Enable & IRQ");
do_reset();
@(negedge clk); btn = 5'b01010;
repeat (DEB_CYC + 4) @(posedge clk); #1;
check1("irq_masked_when_ie0", irq, 1'b0);

bus_write(16'h8009, 16'hFFFF, 2'b10);
bus_read (16'h8008, rd); check16("btn_ie_be10_ignored", rd, 16'h0000);
check1("irq_still_low", irq, 1'b0);

bus_write(16'h8008, 16'h0404, 2'b01);
check1("irq_unmatched_bit", irq, 1'b0);

bus_write(16'h8008, 16'h0A0A, 2'b01);
bus_read (16'h8008, rd); check16("btn_ie_rdback", rd, 16'h000A);
check1("irq_asserted_both", irq, 1'b1);

bus_write(16'h8006, 16'h0202, 2'b01);
check1("irq_persists_bit3", irq, 1'b1);

bus_write(16'h8006, 16'h0808, 2'b01);
check1("irq_cleared", irq, 1'b0);

// TESTCASE 8: 7-Segment Register Writes & Byte Enables

$display("TESTCASE 8 (T22-1): SEG_DATA & SEG_CTRL Registers");
bus_write(16'h800A, 16'h1234, 2'b11);
bus_read (16'h800A, rd); check16("seg_data_full", rd, 16'h1234);
bus_write(16'h800A, 16'hABAB, 2'b01);
bus_read (16'h800A, rd); check16("seg_data_be01", rd, 16'h12AB);
bus_write(16'h800B, 16'hCDCD, 2'b10);
bus_read (16'h800A, rd); check16("seg_data_odd_be10", rd, 16'hCDAB);

bus_write(16'h800C, 16'hA5A5, 2'b01);
bus_write(16'h800D, 16'h5A5A, 2'b10);
bus_read (16'h800C, rd); check16("seg_ctrl_odd_be10", rd, 16'h5AA5);

// TESTCASE 9 (T22-5): 7-Segment Refresh Timing, Anodes, DP, Blanking & EN=0

$display("TESTCASE 9 (T22-5): 7-Segment Multiplexing, Anodes, DP & EN");
bus_write(16'h800A, 16'hFA50, 2'b11);
// [0]=1 (EN), [7:4]=0000 (no blank), [11:8]=0101 (DP on d0 and d2)
bus_write(16'h800C, 16'h0501, 2'b11);

sync_to_digit0();

for (cyc = 0; cyc < REF_CYC; cyc = cyc + 1) begin
    check4("mux_d0_an",  an,  4'b1110);
    check7("mux_d0_seg", seg, expected_seg(4'h0));
    check1("mux_d0_dp",  dp,  1'b0);
    @(posedge clk); #1;
end
for (cyc = 0; cyc < REF_CYC; cyc = cyc + 1) begin
    check4("mux_d1_an",  an,  4'b1101);
    check7("mux_d1_seg", seg, expected_seg(4'h5));
    check1("mux_d1_dp",  dp,  1'b1);
    @(posedge clk); #1;
end
for (cyc = 0; cyc < REF_CYC; cyc = cyc + 1) begin
    check4("mux_d2_an",  an,  4'b1011);
    check7("mux_d2_seg", seg, expected_seg(4'hA));
    check1("mux_d2_dp",  dp,  1'b0);
    @(posedge clk); #1;
end
for (cyc = 0; cyc < REF_CYC; cyc = cyc + 1) begin
    check4("mux_d3_an",  an,  4'b0111);
    check7("mux_d3_seg", seg, expected_seg(4'hF));
    check1("mux_d3_dp",  dp,  1'b1);
    @(posedge clk); #1;
end
check4("mux_wrap_d0_an", an, 4'b1110);

// Partial digit blanking: enable only digits 0 and 2 (blank d1 & d3 -> [7:4]=1010)
bus_write(16'h800C, 16'h0001, 2'b11);
sync_to_digit0();
bus_write(16'h800C, 16'h00A1, 2'b11);
check4("blank_d0_on",  an, 4'b1110);
repeat (REF_CYC - 1) @(posedge clk); #1;
check4("blank_d1_off", an, 4'b1111);
repeat (REF_CYC) @(posedge clk); #1;
check4("blank_d2_on",  an, 4'b1011);
repeat (REF_CYC) @(posedge clk); #1;
check4("blank_d3_off", an, 4'b1111);

// EN=0 must turn all digits, segments, and DP off (1 extra cycle for registered output)
bus_write(16'h800C, 16'h0000, 2'b11);
@(posedge clk); #1;
check4("en0_an_off",  an,  4'b1111);
check7("en0_seg_off", seg, 7'b1111111);
check1("en0_dp_off",  dp,  1'b1);

// TESTCASE 10 (T22-5): Exhaustive Hex-to-7-Segment Decoder (0x0 - 0xF)

$display("TESTCASE 10 (T22-5): Exhaustive Hex Decoder (0x0 - 0xF)");
bus_write(16'h800C, 16'h0001, 2'b11);
for (k = 0; k < 4; k = k + 1) begin
    case (k)
        0: begin bus_write(16'h800A, 16'h3210, 2'b11); n0=4'h0; n1=4'h1; n2=4'h2; n3=4'h3; end
        1: begin bus_write(16'h800A, 16'h7654, 2'b11); n0=4'h4; n1=4'h5; n2=4'h6; n3=4'h7; end
        2: begin bus_write(16'h800A, 16'hBA98, 2'b11); n0=4'h8; n1=4'h9; n2=4'hA; n3=4'hB; end
        3: begin bus_write(16'h800A, 16'hFEDC, 2'b11); n0=4'hC; n1=4'hD; n2=4'hE; n3=4'hF; end
    endcase
    sync_to_digit0();
    check7("hex_nibble_d0", seg, expected_seg(n0));
    repeat (REF_CYC) @(posedge clk); #1;
    check7("hex_nibble_d1", seg, expected_seg(n1));
    repeat (REF_CYC) @(posedge clk); #1;
    check7("hex_nibble_d2", seg, expected_seg(n2));
    repeat (REF_CYC) @(posedge clk); #1;
    check7("hex_nibble_d3", seg, expected_seg(n3));
end

// TESTCASE 11: Mid-Operation Synchronous Reset Recovery

$display("TESTCASE 11: Mid-Operation Reset Recovery");
bus_write(16'h8000, 16'hFFFF, 2'b11);
bus_write(16'h8008, 16'h1F1F, 2'b01);
@(negedge clk); btn = 5'b11111; sw = 16'hFFFF;
repeat (DEB_CYC + 4) @(posedge clk); #1;
check1("pre_rst_irq_high", irq, 1'b1);

do_reset();
check16("post_rst_led", led, 16'h0000);
check4 ("post_rst_an",  an,  4'b1111);
check1 ("post_rst_dp",  dp,  1'b1);
check1 ("post_rst_irq", irq, 1'b0);
bus_read(16'h8002, rd); check16("post_rst_sw",       rd, 16'h0000);
bus_read(16'h8006, rd); check16("post_rst_btn_edge", rd, 16'h0000);
bus_read(16'h8008, rd); check16("post_rst_btn_ie",   rd, 16'h0000);
bus_read(16'h800A, rd); check16("post_rst_seg_data", rd, 16'h0000);
bus_read(16'h800C, rd); check16("post_rst_seg_ctrl", rd, 16'h0000);

// TESTCASE 12 (T22-6): Bus protocol checker
$display("TESTCASE 12 (T22-6): Bus Protocol Checker");
@(posedge clk); #1;
gpio_bus_checker.report;
if (bus_error_count === 32'd0) begin
    pass_cnt = pass_cnt + 1;
end else begin
    $display("FAIL [T22-6] bus_checker.error_count=%0d (expected 0)", bus_error_count);
    fail_cnt = fail_cnt + 1;
end

if (fail_cnt == 0)
    $display("PASS");
else
    $display("FAIL: %0d errors", fail_cnt);
$finish;
end

endmodule



