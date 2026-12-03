module uc_simple (
	input wire clk, rst,
	input wire [6:0] opcode,
	input wire [2:0] funct3,
	input wire take_branch,
	output reg reg_write, mem_read, mem_write,
	output wire alu_src,		// 0: rs2, 1: imm_i
	output wire result_src,		// 0: ALU, 1: RAM
	output reg ir_en, pc_en,
	output reg pc_src,			// 0: PC+4, 1: destino del salto
	output wire [2:0] alu_op
	);

	localparam	OP_R = 7'b0110011,
				OP_I = 7'b0010011,
				OP_LOAD = 7'b0000011,
				OP_STORE = 7'b0100011,
				OP_BRANCH = 7'b1100011;

	localparam	ALU_ADD = 3'b000,
				ALU_MUL = 3'b001;

	localparam	FETCH = 4'd0,		// la ROM entrega la instruccion
				LOAD_IR = 4'd1,		// guarda la instruccion y PC+4
				DECODE = 4'd2,
				EXEC_R = 4'd3,
				EXEC_MUL = 4'd4,
				MEM_ADDR = 4'd5,
				MEM_READ = 4'd6,
				MEM_WRITE = 4'd7,
				WRITEBACK = 4'd8,
				EXEC_BR = 4'd9,		// compara para el salto
				BRANCH = 4'd10;		// carga el destino en el PC

	reg [3:0] current_state, next_state;

	always @(posedge clk or negedge rst) begin
		if (!rst)
			current_state <= FETCH;
		else
			current_state <= next_state;
	end

	always @(*) begin
		case (current_state)
			FETCH:    next_state = LOAD_IR;
			LOAD_IR:  next_state = DECODE;
			DECODE: begin
				case (opcode)
					OP_R:      next_state = (funct3 == 3'b001) ? EXEC_MUL : EXEC_R;
					OP_I:      next_state = EXEC_R;
					OP_LOAD:   next_state = MEM_ADDR;
					OP_STORE:  next_state = MEM_ADDR;
					OP_BRANCH: next_state = EXEC_BR;
					default:   next_state = FETCH;
				endcase
			end
			EXEC_R:    next_state = WRITEBACK;
			EXEC_MUL:  next_state = WRITEBACK;
			MEM_ADDR:  next_state = (opcode == OP_LOAD) ? MEM_READ : MEM_WRITE;
			MEM_READ:  next_state = WRITEBACK;
			EXEC_BR:   next_state = take_branch ? BRANCH : FETCH;
			default:   next_state = FETCH;
		endcase
	end

	// Dependen solo de la instruccion, asi la ALU no cambia entre estados
	assign alu_src    = (opcode == OP_I) | (opcode == OP_LOAD) | (opcode == OP_STORE);
	assign result_src = (opcode == OP_LOAD);
	assign alu_op     = ((opcode == OP_R) && (funct3 == 3'b001)) ? ALU_MUL : ALU_ADD;

	always @(*) begin
		reg_write = 0;
		mem_read  = 0;
		mem_write = 0;
		ir_en     = 0;
		pc_en     = 0;
		pc_src    = 0;
		case (current_state)
			LOAD_IR:   begin ir_en = 1; pc_en = 1; end
			MEM_READ:  mem_read = 1;
			MEM_WRITE: mem_write = 1;
			WRITEBACK: reg_write = 1;
			BRANCH:    begin pc_en = 1; pc_src = 1; end
			default: ;
		endcase
	end
endmodule
