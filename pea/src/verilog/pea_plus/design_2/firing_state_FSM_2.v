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
* Name            : pea plus invoke firing state FSM level 2
* Description     : A level 2 FSM. This FSM helps to implement the firing state 
*                   of the invoke module for the pea plus actor 
*
* FSM description : STATE_START - nested FSM start state
*
*                   STATE_MODE_ONE_START - nested FSM for mode 1 start state
*                   
*                   STATE_MODE_ONE_WAIT - execute CFDF mode 1 for the pea plus
*                   actor (STP). This state has two sub-states associated with 
*                   executing a nested FSM.
*                                    
*                   STATE_MODE_TWO_START - nested FSM for mode 2 start state
*
*                   STATE_MODE_TWO_WAIT - execute CFDF mode 2 for the pea plus
*                   actor (EVP). This state has two sub-states associated with 
*                   executing a nested FSM.
*
*                   STATE_MODE_THREE_START - nested FSM for mode 3 start state
*
*                   STATE_MODE_THREE_WAIT - execute CFDF mode 3 for the pea plus
*                   actor (EVB). This state has two sub-states associated with
*                   executing a nested FSM.
*
*                   STATE_MODE_FOUR_START - nested FSM for mode 4 start state
*
*                   STATE_MODE_FOUR_WAIT - execute CFDF mode 4 for the pea plus
*                   actor (RST). This state has two sub-states associated with
*                   executing a nested FSM.
*
*                   STATE_MODE_FIVE_START - nested FSM for mode 5 start state
*
*                   STATE_MODE_FIVE_WAIT - execute CFDF mode 5 for the pea plus
*                   actor (CCV). This state has two sub-states associated with
*                   executing a nested FSM.
*
*                   STATE_MODE_SIX_START - nested FSM for mode 6 start state
*
*                   STATE_MODE_SIX_WAIT - execute CFDF mode 6 for the pea plus
*                   actor (SMU). This state has two sub-states associated with
*                   executing a nested FSM.
*
*                   STATE_MODE_SEVEN_START - nested FSM for mode 7 start state
*
*                   STATE_MODE_SEVEN_WAIT - execute CFDF mode 7 for the pea plus
*                   actor (FETCH). This state has two sub-states associated with
*                   executing a nested FSM.
*
*                   STATE_END - nested FSM end state.
*                              
* Input ports     : data_in_fifo - data input fifo
*                   control_in_fifo - control input fifo
*                   start_in - nested FSM start signal from parent FSM
*                   next_mode_in - selected actor mode
*
* Output ports    : rd_data_fifo - read enable signal for data fifo
*                   rd_control_fifo2 - read enable signal for control fifo
*                   next_mode_out - CFDF next mode output for actor firing
*                   done_out - nested FSM end signal to parent FSM
*                   wr_result_fifo - output result fifo write enable signal
*                   wr_status_fifo - output status fifo write enable signal
*                   result_out - output result for writing into output fifo
*                   status_out - output status fifo
*
*  Parameters     : A. size -- the number of tokens (integers) in each
*                   input vector. So, if size = N, then this actor
*                   performs an N x N inner product.
*                   B. width -- the bit width for the integer data type
*                   used in the inner product operations
*
* Errors          : 0 - Success
*                 : 1 - error with A
*                 : 2 - error with b
*                 : 3 - error with N
*                 : 4 - error with I
*                 : 5 - error with s
******************************************************************************/
`timescale 1ns/1ps

module firing_state_FSM2
        #(parameter idx = 8, degree = 10, width = 16, result_width = 32)(
        input clk,rst,
        input [width - 1 : 0] data_in_fifo, //inpu fifos
        input [width - 1 : 0] control_in_fifo, 
        input start_in,
        input [2 : 0] next_mode_in,
        output rd_data_fifo, // read enable from input fifos
        output reg rd_control_fifo,
        output reg [2 : 0] next_mode_out,
        output reg done_out,
        output reg wr_result_fifo, //write enable to output fifos
		output reg wr_status_fifo,
		output reg [result_width - 1 : 0] result_out, //output fifos
        output reg [width - 1 : 0] status_out);

    localparam MODE_ONE = 3'b000, MODE_TWO = 3'b001, MODE_THREE = 3'b010,
				MODE_FOUR = 3'b011, MODE_FIVE = 3'b100, MODE_SIX = 3'b101, MODE_SEVEN = 3'b110;
    localparam STATE_START = 4'b0000, STATE_MODE_ONE_START = 4'b0001, 
	        STATE_MODE_ONE_WAIT = 4'b0010, STATE_MODE_TWO_START = 4'b0011,
	        STATE_MODE_TWO_WAIT = 4'b0100, STATE_MODE_THREE_START = 4'b0101,
			STATE_MODE_THREE_WAIT = 4'b0110, STATE_MODE_FOUR_START = 4'b0111,
			STATE_MODE_FOUR_WAIT = 4'b1000, STATE_MODE_FIVE_START = 4'b1001,
			STATE_MODE_FIVE_WAIT = 4'b1010, STATE_MODE_SIX_START = 4'b1011,
			STATE_MODE_SIX_WAIT = 4'b1100, STATE_MODE_SEVEN_START = 4'b1101,
			STATE_MODE_SEVEN_WAIT = 4'b1110, STATE_END = 4'b1111;

    wire [result_width - 1 : 0] r_out;
    wire [width - 1 : 0] s_out;
    reg [3 : 0] state_module, next_state_module;
    reg start_in_child_load, start_in_child_eval;
    wire done_out_child_load, done_out_child_eval;
    wire done_out_fetch;
    reg done_out_rst, done_out_ccv, done_out_smu;
    reg [2:0] A; //read by fetch         
    reg [3:0] N; //read by fetch for STP        
    reg [7:0] b; //read by fetch for EVB
    reg [3:0] I; //read by fetch for CCV
    reg signed [7:0] s; //read by fetch for SMU
    reg [width:0] error; //valid bits for fetch values
    reg [7:0] cv_valid; //cv is valid if its index bit is 1 ex cv 0 if cv_valid[0] = 1
    reg [3:0] cv_degree [0:7]; //store the N for each cv
    wire signed [7:0] eff_s;
    
    // load FSM3
    wire load_wr_en; //write enable for loading coefficient vector into ram after stp reading from fifo
    wire [3:0] load_wr_j; //coefficent enrty index in a cv
    wire [width - 1 : 0] load_data_out; // CV entry being loaded
    wire rd_data_load;
    wire [3:0] ram_wr_entry;
    wire [width - 1 : 0] ram_wr_data;
    wire ram_wr_en;
    wire rd_data_ccv;
    wire ccv_write = (state_module == STATE_MODE_FIVE_WAIT);
 
    // eval_FSM_3
    wire eval_coeff_rd_en; //read enable signal from evp,evb to read cv from ram
    wire [3:0] eval_coeff_j;
    wire [width * (degree + 1) - 1 : 0] coeff_vector_q; //cv that we want to valuate
    wire rd_data_eval;
    wire wr_result_eval, wr_status_eval;
    wire [result_width - 1 : 0] eval_result;
    wire [width - 1 : 0] eval_status;
    wire is_evb = (state_module == STATE_MODE_THREE_START) || (state_module == STATE_MODE_THREE_WAIT);
    wire is_smu = (state_module == STATE_MODE_SIX_START) || (state_module == STATE_MODE_SIX_WAIT);

    assign rd_data_fifo = rd_data_load | rd_data_eval | rd_data_ccv;
    assign rd_data_ccv = (state_module == STATE_MODE_FIVE_START);
    assign ram_wr_entry = ccv_write ? I : load_wr_j;
    assign ram_wr_data = ccv_write ? data_in_fifo : load_data_out;
    assign ram_wr_en = ccv_write | load_wr_en;
    assign eff_s = is_smu ? s : 8'sd1;
 
    // Parameters handed to the children (stable for the whole firing)
    wire [4:0] eval_count = is_evb
        ? ((error == 2) ? 5'd1 : b[4:0]) : 5'd1;
    wire [7:0] eval_input_count = is_evb ? b : 8'd1;
    wire [4:0] load_count;
    assign load_count = {1'b0, N} + 5'd1;            // stp reads N + 1 values
    wire [3:0] eval_degree = cv_degree[A];           // N saved by the earlier stp
    wire eval_cv_ok  = cv_valid[A];
    wire [width:0] eval_error = (error == 0 && !eval_cv_ok)
        ? {{width{1'b0}}, 1'b1} : error;

    assign done_out_fetch = (state_module == STATE_MODE_SEVEN_WAIT);
        
    single_port_ram #(.idx(idx), .degree(degree), .width(width))
            CV(
                .data(ram_wr_data),
                .wr_vector(A),
                .wr_entry(ram_wr_entry),
                .rd_vector(A),
                .wr_en(ram_wr_en),
                .re_en(eval_coeff_rd_en),
                .clk(clk),
                .q(coeff_vector_q)
            );

    // fsm3 for stp   
    load_cv_FSM_3 #(.idx(idx), .degree(degree), .width(width))
            load_FSM3(
                .clk(clk),
                .rst(rst),
                .start_in(start_in_child_load),
                .data_in_fifo(data_in_fifo),
                .load_count(load_count),
                .done_out_child_load(done_out_child_load),
                .load_wr_en(load_wr_en),
                .rd_data_fifo(rd_data_load),
                .load_wr_j(load_wr_j),
                .load_data_out(load_data_out)
            );

    // fsm3 for evp and evb
    eval_FSM_3 #(.idx(idx), .degree(degree), .width(width), .result_width(result_width)) eval_FSM3(
        .clk(clk),
        .rst(rst),
        .start_in(start_in_child_eval),
        .data_in_fifo(data_in_fifo), //x value from input fifo
        .rd_data_fifo(rd_data_eval), //read from input fifo
        .coeff_vector_q(coeff_vector_q), //cv from ram
        .scalar(eff_s),
        .eval_degree(eval_degree), //N
        .eval_cv_ok(eval_cv_ok),
        .eval_count(eval_count),
        .eval_input_count(eval_input_count),
        .error(eval_error),
        .done_out_child_eval(done_out_child_eval),
        .eval_coeff_j(eval_coeff_j),
        .eval_coeff_rd_en(eval_coeff_rd_en), //read from ram
        .wr_result_fifo(wr_result_eval), //write to output fifo
        .wr_status_fifo(wr_status_eval),
        .result_out(eval_result), //outputs
        .status_out(eval_status)
    );
       
    always @(posedge clk or negedge rst)
    begin 
        if(!rst)
        begin
            state_module <= STATE_START;
            cv_valid <= 8'b00000000;
            A <= 0;
            N <= 0;
            b <= 0;
            error <= 0;
            next_mode_out <= MODE_SEVEN;
        end
        else
        begin 
            state_module <= next_state_module;
            if (state_module == STATE_MODE_ONE_WAIT && done_out_child_load) begin
                cv_degree[A] <= N;
                cv_valid[A] <= 1'b1;
            end
            if (state_module == STATE_MODE_FOUR_WAIT) begin
                cv_valid <= 8'b00000000;
                next_mode_out <= MODE_SEVEN;
                done_out_rst <= 1'b1;
            end
            if (state_module == STATE_MODE_SEVEN_WAIT) begin
                error <= 0;
                //parse mode
                next_mode_out <= control_in_fifo[15:12] <= 4'd6
                    ? control_in_fifo[14:12] : MODE_FOUR;
                //parse A
                if (control_in_fifo[11:8] < 4'b1000) begin
                    A <= control_in_fifo[10:8];
                end else begin
                    A <= 3'b000;
                    error <= 16'b0000000000000001;
                end
                //parse b, N, I, s
                if (control_in_fifo[14:12] == MODE_THREE) begin
                    b <= control_in_fifo[7:0];
                    if (control_in_fifo[7:0] >= 8'b00100000)
                        error <= 16'b0000000000000010;
                end else if (control_in_fifo[14:12] ==  MODE_ONE) begin
                    if (control_in_fifo[7:0] < 8'b00001011)
                        N <= control_in_fifo[3:0];
                    else begin
                        N <= 4'b0000;
                        error <= 16'b0000000000000011;
                    end
                end else if (control_in_fifo[14:12] == MODE_FIVE) begin
                    if (control_in_fifo[7:0] < 8'b00001011)
                        I <= control_in_fifo[3:0];
                    else begin
                        I <= 4'b0000;
                        error <= 16'b0000000000000100;
                    end
                end else if (control_in_fifo[14:12] == MODE_SIX) begin
                    s <= control_in_fifo[7:0];
                end
            end
        end
    end
    
    /* State evolution of FSM_2 */ 	
    always @(*)
    begin 
        case (state_module)
        STATE_START:
        begin
            if (start_in)
                if(next_mode_in == MODE_ONE)
                    next_state_module <= STATE_MODE_ONE_START;
                else if (next_mode_in == MODE_TWO)
                    next_state_module <= STATE_MODE_TWO_START;
                else if (next_mode_in == MODE_THREE)
                    next_state_module <= STATE_MODE_THREE_START;
				else if (next_mode_in == MODE_FOUR)
                    next_state_module <= STATE_MODE_FOUR_START;
				else if (next_mode_in == MODE_FIVE)
                    next_state_module <= STATE_MODE_FIVE_START;
                else if (next_mode_in == MODE_SIX)
                    next_state_module <= STATE_MODE_SIX_START;
                else if (next_mode_in == MODE_SEVEN)
                    next_state_module <= STATE_MODE_SEVEN_START;
                else
                    next_state_module <= STATE_START;    
            else
                next_state_module <= STATE_START;
        end

        /***********************************************************************
        CFDF firing mode: "mode one"
        -- Consumption rate is size of N from the data input FIFO.
        -- Production rate is 0 for the output FIFOs.
		This is the STP mode.
        ***********************************************************************/
        STATE_MODE_ONE_START:
        /* This is a hierarchical state --- the core computaitonal mode */
        begin 
            next_state_module <= STATE_MODE_ONE_WAIT;
        end

        STATE_MODE_ONE_WAIT:
        begin
            /* Continue after nested FSM completes */
            if (done_out_child_load)
            begin
                next_state_module <= STATE_END;
            end
            else 
            begin
                next_state_module <= STATE_MODE_ONE_WAIT;
            end
        end

        /***********************************************************************
        CFDF firing mode: "mode two"
        -- Consumption rate is 1 for the data input FIFO.
        -- Production rate is 1 for both output FIFOs.
        This is the EVP mode.
        ***********************************************************************/
        STATE_MODE_TWO_START:
        begin
            /* Configure and execute nested FSM */
            next_state_module <= STATE_MODE_TWO_WAIT;
        end
        STATE_MODE_TWO_WAIT:
        begin
            /* Continue after nested FSM completes */
            if (done_out_child_eval)
            begin
                next_state_module <= STATE_END;
            end
            else 
            begin
                next_state_module <= STATE_MODE_TWO_WAIT;
            end
        end

        /***********************************************************************
        CFDF firing mode: "mode three"
        -- Consume the encoded b inputs. Produce b pairs when b is valid,
        -- or one error pair when b is invalid.
        This is the EVB.
        ***********************************************************************/
        STATE_MODE_THREE_START:
        begin
            /* Configure and execute nested FSM */
            next_state_module <= STATE_MODE_THREE_WAIT;
        end
        STATE_MODE_THREE_WAIT:
        begin
            /* Continue after nested FSM completes */
            if (done_out_child_eval)
            begin
                next_state_module <= STATE_END;
            end
            else
            begin
                next_state_module <= STATE_MODE_THREE_WAIT;
            end
        end

		/***********************************************************************
        CFDF firing mode: "mode four"
        -- Consumption rate is 0 for each input FIFO.
        -- Production rate is 0 for the output FIFO.
        This is the RST mode.
        ***********************************************************************/
        STATE_MODE_FOUR_START:
        begin
            /* Configure and execute nested FSM */
            next_state_module <= STATE_MODE_FOUR_WAIT;
        end
        STATE_MODE_FOUR_WAIT:
        begin
            /* Continue after nested FSM completes */
            if (done_out_rst)
            begin
                next_state_module <= STATE_END;
            end
            else
            begin
                next_state_module <= STATE_MODE_FOUR_WAIT;
            end
        end

		/***********************************************************************
        CFDF firing mode: "mode five"
        -- Consumption rate is 1 for the data input FIFO.
        -- Production rate is 0 for the output FIFO.
        This is the FETCH mode.
        ***********************************************************************/
        STATE_MODE_FIVE_START:
        begin
            /* Configure and execute nested FSM */
            next_state_module <= STATE_MODE_FIVE_WAIT;
        end
        STATE_MODE_FIVE_WAIT:
        begin
            next_state_module <= STATE_END;
        end

        /***********************************************************************
        CFDF firing mode: "mode six"
        -- Consumption rate is 1 for the data FIFO.
        -- Production rate is 1 for both output FIFO.
        This is the FETCH mode.
        ***********************************************************************/
        STATE_MODE_SIX_START:
        begin
            /* Configure and execute nested FSM */
            next_state_module <= STATE_MODE_SIX_WAIT;
        end
        STATE_MODE_SIX_WAIT:
        begin
            /* Continue after the shared evaluator completes. */
            if (done_out_child_eval)
            begin
                next_state_module <= STATE_END;
            end
            else
            begin
                next_state_module <= STATE_MODE_SIX_WAIT;
            end
        end

        /***********************************************************************
        CFDF firing mode: "mode seven"
        -- Consumption rate is 1 for the control input FIFO.
        -- Production rate is 0 for the output FIFO.
        This is the FETCH mode.
        ***********************************************************************/
        STATE_MODE_SEVEN_START:
        begin
            /* Configure and execute nested FSM */
            next_state_module <= STATE_MODE_SEVEN_WAIT;
        end
        STATE_MODE_SEVEN_WAIT:
        begin
            /* Continue after fetch finishes */
            if (done_out_fetch)
            begin
                next_state_module <= STATE_END;
            end
            else
            begin
                next_state_module <= STATE_MODE_SEVEN_WAIT;
            end
        end

        STATE_END:
        /* This is a leaf-level state (no nested FSM) */
        begin 
            next_state_module <= STATE_START;
        end
        default:
        begin
            next_state_module <= STATE_START;
        end
        endcase
    end
	
	/*Output signal assignments*/
	always @(*)
    begin 
        case (state_module)
        STATE_START:
        begin
            wr_result_fifo <= 0;
			wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= r_out;
            status_out <= s_out;
        end

        //STP
        STATE_MODE_ONE_START:
        begin 
			wr_result_fifo <= 0;
			wr_status_fifo <= 0;
            start_in_child_load <= 1;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= r_out;
            status_out <= s_out;
        end

        STATE_MODE_ONE_WAIT:
        begin
            /* Continue after nested FSM completes */		
			wr_result_fifo <= 0;
            wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out <= 0; 
            done_out_rst <= 0;
            result_out <= r_out;
            status_out <= s_out;
        end

        //EVP
        STATE_MODE_TWO_START:
        begin
			wr_result_fifo <= 0;
            wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 1;
            rd_control_fifo <= 0;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= r_out;
            status_out <= s_out;
            /* Configure and execute nested FSM */
        end
        STATE_MODE_TWO_WAIT:
        begin
            /* Continue after nested FSM completes */
			wr_result_fifo <= wr_result_eval;
            wr_status_fifo <= wr_status_eval;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= eval_result;
            status_out <= eval_status;
         end

        //EVB
        STATE_MODE_THREE_START:
        begin
            wr_result_fifo <= 0;
            wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 1;
            rd_control_fifo <= 0;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= r_out;
            status_out <= s_out;
            /* Configure and execute nested FSM */
        end
        STATE_MODE_THREE_WAIT:
        begin
            /* Continue after nested FSM completes */
            wr_result_fifo <= wr_result_eval;
            wr_status_fifo <= wr_status_eval;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= eval_result;
            status_out <= eval_status;
         end

		//RST
        STATE_MODE_FOUR_START:
        begin
            wr_result_fifo <= 0;
            wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out_rst <= 0;
            done_out <= 0;
            result_out <= r_out;
            status_out <= s_out;
        end
        STATE_MODE_FOUR_WAIT:
        begin
            /* reset back to fetch state */
            wr_result_fifo <= 0;
            wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out_rst <= 0;
            done_out <= 0;
            result_out <= r_out;
            status_out <= s_out;
         end

		//CCV
        STATE_MODE_FIVE_START:
        begin
            wr_result_fifo <= 0;
            wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= r_out;
            status_out <= s_out;
            /* Consume the value to write to CV entry I. */
        end
        STATE_MODE_FIVE_WAIT: begin
            wr_result_fifo <= 0;
            wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= r_out;
            status_out <= s_out;
         end

        //SMU
        STATE_MODE_SIX_START:
        begin
			wr_result_fifo <= 0;
            wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 1;
            rd_control_fifo <= 0;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= r_out;
            status_out <= s_out;
            /* Configure and execute nested FSM */
        end
        STATE_MODE_SIX_WAIT:
        begin
            /* Continue after nested FSM completes */
			wr_result_fifo <= wr_result_eval;
            wr_status_fifo <= wr_status_eval;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= eval_result;
            status_out <= eval_status;
         end

        //FETCH
        STATE_MODE_SEVEN_START:
        begin
            wr_result_fifo <= 0;
            wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 1;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= r_out;
            status_out <= s_out;
            /* Configure and execute fetch */
        end
        STATE_MODE_SEVEN_WAIT: begin
            /* implements fetch logic */
            wr_result_fifo <= 0;
            wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= r_out;
            status_out <= s_out;
         end

        STATE_END: begin
        /* This is a leaf-level state (no nested FSM) */
			wr_result_fifo <= 0;
            wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out <= 1;
            done_out_rst <= 0;
            result_out <= r_out;
            status_out <= s_out;
        end
        default: begin 
			wr_result_fifo <= 0;
            wr_status_fifo <= 0;
            start_in_child_load <= 0;
            start_in_child_eval <= 0;
            rd_control_fifo <= 0;
            done_out <= 0;
            done_out_rst <= 0;
            result_out <= r_out;
            status_out <= s_out;
        end
        endcase
    end

    function integer log2;
    input [31 : 0] value;
	integer i;
    begin
		if(value==1) i=1;
		else begin
			i = value - 1;
			for (log2 = 0; i > 0; log2 = log2 + 1) begin
				i = i >> 1;
			end
		end
    end
    endfunction

 endmodule               
               
