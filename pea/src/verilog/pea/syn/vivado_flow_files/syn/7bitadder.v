`timescale 1ns/1ps
module adder(A, B, CI, SUM, CO);  
input  CI;  
input  [6:0] A;  
input  [6:0] B;  
output [6:0] SUM;  
output CO; 

wire [7:0] tmp;
 
  assign tmp = A + B + CI;  
  assign SUM = tmp [6:0];  
  assign CO  = tmp [7]; 
  
endmodule 
