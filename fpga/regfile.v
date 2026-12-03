// x1..x5 contadores, x6 leds de dispensado, x7 leds de advertencia, x31 botones (solo lectura)
module regfile (
	input wire			clk, rst, we,
	input wire [4:0]	rs1, rs2, rd,
	input wire [31:0]	wdata,
	input wire [2:0]	botones,
	output wire [31:0]	rdata1, rdata2,
	output wire [3:0]	c_par, c_nap, c_lor, c_ibu, c_asp,
	output wire [4:0]	led_disp, led_warn
);

	reg [31:0] regs [0:31];
	integer i;

	initial begin
		for (i = 0; i < 32; i = i + 1) regs[i] = 32'd0;
		for (i = 1; i <= 5; i = i + 1) regs[i] = 32'd9;
	end

	assign rdata1 = (rs1 == 0) ? 32'd0 : (rs1 == 31) ? {29'd0, botones} : regs[rs1];
	assign rdata2 = (rs2 == 0) ? 32'd0 : (rs2 == 31) ? {29'd0, botones} : regs[rs2];

	always @(posedge clk) begin
		if (!rst) begin
			for (i = 0; i < 32; i = i + 1) regs[i] <= 32'd0;
			for (i = 1; i <= 5; i = i + 1) regs[i] <= 32'd9;
		end else if (we && rd != 0 && rd != 31)
			regs[rd] <= wdata;
	end

	assign c_par = regs[1][3:0];
	assign c_nap = regs[2][3:0];
	assign c_lor = regs[3][3:0];
	assign c_ibu = regs[4][3:0];
	assign c_asp = regs[5][3:0];
	assign led_disp = regs[6][4:0];
	assign led_warn = regs[7][4:0];
endmodule
