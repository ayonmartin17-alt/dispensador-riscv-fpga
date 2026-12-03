module freq_divider #(parameter DIV = 50000) (
	input wire clk_in,
	output wire clk_out
);
	reg [15:0] cuenta = 16'd0;
	reg clk_r = 1'b0;

	always @(posedge clk_in) begin
		if (cuenta == DIV - 1) begin
			cuenta <= 16'd0;
			clk_r <= ~clk_r;
		end else
			cuenta <= cuenta + 1'b1;
	end

	assign clk_out = clk_r;
endmodule
