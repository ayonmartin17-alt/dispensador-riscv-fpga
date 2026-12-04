`timescale 1ns/1ps
// =====================================================================
// tb_dispensador.v  -  Testbench del procesador con dispensador
//
// Usa tiempos CHICOS (1 "segundo" = 200 ciclos) para simular rapido.
// Al final imprime PASA / FALLA en la consola.
// 
// IMPORTANTE: los archivos programa_dispensador.txt y programa_ab_c.txt
// deben estar en la carpeta donde corre la simulacion.
// =====================================================================
module tb_dispensador;

	reg clk = 0;
	reg rst = 0;
	reg modo_auto = 0;
	reg btn = 0;

	wire [31:0] result_out;
	wire servo;
	wire [3:0] dosis;

	// ---- Procesador con el programa del DISPENSADOR (tiempos chicos) ----
	riscv_ab_c #(
		.PROGRAMA("programa_dispensador.txt"),
		.CLK_HZ(200), .DEB_CICLOS(4), .ABIERTO_CICLOS(100),
		.PWM_PERIODO(40), .PWM_CERRADO(2), .PWM_ABIERTO(4)
	) dut (
		.clk(clk), .rst(rst), .modo_auto(modo_auto), .btn(btn),
		.servo(servo), .dosis(dosis), .result_out(result_out)
	);

	// ---- Procesador con tu programa viejo (a+b)*c para comprobar el arreglo ----
	wire servo2; wire [3:0] dosis2; wire [31:0] result_out2;
	riscv_ab_c #(.PROGRAMA("programa_ab_c.txt")) dut_viejo (
		.clk(clk), .rst(rst), .modo_auto(1'b0), .btn(1'b0),
		.servo(servo2), .dosis(dosis2), .result_out(result_out2)
	);

	always #5 clk = ~clk;   // periodo de 10 ns

	integer errores = 0;
	integer dosis_antes;

	task revisa(input [255:0] nombre, input integer obtenido, input integer esperado);
		begin
			if (obtenido == esperado)
				$display("PASA  - %0s: %0d", nombre, obtenido);
			else begin
				$display("FALLA - %0s: obtenido %0d, esperado %0d", nombre, obtenido, esperado);
				errores = errores + 1;
			end
		end
	endtask

	initial begin
		// Reset (el reloj ya corre mientras rst = 0)
		rst = 0;
		repeat (5) @(posedge clk);
		rst = 1;

		// ---------- 1) programa viejo ----------
		repeat (200) @(posedge clk);
		revisa("viejo: x4 = a+b",    dut_viejo.RF.regs[4], 12);
		revisa("viejo: x5 = (a+b)*c", dut_viejo.RF.regs[5], 36);

		// ---------- 2) dispensador en modo MANUAL ----------
		revisa("x7 (intervalo, addi x7,x0,5)", dut.RF.regs[7], 5);
		revisa("manual sin boton: dosis", dosis, 0);

		btn = 1; repeat (20) @(posedge clk); btn = 0;     // primera presion
		repeat (300) @(posedge clk);
		revisa("manual, 1 presion: dosis", dosis, 1);

		btn = 1; repeat (20) @(posedge clk); btn = 0;     // segunda presion
		repeat (300) @(posedge clk);
		revisa("manual, 2 presiones: dosis", dosis, 2);

		// ---------- 3) dispensador en modo AUTOMATICO ----------
		dosis_antes = dosis;
		modo_auto = 1;
		repeat (5000) @(posedge clk);   // 5 s = 1000 ciclos -> ~4 dosis
		revisa("auto, 5000 ciclos: dosis nuevas", dosis - dosis_antes, 4);

		$display("--------------------------------------------");
		if (errores == 0) $display("TODO PASA");
		else              $display("HAY %0d ERRORES", errores);
		$finish;
	end

endmodule
