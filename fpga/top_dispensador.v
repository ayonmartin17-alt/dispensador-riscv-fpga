// DIV = 50000 -> clk_cpu de 500 Hz con el reloj de 50 MHz
module top_dispensador #(parameter DIV = 50000) (
	input wire clk50,
	input wire rst_n,				// reset (0 = presionado)
	input wire [2:0] btn_n,			// [0] 8am, [1] 4pm, [2] 12am (0 = presionado)
	output wire [4:0] led_disp,		// [4] par, [3] nap, [2] lor, [1] ibu, [0] asp
	output wire [4:0] led_warn,		// mismo orden
	output wire [6:0] hex_par, hex_nap, hex_lor, hex_ibu, hex_asp
);

	// reloj lento para el procesador
	wire clk_cpu;
	freq_divider #(.DIV(DIV)) DIVISOR (.clk_in(clk50), .clk_out(clk_cpu));

	// sincroniza botones y reset con clk_cpu
	reg [2:0] b1 = 3'd0, b2 = 3'd0;
	reg r1 = 1'b0, r2 = 1'b0;
	always @(posedge clk_cpu) begin
		b1 <= ~btn_n;
		b2 <= b1;
		r1 <= rst_n;
		r2 <= r1;
	end

	wire [3:0] c_par, c_nap, c_lor, c_ibu, c_asp;

	riscv_dispensador CPU (.clk(clk_cpu), .rst(r2), .botones(b2),
		.c_par(c_par), .c_nap(c_nap), .c_lor(c_lor), .c_ibu(c_ibu), .c_asp(c_asp),
		.led_disp(led_disp), .led_warn(led_warn));

	seg7 S_PAR (.d(c_par), .seg(hex_par));
	seg7 S_NAP (.d(c_nap), .seg(hex_nap));
	seg7 S_LOR (.d(c_lor), .seg(hex_lor));
	seg7 S_IBU (.d(c_ibu), .seg(hex_ibu));
	seg7 S_ASP (.d(c_asp), .seg(hex_asp));
endmodule
