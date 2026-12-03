// RAM de n bits para el tamaño de palabra (profundidad)
// va a tener 2^m direcciones	
module ram#(
	parameter addr_width = 4, //2^4 direcciones
	parameter data_width = 32
	)(
	input						clk,
	input						we,	//we=0: modo lectura we=1: modo escritura
	input [addr_width-1:0]		addr,
	input [data_width-1:0]		data_in,
	output reg [data_width-1:0]	data_out
	);
	//declaración de la memoria
	reg [data_width-1:0] ram_data [0:(2**addr_width)-1];
	
	integer i;
	initial begin
		for (i = 0; i < (2**addr_width); i = i + 1)
			ram_data[i] = {data_width{1'b0}}; //inicialización de todas las direcciones en 0
	end
	//proceso para escritura/lectura
	always @(posedge clk) begin
		if (we)
			ram_data[addr] <= data_in;
		data_out <= ram_data[addr];
	end
endmodule
