//============================================================================
//  ColecoVision
//
//  Port to MiSTer
//  Copyright (C) 2017-2019 Sorgelig
//
//  This program is free software; you can redistribute it and/or modify it
//  under the terms of the GNU General Public License as published by the Free
//  Software Foundation; either version 2 of the License, or (at your option)
//  any later version.
//
//  This program is distributed in the hope that it will be useful, but WITHOUT
//  ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
//  FITNESS FOR A PARTICULAR PURPOSE.  See the GNU General Public License for
//  more details.
//
//  You should have received a copy of the GNU General Public License along
//  with this program; if not, write to the Free Software Foundation, Inc.,
//  51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
//============================================================================

module emu
(
	`include "sys/emu_ports.vh"
);

assign ADC_BUS = 'Z;
assign USER_OUT = '1;
assign {UART_RTS, UART_TXD, UART_DTR} = 0;
assign {SD_SCK, SD_MOSI, SD_CS} = 'Z;
assign {DDRAM_CLK, DDRAM_BURSTCNT, DDRAM_ADDR, DDRAM_DIN, DDRAM_BE, DDRAM_RD, DDRAM_WE} = 0;
 
assign LED_USER   = ioctl_download;
assign LED_DISK   = 0;
assign LED_POWER  = 0;
assign BUTTONS    = 0;
assign VGA_SCALER = 0;
assign VGA_DISABLE= 0;
assign HDMI_FREEZE= 0;
assign HDMI_BLACKOUT = 0;
assign HDMI_BOB_DEINT = 0;

// FES: declared before their first use, as Quartus Pro requires.
wire [127:0] status;
wire         ioctl_download;
wire         sdram_ready;
wire [13:0]  audio;
wire         hblank, vblank;
wire         hsync, vsync;
wire [7:0]   R,G,B;
reg          sg1000 = 0;
reg          extram = 0;

// FES: the ratio goes straight to the shell, with no video_freak (crop and
// scale). Full Screen is a zero ratio, as upstream's.
assign VIDEO_ARX = status[1] ? 13'd0 : 13'd4;
assign VIDEO_ARY = status[1] ? 13'd0 : 13'd3;

`include "build_id.v" 
parameter CONF_STR = {
	"Coleco;;",
	"-;",
	"F1,COLBINROM,Load ColecoVision;", // FES: numbered; the BIOS is boot.rom, index 0
	"F2,SG,Load SG-1000;",
	"-;",
	"O1,Aspect ratio,Original,Full Screen;", // FES: no ARC, scale or effects; FES places the picture
	"O6,Border,No,Yes;",
	"-;",
	"O3,Joysticks swap,No,Yes;",
	"-;",
	"O45,RAM Size,1KB,8KB,SGM;",
	"-;",
	"R0,Reset;", // FES: no save states, which need the menu FES replaces
	// FES: a pad with sticks has a control for each of these; jn gives the defaults.
	"J1,Fire 1,Fire 2,*,#,0,1,2,3,4,5,6,7,8,9,Purple Tr,Blue Tr;",
	"jn,A,B,Select,Start,R3,X,Y,L,R,L2,R2,RS Up,RS Right,RS Down,RS Left,L3;",
	"V,v",`BUILD_DATE
};

/////////////////  CLOCKS  ////////////////////////

wire clk_sys;
wire pll_locked;

pll pll
(
	.refclk(CLK_50M),
	.rst(0),
	.outclk_0(clk_sys),
	.locked(pll_locked)
);

reg ce_10m7 = 0;
reg ce_5m3 = 0;
always @(posedge clk_sys) begin
	reg [2:0] div;

	div <= div+1'd1;
	ce_10m7 <= !div[1:0];
	ce_5m3  <= !div[2:0];
end

/////////////////  HPS  ///////////////////////////

wire   [1:0] buttons;

wire [31:0] joy0, joy1;

wire [15:0] stick0, stick1; // FES: left stick, {Y, X}, down and right positive
wire  [7:0] ioctl_index;
wire        ioctl_wr;
wire [24:0] ioctl_addr;
wire  [7:0] ioctl_dout;
wire        forced_scandoubler;
wire [21:0] gamma_bus;
wire [10:0] ps2_key;

// FES: index 0 is boot.rom, the user's own 8 KB BIOS. Any other file is a cartridge.
wire boot_download = ioctl_download & ~|ioctl_index;
wire cart_download = ioctl_download &  |ioctl_index;

hps_io #(.CONF_STR(CONF_STR)) hps_io
(
	.clk_sys(clk_sys),
	.HPS_BUS(HPS_BUS),

	.buttons(buttons),
	.status(status),
	.forced_scandoubler(forced_scandoubler),
	.gamma_bus(gamma_bus),

	.ioctl_download(ioctl_download),
	.ioctl_index(ioctl_index),
	.ioctl_wr(ioctl_wr),
	.ioctl_addr(ioctl_addr),
	.ioctl_dout(ioctl_dout),
	.ioctl_wait(cart_download & ~sdram_ready), // FES: FES sends a file faster than the SDRAM takes bytes

	.joystick_0(joy0),
	.joystick_1(joy1),
	.joystick_l_analog_0(stick0),
	.joystick_l_analog_1(stick1),
	.ps2_key(ps2_key)
);

// P1 keyboard-to-keypad decode
reg [11:0] kb1_keys; // bit0=key_0 ... bit9=key_9, bit10=*, bit11=#
reg        old_state;

always @(posedge clk_sys) begin
    old_state <= ps2_key[10];
    if (old_state != ps2_key[10]) begin
        case (ps2_key[8:0])
            9'h016: kb1_keys[1]  <= ps2_key[9]; // 1 -> 1
            9'h01E: kb1_keys[2]  <= ps2_key[9]; // 2 -> 2
            9'h026: kb1_keys[3]  <= ps2_key[9]; // 3 -> 3
            9'h015: kb1_keys[4]  <= ps2_key[9]; // Q -> 4
            9'h01D: kb1_keys[5]  <= ps2_key[9]; // W -> 5
            9'h024: kb1_keys[6]  <= ps2_key[9]; // E -> 6
            9'h01C: kb1_keys[7]  <= ps2_key[9]; // A -> 7
            9'h01B: kb1_keys[8]  <= ps2_key[9]; // S -> 8
            9'h023: kb1_keys[9]  <= ps2_key[9]; // D -> 9
            9'h01A: kb1_keys[10] <= ps2_key[9]; // Z -> *
            9'h022: kb1_keys[0]  <= ps2_key[9]; // X -> 0
            9'h021: kb1_keys[11] <= ps2_key[9]; // C -> #
        endcase
    end
end

// P2 keyboard-to-keypad decode
reg [11:0] kb2_keys; // bit0=key_0 ... bit9=key_9, bit10=*, bit11=#
reg        old_state2;

always @(posedge clk_sys) begin
    old_state2 <= ps2_key[10];
    if (old_state2 != ps2_key[10]) begin
        case (ps2_key[8:0])
            9'h03E: kb2_keys[1]  <= ps2_key[9]; // 8 -> 1
            9'h046: kb2_keys[2]  <= ps2_key[9]; // 9 -> 2
            9'h045: kb2_keys[3]  <= ps2_key[9]; // 0 -> 3
            9'h043: kb2_keys[4]  <= ps2_key[9]; // I -> 4
            9'h044: kb2_keys[5]  <= ps2_key[9]; // O -> 5
            9'h04D: kb2_keys[6]  <= ps2_key[9]; // P -> 6
            9'h042: kb2_keys[7]  <= ps2_key[9]; // K -> 7
            9'h04B: kb2_keys[8]  <= ps2_key[9]; // L -> 8
            9'h04C: kb2_keys[9]  <= ps2_key[9]; // ; -> 9
            9'h041: kb2_keys[10] <= ps2_key[9]; // , -> *
            9'h049: kb2_keys[0]  <= ps2_key[9]; // . -> 0
            9'h04A: kb2_keys[11] <= ps2_key[9]; // / -> #
        endcase
    end
end

/////////////////  RESET  /////////////////////////

wire reset = RESET | status[0] | buttons[1] | ioctl_download;

wire cart_wr       = ioctl_wr & cart_download;

/////////////////  Memory  ////////////////////////

wire [12:0] bios_a;
wire  [7:0] bios_d;

// FES: loaded at launch. Upstream builds Coleco's BIOS into the core.
spram #(13,8) rom
(
	.clock(clk_sys),
	.address(boot_download ? ioctl_addr[12:0] : bios_a),
	.data(ioctl_dout),
	.wren(boot_download & ioctl_wr & ~|ioctl_addr[24:13]),
	.q(bios_d)
);

wire [14:0] cpu_ram_a;
wire        ram_we_n, ram_ce_n;
wire  [7:0] ram_di;
wire  [7:0] ram_do;

wire [14:0] ram_a = (extram)            ? cpu_ram_a       :
                        (status[5:4] == 1)  ? cpu_ram_a[12:0] :
                        (status[5:4] == 0)  ? cpu_ram_a[9:0]  :
                        (sg1000)            ? cpu_ram_a[12:0] :
                                              cpu_ram_a;

spram #(15) ram
(
	.clock(clk_sys),
	.address(ram_a),
	.wren(ce_10m7 & ~(ram_we_n | ram_ce_n)),
	.data(ram_do),
	.q(ram_di)
);

wire [13:0] vram_a;
wire        vram_we;
wire  [7:0] vram_di;
wire  [7:0] vram_do;

spram #(14) vram
(
	.clock(clk_sys),
	.address(vram_a),
	.wren(vram_we),
	.data(vram_do),
	.q(vram_di)
);

wire [19:0] cart_a;
wire  [7:0] cart_d;
wire        cart_rd;

reg [5:0] cart_pages;
always @(posedge clk_sys) if(cart_wr) cart_pages <= ioctl_addr[19:14];

// FES: rtl/sdram.sv forwards SDRAM_CLK, the inverted clk_sys.
sdram sdram
(
	.*,
	.init(~pll_locked),
	.clk(clk_sys),

   .wtbt(0),
   .addr(cart_download ? ioctl_addr : cart_a),
   .rd(cart_rd),
   .dout(cart_d),
   .din(ioctl_dout),
   .we(cart_wr),
   .ready(sdram_ready)
);

always @(posedge clk_sys) begin
	if(cart_wr) begin
		if(!ioctl_addr) begin
			extram <= 0;
			sg1000 <= (ioctl_index[4:0] == 2);
		end
		if(ioctl_addr[24:13] == 1 && sg1000) extram <= (!ioctl_addr[12:0] | extram) & &ioctl_dout; // 2000-3FFF on SG-1000
	end
end


////////////////  Console  ////////////////////////

assign AUDIO_L = {1'b0,audio,1'b0};
assign AUDIO_R = {1'b0,audio,1'b0};
assign AUDIO_S = 0;
assign AUDIO_MIX = 0;

assign CLK_VIDEO = clk_sys;

wire [1:0] ctrl_p1;
wire [1:0] ctrl_p2;
wire [1:0] ctrl_p3;
wire [1:0] ctrl_p4;
wire [1:0] ctrl_p5;
logic [1:0] ctrl_p6; // FES: was a wire, which Quartus Pro refuses in always_comb
wire [1:0] ctrl_p7 = 2'b11;
wire [1:0] ctrl_p8;
wire [1:0] ctrl_p9 = 2'b11;

// FES: the pad's left stick pushes the D-pad's directions past half way. The core
// asks for a pad with sticks to have buttons enough for the keypad, and FES then
// leaves the left stick to it. An opposite direction of the D-pad wins.
function [3:0] stick_dir(input [15:0] stick, input [3:0] pad); // {up, down, left, right}
	stick_dir = pad | {$signed(stick[15:8]) < -8'sd63 & ~pad[2], $signed(stick[15:8]) > 8'sd63 & ~pad[3],
	                   $signed(stick[7:0])  < -8'sd63 & ~pad[0], $signed(stick[7:0])  > 8'sd63 & ~pad[1]};
endfunction
wire [31:0] joy0_m = {joy0[31:4], stick_dir(stick0, joy0[3:0])};
wire [31:0] joy1_m = {joy1[31:4], stick_dir(stick1, joy1[3:0])};

wire [31:0] joya = status[3] ? joy1_m : joy0_m;
wire [31:0] joyb = status[3] ? joy0_m : joy1_m;

cv_console console
(
	.clk_i(clk_sys),
	.clk_en_10m7_i(ce_10m7),
	.reset_n_i(~reset),
	.por_n_o(),
	.sg1000(sg1000),
	.dahjeeA_i(extram),

	.ctrl_p1_i(ctrl_p1),
	.ctrl_p2_i(ctrl_p2),
	.ctrl_p3_i(ctrl_p3),
	.ctrl_p4_i(ctrl_p4),
	.ctrl_p5_o(ctrl_p5),
	.ctrl_p6_i(ctrl_p6),
	.ctrl_p7_i(ctrl_p7),
	.ctrl_p8_o(ctrl_p8),
	.ctrl_p9_i(ctrl_p9),
	.joy0_i(~{|joya[19:6], 1'b0, joya[5:0]}),
	.joy1_i(~{|joyb[19:6], 1'b0, joyb[5:0]}),

	.bios_rom_a_o(bios_a),
	.bios_rom_d_i(bios_d),

	.cpu_ram_a_o(cpu_ram_a),
	.cpu_ram_we_n_o(ram_we_n),
	.cpu_ram_ce_n_o(ram_ce_n),
	.cpu_ram_d_i(ram_di),
	.cpu_ram_d_o(ram_do),

	.vram_a_o(vram_a),
	.vram_we_o(vram_we),
	.vram_d_o(vram_do),
	.vram_d_i(vram_di),

	.cart_pages_i(cart_pages),
	.cart_a_o(cart_a),
	.cart_d_i(cart_d),
	.cart_rd(cart_rd),

	.border_i(status[6]),
	.rgb_r_o(R),
	.rgb_g_o(G),
	.rgb_b_o(B),
	.hsync_n_o(hsync),
	.vsync_n_o(vsync),
	.hblank_o(hblank),
	.vblank_o(vblank),

	.audio_o(audio)
);

assign VGA_F1 = 0;
assign VGA_SL = 2'd0; // FES: no scanline effect

reg hs_o, vs_o;
always @(posedge CLK_VIDEO) begin
	hs_o <= ~hsync;
	if(~hs_o & ~hsync) vs_o <= ~vsync;
end

// FES: the native picture, registered on its pixel enable, in place of
// video_mixer. The enable is a one-clock pulse on CLK_VIDEO, so CE_PIXEL
// follows it a clock later with the pixel it marks.
reg        vid_ce = 0;
reg [23:0] vid_rgb;
reg        vid_hs, vid_vs, vid_de;
always @(posedge CLK_VIDEO) begin
	vid_ce <= ce_5m3;
	if (ce_5m3) begin
		vid_rgb <= {R, G, B};
		vid_hs  <= hs_o;
		vid_vs  <= vs_o;
		vid_de  <= ~(hblank | vblank);
	end
end
assign CE_PIXEL = vid_ce;
assign {VGA_R, VGA_G, VGA_B} = vid_rgb;
assign {VGA_HS, VGA_VS, VGA_DE} = {vid_hs, vid_vs, vid_de};

////////////////  Control  ////////////////////////

// OR into the existing keypad bit positions before keypad0/keypad1 are built
wire [19:0] joya_kb = joya | {2'b0, kb1_keys[9:0], kb1_keys[11], kb1_keys[10], 6'b0};
wire [19:0] joyb_kb = joyb | {2'b0, kb2_keys[9:0], kb2_keys[11], kb2_keys[10], 6'b0};

wire [0:19] keypad0 = {joya_kb[8],joya_kb[9],joya_kb[10],joya_kb[11],joya_kb[12],joya_kb[13],joya_kb[14],joya_kb[15],joya_kb[16],joya_kb[17],joya_kb[6],joya_kb[7],joya_kb[18],joya_kb[19],joya_kb[3],joya_kb[2],joya_kb[1],joya_kb[0],joya_kb[4],joya_kb[5]};
wire [0:19] keypad1 = {joyb_kb[8],joyb_kb[9],joyb_kb[10],joyb_kb[11],joyb_kb[12],joyb_kb[13],joyb_kb[14],joyb_kb[15],joyb_kb[16],joyb_kb[17],joyb_kb[6],joyb_kb[7],joyb_kb[18],joyb_kb[19],joyb_kb[3],joyb_kb[2],joyb_kb[1],joyb_kb[0],joyb_kb[4],joyb_kb[5]};
wire [0:19] keypad[2]; // FES: assigned apart from the declaration
assign keypad[0] = keypad0;
assign keypad[1] = keypad1;

reg [3:0] ctrl1[2] = '{'0,'0};
assign {ctrl_p1[0],ctrl_p2[0],ctrl_p3[0],ctrl_p4[0]} = ctrl1[0];
assign {ctrl_p1[1],ctrl_p2[1],ctrl_p3[1],ctrl_p4[1]} = ctrl1[1];

localparam cv_key_0_c        = 4'b0011;
localparam cv_key_1_c        = 4'b1110;
localparam cv_key_2_c        = 4'b1101;
localparam cv_key_3_c        = 4'b0110;
localparam cv_key_4_c        = 4'b0001;
localparam cv_key_5_c        = 4'b1001;
localparam cv_key_6_c        = 4'b0111;
localparam cv_key_7_c        = 4'b1100;
localparam cv_key_8_c        = 4'b1000;
localparam cv_key_9_c        = 4'b1011;
localparam cv_key_asterisk_c = 4'b1010;
localparam cv_key_number_c   = 4'b0101;
localparam cv_key_pt_c       = 4'b0100;
localparam cv_key_bt_c       = 4'b0010;
localparam cv_key_none_c     = 4'b1111;

generate 
	genvar i;
	for (i = 0; i <= 1; i++) begin : ctl
		always_comb begin
			reg [3:0] ctl1, ctl2;
			reg p61,p62;
			
			ctl1 = 4'b1111;
			ctl2 = 4'b1111;
			p61 = 1;
			p62 = 1;

			if (~ctrl_p5[i]) begin
				casex(keypad[i][0:13]) 
					'b1xxxxxxxxxxxxx: ctl1 = cv_key_0_c;
					'b01xxxxxxxxxxxx: ctl1 = cv_key_1_c;
					'b001xxxxxxxxxxx: ctl1 = cv_key_2_c;
					'b0001xxxxxxxxxx: ctl1 = cv_key_3_c;
					'b00001xxxxxxxxx: ctl1 = cv_key_4_c;
					'b000001xxxxxxxx: ctl1 = cv_key_5_c;
					'b0000001xxxxxxx: ctl1 = cv_key_6_c;
					'b00000001xxxxxx: ctl1 = cv_key_7_c;
					'b000000001xxxxx: ctl1 = cv_key_8_c;
					'b0000000001xxxx: ctl1 = cv_key_9_c;
					'b00000000001xxx: ctl1 = cv_key_asterisk_c;
					'b000000000001xx: ctl1 = cv_key_number_c;
					'b0000000000001x: ctl1 = cv_key_pt_c;
					'b00000000000001: ctl1 = cv_key_bt_c;
					'b00000000000000: ctl1 = cv_key_none_c;
				endcase
				p61 = ~keypad[i][19]; // button 2
			end

			if (~ctrl_p8[i]) begin
				ctl2 = ~keypad[i][14:17];
				p62 = ~keypad[i][18];  // button 1
			end
			
			ctrl1[i] = ctl1 & ctl2;
			ctrl_p6[i] = p61 & p62;
		end
	end
endgenerate


endmodule
