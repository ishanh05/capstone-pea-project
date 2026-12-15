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
* Name            : pea plus invoke module (actor invoke module)
* Description     : top-level for invoke module of pea plus actor
* FSM description : IDLE state -- the actor is not executing
*                   FIRING_START state -- the actor start to execute by 
*                   entering sub-level FSM                   
*                   FIRING_WAIT state -- the actor is executing before  
*                   done_out signal  
* Sub modules     : firing_state_FSM2 (level 2 FSM for execution part of actor)
* Input ports     : data_in_fifo -- data from input fifo
*                   control_in_fifo -- data from input fifo
*                   invoke - LIDE-V standard actor invoke signal
*                   next_mode_in -- LIDE-V standard next mode in signal
* Output ports    : rd_data_fifo -- read enable signal for input data fifo
*                   rd_control_fifo -- read enable signal for input control fifo
*                   next_mode_out -- LIDE-V standard next mode out signal
*                   FC - LIDE-V standard firing complete signal  
*                   wr_result_fifo -- output result fifo write enable signal
*                   wr_status_fifo -- output status fifo write enable signal
*                   result_out -- output data for writing into output fifo
*                   status_out -- output status for writing into output fifo
*  Parameters     : A. size -- the number of tokens (integers) in each
*                   input vector. So, if size = N, then this actor
*                   performs an N x N inner product.
*                   B. width -- the bit width for the integer data type
*                   used in the inner product operations
*
* The actor is a CFDF actor.
* The actor has seven modes: m1, m2, m3, m4, m5, m6, m7.
* Each mode m, the actor has it's own consumption rate on each edge.
* The production rate
* on the output edge is denoted by P. The following table shows
* the production and consumption rates for the actors modes.
* --------------------
* Mode       C       P
* --------------------
* m1 (STP)   N+1     0 
* m2 (EVP)   1       1 
* m3 (EVB)   b       b 
* m4 (RST)   0       0 
* m5 (CCV)   1       0
* m6 (SMU)   1       1
* m7 (FETCH) 1       0 
* -------------------
******************************************************************************/
`timescale 1ns/1ps

module pea_plus_invoke_top_module_1
        #(parameter idx = 8, degree = 10, width = 16, result_width = 32)(    
        input clk,rst,
        input [width - 1 : 0] data_in_fifo,
        input [width - 1 : 0] control_in_fifo, 
        input invoke,
        input [2 : 0] next_mode_in,
        output rd_data_fifo,
        output rd_control_fifo,
        output [2 : 0] next_mode_out,
        output FC,
        output wr_result_fifo,
		output wr_status_fifo,
		output [result_width - 1 : 0] result_out,
        output [width - 1 : 0] status_out);

    localparam STATE_IDLE = 2'b00, STATE_FIRING_START = 2'b01, 
               STATE_FIRING_WAIT = 2'b10;
    localparam MODE_ONE = 3'b000, MODE_TWO = 3'b001, MODE_THREE = 3'b010,
				MODE_FOUR = 3'b011, MODE_FIVE = 3'b100, MODE_SIX = 3'b101, MODE_SEVEN = 3'b110;
      
	reg [1 : 0] state_module, next_state_module;
    reg start_in_child;
    
    wire done_out_child;

    assign FC = done_out_child;

    /* Instantiation of nested FSM for actor firing state. */         
    firing_state_FSM2 #(.idx(idx), .degree(degree), .width(width), .result_width(result_width))
            FSM2(clk, rst, data_in_fifo, control_in_fifo, start_in_child, 
			next_mode_in, rd_data_fifo, rd_control_fifo, next_mode_out, 
			done_out_child, wr_result_fifo, wr_status_fifo, result_out, status_out);
         
    always @(posedge clk) 
    begin 
        if (!rst)
        begin 
            state_module <= STATE_IDLE;
        end
        else
        begin 
            state_module <= next_state_module;
        end
    end
   
    /* State evolution of the top-level FSM for this module */ 
    always @(state_module, invoke, done_out_child) 
    begin 
        case (state_module)
        STATE_IDLE:
        begin
            /* This is a leaf-level state */
            if (invoke)
            begin
                next_state_module <= STATE_FIRING_START;
            end    
            else
            begin
                next_state_module <= STATE_IDLE;
            end
        end
        STATE_FIRING_START:
        begin 
            /* Configure and execute nested FSM */
            next_state_module <= STATE_FIRING_WAIT;
        end
        STATE_FIRING_WAIT:
        begin
            /* Continue after nested FSM completes */
            if (done_out_child) 
                next_state_module <= STATE_IDLE;
            else
                next_state_module <= STATE_FIRING_WAIT;
        end
        default:
        begin
            next_state_module <= STATE_IDLE;
        end
        endcase
    end
	
	/* start_in_child signal assignment */
	always @(state_module) 
	begin
        case (state_module)
			STATE_IDLE:  start_in_child <= 0;

			STATE_FIRING_START: start_in_child <= 1;
	 
			STATE_FIRING_WAIT: start_in_child <= 0;
			  
			default: start_in_child <= 0;
        endcase
	end
    
endmodule    
