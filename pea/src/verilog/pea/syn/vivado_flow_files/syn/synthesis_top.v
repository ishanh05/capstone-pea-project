`timescale 1ns / 1ps

module synthesis_top(
    input [14:0] sw,
    output [7:0] led
    );
    
 adder A(.CI(sw[14]),
         .A(sw[6:0]),
         .B(sw[13:7]),
         .SUM(led[6:0]),
         .CO(led[7]));
         
endmodule
