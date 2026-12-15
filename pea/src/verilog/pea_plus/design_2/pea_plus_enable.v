/******************************************************************************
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
******************************************************************************/

/******************************************************************************
* Name: pea_plus enable module (actor enable module)
* Description: enable module for pea plus actor, this actor has three
*              modes (MODE_ONE, MODE_TWO, MODE_THREE)
* Sub modules: None
* Input ports: pop_in_fifo1 - population of input fifo1
*              pop_in_fifo2 - population of input fifo2 
*              free_space_fifo1 - free space of output fifo1
*              mode - pea actor mode for checking enable condition
* Output port: enable (active high)
*
* Refer to the corresponding invoke module (invoke_top_module_1.v) for 
* documentation about the actor modes and their production and consumption 
* rates.
******************************************************************************/

`timescale 1ns / 1ps
module pea_plus_enable
        #(parameter buffer_size = 64, buffer_size_out = buffer_size)(
        input [log2(buffer_size + 1) - 1 : 0] pop_control_fifo,
        input [log2(buffer_size + 1) - 1 : 0] pop_data_fifo,
        input [log2(buffer_size_out + 1) - 1 : 0] free_space_result_fifo,
		input [log2(buffer_size_out + 1) - 1 : 0] free_space_status_fifo,
		input [2 : 0] mode,
		input [3:0] N,
		input [7:0] b,
        output reg enable);
  
    localparam STP = 3'b000, EVP = 3'b001, EVB = 3'b010, RST = 3'b011, CCV = 3'b100, SMU = 3'b101, FETCH = 3'b110;
    wire [7:0] required_output_count = (b > 8'd31) ? 8'd1 : b;
 
    always @(*)
    begin 
		enable = 1'b0;
        case (mode)
			FETCH: begin 
				if (pop_control_fifo > 0)
					enable = 1;
				else 
					enable = 0;
			end
        	STP: begin
            	if (pop_data_fifo >= N + 1)
                	enable = 1;
            	else
                	enable = 0;
        	end
        	EVP: begin
        		if ((free_space_result_fifo > 0 && free_space_status_fifo > 0)
									&& pop_data_fifo >= 1)
                    enable = 1;
                else
                    enable = 0;
			end    
        	EVB: begin 
                if ((free_space_result_fifo >= required_output_count
                        && free_space_status_fifo >= required_output_count)
                        && pop_data_fifo >= b)
                    enable = 1;
                else
                    enable = 0;
        	end
			RST: begin
				enable = 1;
			end
			CCV: begin
				if (pop_data_fifo >= 1)
					enable = 1;
				else
					enable = 0;
			end
			SMU: begin
				if ((free_space_result_fifo > 0 && free_space_status_fifo > 0)
									&& pop_data_fifo >= 1)
					enable = 1;
				else
					enable = 0;
			end
        	default: begin 
            	enable = 0;
			end
        endcase
    end
    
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
