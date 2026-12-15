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
This FSM evaluates coefficient vectors for EVP/EVB/SMU firings. SMU scales
the completed polynomial result by scalar.
*******************************************************************************/

/*******************************************************************************
*  Parameters:      A. degree -- maximum polynomial degree stored in the CV
*                   B. width -- bit width of each signed input and coefficient
*                   C. result_width -- bit width of the signed evaluation result
*                   D. scalar -- multiplier applied to the completed result
*******************************************************************************/
`timescale 1ns/1ps

module eval_FSM_3
        #(parameter idx = 8, degree = 10, width = 16, result_width = 32)(
        input clk, rst,
        input start_in,
        input [width - 1 : 0] data_in_fifo,
        input [width * (degree + 1) - 1 : 0] coeff_vector_q,
        input signed [7 : 0] scalar,
        input [3 : 0] eval_degree,
        input eval_cv_ok,
        input [4 : 0] eval_count,
        input [7 : 0] eval_input_count,
        input [width : 0] error,
        output reg done_out_child_eval,
        output reg eval_coeff_rd_en,
        output reg [3 : 0] eval_coeff_j,
        output reg rd_data_fifo,
        output reg wr_result_fifo,
        output reg wr_status_fifo,
        output [result_width - 1 : 0] result_out,
        output reg [width - 1 : 0] status_out);

    localparam START = 3'b000,
               STATE_READ = 3'b001,
               STATE_CAPTURE = 3'b010,
               STATE_COMPUTE = 3'b011,
               STATE_WRITE = 3'b100,
               END = 3'b101;
  
    reg [2 : 0] state, next_state;
    localparam polynomial_width = width * (degree + 1) + log2(degree + 1);
    localparam accumulator_width = polynomial_width > result_width
                                 ? polynomial_width : result_width;
    reg [accumulator_width - 1 : 0] acc, next_acc;
    reg [4 : 0] counter, next_counter;
    // Used to drain all encoded b inputs when b is invalid.
    reg [7 : 0] input_counter, next_input_counter;
    reg [log2(degree + 1) - 1 : 0] inner_counter, next_inner_counter;
    reg [width - 1 : 0] x_val, next_x_val;

    wire [3 : 0] coeff_index;
    wire signed [width - 1 : 0] signed_coeff;
    localparam arithmetic_width = accumulator_width + width;
    localparam scaled_width = result_width + 8;
    wire signed [arithmetic_width - 1 : 0] extended_acc;
    wire signed [arithmetic_width - 1 : 0] extended_x;
    wire signed [arithmetic_width - 1 : 0] extended_coeff;
    wire signed [arithmetic_width - 1 : 0] sum;
    wire signed [scaled_width - 1 : 0] signed_result;
    wire signed [scaled_width - 1 : 0] signed_scalar;
    wire signed [scaled_width - 1 : 0] scaled_result;
    wire [width : 0] effective_error = (error == 0 && !eval_cv_ok)
        ? {{width{1'b0}}, 1'b1} : error;

    assign coeff_index = eval_degree - inner_counter;
    assign signed_coeff = coeff_vector_q[coeff_index * width +: width];
    assign extended_acc = {{width{acc[accumulator_width - 1]}}, acc};
    assign extended_x = {{accumulator_width{x_val[width - 1]}}, x_val};
    assign extended_coeff = {{accumulator_width{signed_coeff[width - 1]}}, signed_coeff};
    assign sum = extended_acc * extended_x + extended_coeff;
    assign signed_result = {{8{acc[result_width - 1]}}, acc[result_width - 1 : 0]};
    assign signed_scalar = {{result_width{scalar[7]}}, scalar};
    assign scaled_result = signed_result * signed_scalar;
    // SMU scales once after Horner evaluation; EVP and EVB supply scalar = 1.
    assign result_out = (effective_error != 0)
        ? {result_width{1'b0}} : scaled_result[result_width - 1 : 0];

    always @(posedge clk or negedge rst) begin
        if (!rst) begin
            state <= START;
            acc <= 0;
            counter <= 0;
            input_counter <= 0;
            inner_counter <= 0;
            x_val <= 0;
        end else begin
            state <= next_state;
            acc <= next_acc;
            counter <= next_counter;
            input_counter <= next_input_counter;
            inner_counter <= next_inner_counter;
            x_val <= next_x_val;
        end
    end

    always @(*) begin
        next_state = state;

        case (state)
            START: begin
                if (start_in) begin
                    if (eval_count == 0)
                        next_state = END;
                    else if (effective_error == 2 && eval_input_count == 0)
                        next_state = STATE_WRITE;
                    else
                        next_state = STATE_READ;
                end
            end

            STATE_READ:
                next_state = STATE_CAPTURE;

            STATE_CAPTURE: begin
                if (effective_error == 2 &&
                    input_counter + 8'd1 < eval_input_count)
                    next_state = STATE_READ;
                else if (effective_error != 0)
                    next_state = STATE_WRITE;
                else
                    next_state = STATE_COMPUTE;
            end

            STATE_COMPUTE: begin
                if (inner_counter == eval_degree)
                    next_state = STATE_WRITE;
            end

            STATE_WRITE: begin
                if (counter == eval_count - 1'b1)
                    next_state = END;
                else
                    next_state = STATE_READ;
            end

            END:
                next_state = START;

            default:
                next_state = START;
        endcase
    end

    always @(*) begin
        next_acc = acc;
        next_counter = counter;
        next_input_counter = input_counter;
        next_inner_counter = inner_counter;
        next_x_val = x_val;
        done_out_child_eval = 0;
        eval_coeff_rd_en = 0;
        eval_coeff_j = 0;
        rd_data_fifo = 0;
        wr_result_fifo = 0;
        wr_status_fifo = 0;
        status_out = effective_error[width - 1 : 0];

        case (state)
            START: begin
				next_acc = 0;
				next_counter = 0;
				next_input_counter = 0;
				next_inner_counter = 0;
				next_x_val = 0;
            end

            STATE_READ: begin
				rd_data_fifo = 1;
            end

            STATE_CAPTURE: begin
				if (effective_error == 2) begin
				    if (input_counter < eval_input_count)
				        next_input_counter = input_counter + 8'd1;
				end else begin
				    next_x_val = data_in_fifo;
				    next_acc = 0;
				    next_inner_counter = 0;
				end
            end

            STATE_COMPUTE: begin
				eval_coeff_rd_en = 1;
				eval_coeff_j = coeff_index;
				next_acc = sum[accumulator_width - 1 : 0];
				if (inner_counter == eval_degree) begin
				    next_inner_counter = 0;
				end else begin
				    next_inner_counter = inner_counter + 1'b1;
				end
            end

            STATE_WRITE: begin
				wr_result_fifo = 1;
				wr_status_fifo = 1;
				if (counter == eval_count - 1'b1) begin
				    next_counter = 0;
				end else begin
				    next_counter = counter + 1'b1;
				end
            end

            END: begin
				done_out_child_eval = 1;
				next_counter = 0;
				next_input_counter = 0;
				next_inner_counter = 0;
            end

            default: begin
				next_acc = 0;
				next_counter = 0;
				next_inner_counter = 0;
				next_x_val = 0;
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
  
