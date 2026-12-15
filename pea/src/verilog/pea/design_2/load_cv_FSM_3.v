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

/*******************************************************************************
This FSM implements a nested FSM for mode 1 of the inner product actor.
*******************************************************************************/

/*******************************************************************************
*  Parameters:      A. idx -- is the parameter A, indicates which coefficent 
                    vector we are reading/writing to
*                   B. degree -- the degree of the polynomial, parameter N
*                   C. width -- the bit width for the integer data type
*******************************************************************************/
`timescale 1ns/1ps

module load_cv_FSM_3
        #(parameter idx = 8, degree = 10, width = 16)(
        input clk, rst,
        input start_in,
        input [width - 1 : 0] data_in_fifo,
        input [4 : 0] load_count,
        output reg done_out_child_load,
        output reg load_wr_en,
        output reg rd_data_fifo,
        output reg [3 : 0] load_wr_j,
        output reg [width - 1 : 0] load_data_out);

    localparam START = 3'b000, STATE0_REN = 3'b001, STATE0_R = 3'b010, STATE1 = 3'b011, END = 3'b100;
  
    reg [2 : 0] state, next_state;
    reg [width - 1 : 0] temp_reg_one, next_temp_reg_one;
    reg [log2(degree + 1) - 1 : 0] counter, next_counter;
  
    always @(posedge clk or negedge rst)
    begin
        if (!rst)
        begin 
            state <= START;
            counter <= 0;
	        temp_reg_one <= 0;
        end
        else
        begin 
            state <= next_state;
            counter <= next_counter;
            temp_reg_one <= next_temp_reg_one;
        end
    end

    always @(*) begin
        next_state = START;
        case (state)
        START:
            if (start_in)
                next_state <= STATE0_REN;
            else
                next_state <= START;		    

        STATE0_REN:
            next_state <= STATE0_R;
		
		STATE0_R:
            next_state <= STATE1;

        STATE1:
            if (counter >= degree)
                next_state <= END;
            else
                next_state <= STATE0_REN;
					 
        END:
            next_state <= START;
			
		 default:
			next_state <= START;
        endcase
    end

    always @(*) begin
        load_wr_en = 0;
        rd_data_fifo = 0;
        done_out_child_load = 0;
        next_counter = counter;
        load_wr_j = counter;
        load_data_out = 0;
        next_temp_reg_one = temp_reg_one;

        case (state)
            START: begin
                next_counter = 0;
                load_wr_j = 0;
            end
            STATE0_REN: begin
                rd_data_fifo = (counter < load_count);
            end
            STATE0_R: begin
                if (counter < load_count)
                    next_temp_reg_one = data_in_fifo;
                else
                    next_temp_reg_one = 0;
            end
            STATE1: begin
                load_wr_en = 1;
                load_data_out = temp_reg_one;
                if (counter >= degree)
                    next_counter = 0;
                else
                    next_counter = counter + 1'b1;
            end
            END: begin
                done_out_child_load = 1;
                next_counter = 0;
            end
            default: begin
                next_counter = 0;
                load_wr_j = 0;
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
  
