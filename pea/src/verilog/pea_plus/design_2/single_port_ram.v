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

data:  one data entry to be written into the RAM

wr_vector, wr_entry: vector and entry address for writing data

rd_vector: vector address for reading a complete coefficient vector

wr_en: enable signal for activating write operation (active high)

rd_en: enable signal for activating reading operation (active high)

clk: clock

--- OUTPUT: ---

q: coefficient vector that is read out of the RAM

--- PARAMETERS: ---    

idx: the number of vectors stored in the RAM

degree: the highest entry index in each vector; each vector has degree + 1 entries

width: the bit width for the integer data type used in the inner product 
operations
*******************************************************************************/

`timescale 1ns/1ps
module single_port_ram
        #(parameter idx = 8, degree = 10, width = 16)(  
        input [width - 1 : 0] data,
        input [log2(idx) - 1 : 0] wr_vector,
        input [log2(degree + 1) - 1 : 0] wr_entry,
        input [log2(idx) - 1 : 0] rd_vector,
        input wr_en, re_en, clk,
        output [width * (degree + 1) - 1 : 0] q);

    localparam vector_width = width * (degree + 1);
    reg [vector_width - 1 : 0] ram[0 : idx - 1];
	
    always @ (posedge clk)
    begin
        if (wr_en) begin
            ram[wr_vector][wr_entry * width +: width] <= data;
        end
    end
		
    assign q = re_en
            ? ram[rd_vector] : {vector_width{1'b0}};
 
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
