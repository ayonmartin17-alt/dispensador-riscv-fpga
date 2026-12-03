module rom #(
	parameter addr_width = 6,
	parameter data_width = 32,
	parameter INIT_FILE = "programa_dispensador.txt"
	) (
	input  clk,
	input  [addr_width-1:0] addr,
	output reg [data_width-1:0] data_out
	);

	reg [data_width-1:0] rom_data [0:(2**addr_width)-1];

	initial begin
		$readmemh(INIT_FILE, rom_data);
	end

	always @(posedge clk) begin
		data_out <= rom_data[addr];
	end
endmodule
