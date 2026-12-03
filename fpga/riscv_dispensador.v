module riscv_dispensador (
	input wire clk, rst,
	input wire [2:0] botones,
	output wire [3:0] c_par, c_nap, c_lor, c_ibu, c_asp,
	output wire [4:0] led_disp, led_warn
);

	wire [31:0] pc, pc_next, pc_target;
	wire [31:0] instr_raw, instr;
	wire [6:0] opcode;
	wire [4:0] rd, rs1, rs2;
	wire [2:0] funct3, alu_op;
	wire [31:0] imm_i, imm_b;
	wire reg_write, mem_read, mem_write, alu_src, result_src;
	wire ir_en, pc_en, pc_src, take_branch;
	wire [31:0] rdata1, rdata2, wdata, alu_b, alu_result, ram_rdata;
	wire C, O, Z, N;

	// ---- PC ----
	assign pc_target = pc - 32'd4 + imm_b;	// el PC ya avanzo 4
	assign pc_next = pc_src ? pc_target : pc + 32'd4;
	pipo_register #(.nbits(32), .initial1(32'h00000000)) PC (.clk(clk), .rst(rst), .en(pc_en), .d(pc_next), .q(pc));

	// ---- ROM e IR ----
	rom #(.addr_width(6), .data_width(32), .INIT_FILE("programa_dispensador.txt")) IMEM (.clk(clk), .addr(pc[7:2]), .data_out(instr_raw));
	pipo_register #(.nbits(32), .initial1(32'h00000000)) IR (.clk(clk), .rst(rst), .en(ir_en), .d(instr_raw), .q(instr));

	// ---- Decoder ----
	decoder DEC (.instr(instr), .opcode(opcode), .rd(rd), .rs1(rs1), .rs2(rs2), .funct3(funct3), .imm_i(imm_i), .imm_b(imm_b));

	// ---- Unidad de control ----
	uc_simple UC (.clk(clk), .rst(rst), .opcode(opcode), .funct3(funct3), .take_branch(take_branch),
		.reg_write(reg_write), .mem_read(mem_read), .mem_write(mem_write),
		.alu_src(alu_src), .result_src(result_src),
		.ir_en(ir_en), .pc_en(pc_en), .pc_src(pc_src), .alu_op(alu_op));

	// ---- Register file ----
	regfile RF (.clk(clk), .rst(rst), .we(reg_write), .rs1(rs1), .rs2(rs2), .rd(rd), .wdata(wdata),
		.botones(botones), .rdata1(rdata1), .rdata2(rdata2),
		.c_par(c_par), .c_nap(c_nap), .c_lor(c_lor), .c_ibu(c_ibu), .c_asp(c_asp),
		.led_disp(led_disp), .led_warn(led_warn));

	// ---- ALU ----
	assign alu_b = alu_src ? imm_i : rdata2;
	alu_riscv ALU (.A(rdata1), .B(alu_b), .opcode(opcode), .funct3(funct3), .alu_op(alu_op),
		.result(alu_result), .C(C), .O(O), .Z(Z), .N(N), .take_branch(take_branch));

	// ---- RAM de datos ----
	ram #(.addr_width(4), .data_width(32)) DMEM (.clk(clk), .we(mem_write), .addr(alu_result[5:2]), .data_in(rdata2), .data_out(ram_rdata));

	assign wdata = result_src ? ram_rdata : alu_result;
endmodule
