/*******************************************************************************
@ddblock_begin copyright

Copyright (c) 1997-2026
Maryland DSPCAD Research Group, The University of Maryland at College Park 

Permission is hereby granted, without written agreement and without
license or royalty fees, to use, copy, modify, and distribute this
software and its documentation for any purpose, provided that the above
copyright notice and the following two paragraphs appear in all copies
of this software.

IN NO EVENT SHALL THE UNIVERSITY OF MARYLAND BE LIABLE TO ANY PARTY
FOR DIRECT, INDIRECT, SPECIAL, INCIDENTAL, OR CONSEQUENTIAL DAMAGES
ARISING OUT OF THE USE OF THIS SOFTWARE AND ITS DOCUMENTATION, EVEN IF
THE UNIVERSITY OF MARYLAND HAS BEEN ADVISED OF THE POSSIBILITY OF
SUCH DAMAGE.

THE UNIVERSITY OF MARYLAND SPECIFICALLY DISCLAIMS ANY WARRANTIES,
INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF
MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE. THE SOFTWARE
PROVIDED HEREUNDER IS ON AN "AS IS" BASIS, AND THE UNIVERSITY OF
MARYLAND HAS NO OBLIGATION TO PROVIDE MAINTENANCE, SUPPORT, UPDATES,
ENHANCEMENTS, OR MODIFICATIONS.

@ddblock_end copyright
*******************************************************************************/

/*******************************************************************************
This is a single port RAM (random access memory) module.

--- INPUTS: ---

data:  data to be written into the RAM

addr:  RAM address for writing data

rd_addr: RAM address for reading data

wr_en: enable signal for activating write operation (active high)

rd_en: enable signal for activating reading operation (active high)

clk: clock

--- OUTPUT: ---

q: data that is read out of the RAM

--- PARAMETERS: ---    

size: the number of tokens (integers) in each input vector. So, if size =
N, then this actor performs an N x N inner product.  

width: the bit width for the integer data type used in the inner product 
operations
*******************************************************************************/

`timescale 1ns/1ps
module single_port_ram
        #(parameter SIZE = 8, COEFFICIENTS = 11, WIDTH = 16
)(  
        input [WIDTH - 1 : 0] data,
        input [log2(SIZE) - 1 : 0] addr,
		input [log2(COEFFICIENTS) - 1 : 0] coeff_idx,
        input [log2(SIZE) - 1 : 0] rd_addr,
        input wr_en, re_en, clk,
		input clr_en,
        output [WIDTH*COEFFICIENTS - 1 : 0] q //output is  whole coeff vector 
);

    reg [WIDTH - 1 : 0] ram[SIZE - 1 : 0][COEFFICIENTS - 1 : 0];
	
	integer k;

    always @ (posedge clk)
    begin
        /* Write */
        if (wr_en) begin  
        	//initalize vector for overwriting
        	if (coeff_idx == 0 && clr_en) begin
                ram[addr][0] <= data;
                for (k = 1; k < COEFFICIENTS; k = k + 1) begin
                    ram[addr][k] <= {WIDTH{1'b0}};
                end
            end
			else begin
				//fill in as normal
                ram[addr][coeff_idx] <= data;
            end
		end
    end
		
		/* Read */
	//concat all coeffs into q
    assign q = (re_en) ? {
		ram[rd_addr][10],
		ram[rd_addr][9],
		ram[rd_addr][8],
		ram[rd_addr][7],
		ram[rd_addr][6],
		ram[rd_addr][5],
		ram[rd_addr][4],
		ram[rd_addr][3],
		ram[rd_addr][2],
		ram[rd_addr][1],
		ram[rd_addr][0]		
	} : {(WIDTH*COEFFICIENTS){1'b0}};
 
    function integer log2;
    input [31 : 0] value;
	integer i;
    begin
		  if(value==1)
				log2=1;
		  else
			  begin
			  i = value - 1;
			  for (log2 = 0; i > 0; log2 = log2 + 1) begin
					i = i >> 1;
			  end
			  end
    end
    endfunction
	
endmodule
