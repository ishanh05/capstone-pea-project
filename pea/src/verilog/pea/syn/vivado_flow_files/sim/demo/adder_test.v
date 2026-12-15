`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer:
//
// Create Date:   13:21:34 04/11/2013
// Design Name:   adder
// Module Name:   Adder Test
// Project Name:  adder
// Target Device:  
// Tool versions: 
// Description: 
//
// Verilog Test Fixture created by ISE for module: adder
//
// Dependencies:
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
////////////////////////////////////////////////////////////////////////////////

module adder_test;

	// Inputs
	wire[6:0] A;
	wire [6:0] B;
	reg CI;

	// Outputs
	wire [6:0] SUM;
	wire CO;
	
    // Test Variables
	integer flag;
	reg [13:0] CAT;

	// Instantiate the Unit Under Test (UUT)
	adder uut (
		.A(A),
		.B(B), 
		.CI(CI), 
		.SUM(SUM), 
		.CO(CO)
	);
	
	assign A = CAT[6:0];
	assign B = CAT[13:7];

	initial begin
		CI = 0;
		flag = 0;

		// test input transitions
		for (CAT = 0; CAT < 128*128-1; CAT = CAT + 1) begin
			#1;
			// test for error
			if ({CO, SUM} != (A+B+CI)%256) begin
				// if error, display input/output case
				flag = 1;
				$display("Error at A = %d, B = %d, CI = %d \n", A, B, CI);
				$display("Sum = %d \n", {CO, SUM});
			end
		end
		
		// display final pass/fail message
		if (flag == 1) $display("Your adder has failed");
		else $display("Your adder has passed");
		
		// ends the simulation
		$finish;

	end
      
endmodule

