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
* Name            : Inner product invoke firing state FSM level 2
* Description     : A level 2 FSM. This FSM helps to implement the firing state 
*                   of the invoke module for the inner product actor 
*
* FSM description : STATE_START - nested FSM start state
*
*                   STATE_MODE_ONE_START - nested FSM for mode 1 start state
*                   
*                   STATE_MODE_ONE_WAIT - execute CFDF mode 1 for the inner 
*                   product actor (read input vectors in to local actor 
*                   memory). This state has two sub-states associated with 
*                   executing a nested FSM.
*                                    
*                   STATE_MODE_TWO_START - nested FSM for mode 2 start state
*
*                   STATE_MODE_TWO_WAIT - execute CFDF mode 2 for the inner 
*                   product actor (computer the inner product from local 
*                   memory). This state has two sub-states associated with 
*                   executing a nested FSM.
*
*                   STATE_MODE_THREE - execute CFDF mode 3 for the inner
*                   product actor (write the inner product result to the
*                   the output FIFO.
*
*                   STATE_END - nested FSM end state.
*                              
* Input ports     : data_in_fifo1 - data from input fifo1
*                   data_in_fifo2 - data from input fifo2
*                   start_in - nested FSM start signal from parent FSM
*                   next_mode_in - selected actor mode
*
* Output ports    : rd_in_fifo1 - read enable signal for input fifo1
*                   rd_in_fifo2 - read enable signal for input fifo2
*                   next_mode_out - CFDF next mode output for actor firing
*                   done_out - nested FSM end signal to parent FSM
*                   wr_out_fifo1 - output fifo write enable signal
*                   data_out - output data for writing into output fifo
*
*  Parameters     : A. size -- the number of tokens (integers) in each
*                   input vector. So, if size = N, then this actor
*                   performs an N x N inner product.
*                   B. width -- the bit width for the integer data type
*                   used in the inner product operations

******************************************************************************/
`timescale 1ns/1ps

module pea_firing_state_FSM2
        #(parameter DATA_WIDTH = 16, RESULT_WIDTH = 32)(
        //input
		input clk,rst,
        input [DATA_WIDTH - 1 : 0] ctrl_in,
        input [DATA_WIDTH - 1 : 0] data_in, 
        output reg rd_ctrl_in,
		output rd_data_in,

        //output,
        output reg wr_result_out, 
		output reg wr_status_out,
		output reg [RESULT_WIDTH - 1 : 0] result_out,
		output reg [DATA_WIDTH - 1 : 0] status_out,

		input start_in,
		output reg done_out,
		
		input [2:0] next_mode_in,
		output reg [2:0] next_mode_out,
		output reg [3:0] N_out,
		output reg [7:0] b_out
	);
    localparam MODE_STP = 3'b000, MODE_EVP = 3'b001, MODE_EVB = 3'b010, MODE_RST = 3'b011, MODE_CCV = 3'b100, MODE_SMU = 3'b101, MODE_SETUP = 3'b110;
    localparam STATE_START = 4'b0000, STATE_SETUP_READ = 4'b0001,
               STATE_MODE_STP_START = 4'b0010, STATE_MODE_STP_WAIT = 4'b0011,
               STATE_MODE_EVP_START = 4'b0100, STATE_MODE_EVP_WAIT = 4'b0101,
               STATE_MODE_EVB_START = 4'b0110, STATE_MODE_EVB_WAIT = 4'b0111,
               STATE_MODE_RST_START = 4'b1000, STATE_MODE_RST_WAIT = 4'b1001,
               STATE_MODE_SMU_START = 4'b1010, STATE_MODE_SMU_WAIT = 4'b1011,
               STATE_WRITE_OUT = 4'b1100, STATE_END = 4'b1101,
               STATE_SETUP_DECODE = 4'b1110, STATE_DRAIN = 4'b1111;


	//what are the different statuses
    localparam STAT_SUCCESS = 16'd0, 
               STAT_ERR_A  = 16'd1,
               STAT_ERR_B  = 16'd2, 
               STAT_ERR_N  = 16'd3,
               STAT_ERR_OP = 16'd4,
               STAT_ERR_I  = 16'd5;
	//opcodes here
    localparam OP_STP = 4'b0000, OP_EVP = 4'b0001, OP_EVB = 4'b0010, OP_RST = 4'b0011, OP_CCV = 4'b0100, OP_SMU = 4'b0101;

    //state & instruc registers
    reg [3:0]  state_module, next_state_module;
	reg [3:0]  inst_opcode;
    reg [2:0]  inst_addr;
    reg [3:0]  inst_deg;
    reg [4:0]  inst_b;
    reg [4:0]  b_counter;
    reg [3:0]  inst_idx; //i
    reg signed [7:0]  inst_s; // s
    // data tokens an erroring instruction still has to pop off the data FIFO
    reg [7:0]  drain_count;

    //initalized in CV
    reg [7:0] cv_valid;
    //degree N of each CV, saved by its last STP (only read when cv_valid is set)
    reg [3:0] cv_degree [0:7];
    //error & output registers
    reg error_flag;
    reg [RESULT_WIDTH - 1 : 0] latched_result;
    reg [DATA_WIDTH - 1 : 0] latched_status;

    //FSM3 Handshakes
    reg start_in_child_stp;
    wire done_out_child_stp;
    reg start_in_child_eval;
    wire done_out_child_eval;
    wire [RESULT_WIDTH - 1 : 0] eval_result_wire; //latches into resut_reg

    wire rd_data_stp;
    wire rd_data_eval;
    reg  rd_data_drain;

	//coefficient storage
    wire [11 * DATA_WIDTH - 1 : 0] coeffs_q; //coefficient vector
    wire [DATA_WIDTH - 1 : 0] stp_ram_data;
    wire [3 : 0] stp_coeff_idx; // 0 to N
    wire stp_wr_en_ram;
    wire eval_rd_en_ram;

    single_port_ram #(
        .SIZE(8),
        .COEFFICIENTS(11),
        .WIDTH(DATA_WIDTH)
    ) COEFF_RAM (
        .data(stp_ram_data), //single coefficient 
        .addr(inst_addr),
        .coeff_idx(stp_coeff_idx),
        .rd_addr(inst_addr),
        .wr_en(stp_wr_en_ram),
        .re_en(eval_rd_en_ram),
        .clk(clk),
        .clr_en(stp_wr_en_ram && stp_coeff_idx == 4'd0 && next_mode_in != MODE_CCV), //only clear if not CCV
        .q(coeffs_q)
    );

    //FSM3
    stp_load_FSM_3 #(
        .WIDTH(DATA_WIDTH)
    ) STP_FSM3 (
        .clk(clk),
        .rst(rst),
        .start_in(start_in_child_stp),
        .deg_in(inst_deg),
        .data_in(data_in),
        .start_idx_in(next_mode_in == MODE_CCV ? inst_idx : 4'd0), //if in CCV, start at inst_idx, else start at 0
        .rd_data_out(rd_data_stp),
        .wr_en_ram(stp_wr_en_ram),
        .idx_counter(stp_coeff_idx),
        .ram_data_out(stp_ram_data),
        .done_out(done_out_child_stp)
    );

    //FSM3
    eval_FSM_3 #(
        .WIDTH(DATA_WIDTH),
        .RESULT_WIDTH(RESULT_WIDTH),
        .NUM_COEFFS(11)
    ) EVAL_FSM3 (
        .clk(clk),
        .rst(rst),
        .start_in(start_in_child_eval),
        .data_in(data_in),
        .coeffs_in(coeffs_q),
        .rd_data_out(rd_data_eval),
        .rd_en_ram(eval_rd_en_ram),
        .result_out(eval_result_wire),
        .done_out(done_out_child_eval)
    );

    //only one child FSM is active at a time
    assign rd_data_in = rd_data_stp | rd_data_eval | rd_data_drain;

	//Transition Logic
    always @(posedge clk or negedge rst) begin
        if (!rst) begin
            state_module <= STATE_START;
        end else begin
            state_module <= next_state_module;
        end
    end

    always @(*) begin 
        case (state_module)
            STATE_START: begin
                if (start_in) begin 
                    case (next_mode_in)
                        MODE_SETUP: next_state_module = STATE_SETUP_READ;
                        MODE_STP, MODE_CCV:
                            if (error_flag) next_state_module = (drain_count != 0) ? STATE_DRAIN : STATE_WRITE_OUT;
                            else next_state_module = STATE_MODE_STP_START;
                        MODE_EVP: 
                            if (error_flag) next_state_module = (drain_count != 0) ? STATE_DRAIN : STATE_WRITE_OUT;
                            else next_state_module = STATE_MODE_EVP_START;
                        MODE_EVB:
                            if (error_flag) next_state_module = (drain_count != 0) ? STATE_DRAIN : STATE_WRITE_OUT;
                            else next_state_module = STATE_MODE_EVB_START;
                        MODE_RST: next_state_module = STATE_MODE_RST_START;
                        MODE_SMU: 
                            if (error_flag) next_state_module = (drain_count != 0) ? STATE_DRAIN : STATE_WRITE_OUT;
                            else next_state_module = STATE_MODE_SMU_START;
                        default: next_state_module = STATE_START;
                    endcase
                end
                else begin
                    next_state_module = STATE_START;
                end
            end

            STATE_SETUP_READ: begin
                next_state_module = STATE_SETUP_DECODE;
            end

            STATE_SETUP_DECODE: begin
                next_state_module = STATE_END;
            end

            // discard the erroring instruction's data tokens, one per cycle
            // a failed CCV only drains x and produces no output (matches design 2)
            STATE_DRAIN: begin
                if (drain_count == 8'd1)
                    next_state_module = (next_mode_in == MODE_CCV) ? STATE_END : STATE_WRITE_OUT;
                else next_state_module = STATE_DRAIN;
            end

            STATE_MODE_STP_START: begin
                next_state_module = STATE_MODE_STP_WAIT;
            end

            STATE_MODE_STP_WAIT: begin
                //successful STP produces no result/status output
                if (done_out_child_stp) next_state_module = STATE_END;
                else next_state_module = STATE_MODE_STP_WAIT;
            end

            STATE_MODE_EVP_START: begin
                next_state_module = STATE_MODE_EVP_WAIT;
            end

            STATE_MODE_EVP_WAIT: begin
                if (done_out_child_eval) next_state_module = STATE_WRITE_OUT;
                else next_state_module = STATE_MODE_EVP_WAIT;
            end

            STATE_MODE_EVB_START: begin
                next_state_module = STATE_MODE_EVB_WAIT;
            end

            STATE_MODE_EVB_WAIT: begin
                if (done_out_child_eval) next_state_module = STATE_WRITE_OUT;
                else next_state_module = STATE_MODE_EVB_WAIT;
            end

            STATE_MODE_RST_START: begin
                next_state_module = STATE_MODE_RST_WAIT;
            end

            STATE_MODE_RST_WAIT: begin
                next_state_module = STATE_END;
            end

            STATE_MODE_SMU_START: begin
                next_state_module = STATE_MODE_SMU_WAIT;
            end

            STATE_MODE_SMU_WAIT: begin
                if (done_out_child_eval) next_state_module = STATE_WRITE_OUT;
                else next_state_module = STATE_MODE_SMU_WAIT;
            end

            //evb now single firing
            STATE_WRITE_OUT: begin
                if ((inst_opcode == OP_EVB) && (b_counter > 5'd1))
                    next_state_module = error_flag ? STATE_WRITE_OUT : STATE_MODE_EVB_START;
                else
                    next_state_module = STATE_END;
            end

            STATE_END: begin
                next_state_module = STATE_START;
            end

            default: begin
                next_state_module = STATE_START;
            end

        endcase 
    end 
	//Data In
	always @(posedge clk or negedge rst) begin
        if (!rst) begin //initialization
            cv_valid       <= 8'b00000000;
            next_mode_out  <= MODE_SETUP;
            N_out          <= 4'd0;
            b_out          <= 8'd0;
            inst_opcode    <= 4'd0;
            inst_addr      <= 3'd0;
            inst_deg       <= 4'd0;
            inst_b         <= 5'd0;
            b_counter      <= 5'd0;
            drain_count    <= 8'd0;
            error_flag     <= 1'b0;
            latched_result <= 32'sd0;
            latched_status <= STAT_SUCCESS;
            inst_idx       <= 4'd0;
            inst_s         <= 8'd0;
        end
        else begin
            case (state_module)
                STATE_START: begin
                    //nothing
                end
                //ctrl_in now holds the word popped in STATE_SETUP_READ
                STATE_SETUP_DECODE: begin
                    inst_opcode <= ctrl_in[15:12];
                    inst_addr <= ctrl_in[10:8];
                    inst_deg <= ctrl_in[3:0];
                    N_out <= ctrl_in[3:0];
                    b_out <= ctrl_in[7:0];
                    inst_b <= ctrl_in[4:0];
                    b_counter <= ctrl_in[4:0];
                    drain_count    <= 8'd0;
                    error_flag     <= 1'b0;
                    latched_result <= 32'sd0;
                    latched_status <= STAT_SUCCESS;
                    inst_idx <= ctrl_in[3:0]; //i
                    inst_s <= ctrl_in[7:0]; // s

                    case (ctrl_in[15:12]) //finding opcode
                        OP_STP: begin
                            next_mode_out <= MODE_STP;
                            // Error with N
                            if (ctrl_in[7:0] > 8'd10) begin
                                error_flag     <= 1'b1;
                                drain_count    <= ctrl_in[7:0] + 8'd1; // N+1 coeffs
                                latched_status <= STAT_ERR_N;
                                latched_result <= 32'sd0;
                            end
                            else if (ctrl_in[11]) begin
                                error_flag     <= 1'b1;
                                drain_count    <= ctrl_in[7:0] + 8'd1;
                                latched_status <= STAT_ERR_A;
                                latched_result <= 32'sd0;
                            end
                        end

                        OP_EVP: begin
                            next_mode_out <= MODE_EVP;
                            // Error with A
                            if (!cv_valid[ctrl_in[10:8]] || ctrl_in[11]) begin
                                error_flag     <= 1'b1;
                                drain_count    <= 8'd1; // the x value
                                latched_status <= STAT_ERR_A;
                                latched_result <= 32'sd0;
                            end
                        end

                        OP_EVB: begin
                            next_mode_out <= MODE_EVB;
                            // Error with b
                            if (ctrl_in[7:0] > 8'd31) begin
                                error_flag     <= 1'b1;
                                b_counter      <= 5'd1;           // one error output
                                drain_count    <= ctrl_in[7:0];   // all b x values
                                latched_status <= STAT_ERR_B;
                                latched_result <= 32'sd0;
                            end
                            else if (ctrl_in[4:0] == 5'd0) begin
                                next_mode_out <= MODE_SETUP; // b = 0: no evaluations to run
                            end
                            // Error with A: drain all b x values, then emit b error outputs
                            else if (!cv_valid[ctrl_in[10:8]]|| ctrl_in[11]) begin
                                error_flag     <= 1'b1;
                                drain_count    <= ctrl_in[7:0];
                                latched_status <= STAT_ERR_A;
                                latched_result <= 32'sd0;
                            end
                        end

                        OP_RST: begin
                            next_mode_out <= MODE_RST;
                        end

                        OP_CCV: begin
                            next_mode_out <= MODE_CCV;
                            // Error with A
                            if (!cv_valid[ctrl_in[10:8]]|| ctrl_in[11]) begin
                                error_flag     <= 1'b1;
                                drain_count    <= 8'd1; // the x value
                                latched_status <= STAT_ERR_A;
                                latched_result <= 32'sd0;                                
                            end 
                            else if (ctrl_in[7:0] > 8'd10) begin
                                error_flag <= 1'b1;
                                drain_count <= 1;
                                latched_status <= STAT_ERR_I;
                                latched_result <= 32'sd0;
                            end
                            //ignore i above CVs N
                            else if (ctrl_in[3:0] > cv_degree[ctrl_in[10:8]]) begin
                                error_flag  <= 1'b1;
                                drain_count <= 8'd1;
                            end
                        end

                        OP_SMU: begin
                            next_mode_out <= MODE_SMU;
                            // Error with A
                            if (!cv_valid[ctrl_in[10:8]]|| ctrl_in[11]) begin
                                error_flag     <= 1'b1;
                                drain_count    <= 8'd1; // one x per error output
                                latched_status <= STAT_ERR_A;
                                latched_result <= 32'sd0;
                            end
                        end

                        default: begin
                            error_flag     <= 1'b1;
                            latched_status <= STAT_ERR_OP;
                            latched_result <= 32'sd0;
                            next_mode_out  <= MODE_EVP; // Emit 1 error output pair
                        end
                    endcase
                end
                STATE_DRAIN: begin
                    drain_count <= drain_count - 8'd1;
                    //failed CCV skips STATE_WRITE_OUT, so return to SETUP here
                    if ((drain_count == 8'd1) && (next_mode_in == MODE_CCV))
                        next_mode_out <= MODE_SETUP;
                end
                //wait for coeffs to write
                STATE_MODE_STP_WAIT: begin
                    if (done_out_child_stp) begin
                        cv_valid[inst_addr] <= 1'b1;
                        //CCV also runs through this state; only STP sets the degree
                        if (next_mode_in == MODE_STP)
                            cv_degree[inst_addr] <= inst_deg;
                        latched_result      <= 32'sd0;
                        latched_status      <= STAT_SUCCESS;
                        //skips STATE_WRITE_OUT, so return to SETUP here
                        next_mode_out       <= MODE_SETUP;
                    end
                end
                //wait for computations
                STATE_MODE_EVP_WAIT, STATE_MODE_EVB_WAIT: begin
                    if (done_out_child_eval) begin
                        latched_result <= eval_result_wire;
                        latched_status <= STAT_SUCCESS;
                    end
                end
                //wait for scalar computation
                STATE_MODE_SMU_WAIT: begin
                    if (done_out_child_eval) begin
                        latched_result <= $signed(eval_result_wire) * $signed(inst_s);
                        latched_status <= STAT_SUCCESS;
                    end
                end

                //reset
                STATE_MODE_RST_WAIT: begin
                    cv_valid      <= 8'b00000000;
                    next_mode_out <= MODE_SETUP;
                end
                //write output
                STATE_WRITE_OUT: begin
                    if ((inst_opcode == OP_EVB) && (b_counter > 5'd1))
                        b_counter <= b_counter - 1'b1; // more x values in this EVB firing
                    else
                        next_mode_out <= MODE_SETUP;
                end

                default: begin
                    //nothing
                end
            endcase
        end
    end
	//Result Output
    always @(*) begin
        rd_ctrl_in          = 1'b0;
        wr_result_out       = 1'b0;
        wr_status_out       = 1'b0;
        result_out          = latched_result;
        status_out          = latched_status;
        done_out            = 1'b0;
        start_in_child_stp  = 1'b0;
        start_in_child_eval = 1'b0;
        rd_data_drain       = 1'b0;

        case (state_module)
            STATE_START: begin
                //nothing
            end
            STATE_SETUP_READ: begin
                //pop ctrl instruc; it appears on ctrl_in next cycle
                rd_ctrl_in = 1'b1;
            end
            STATE_SETUP_DECODE: begin
                //decode happens in the sequential block
            end
            STATE_DRAIN: begin
                rd_data_drain = 1'b1;
            end
            STATE_MODE_STP_START: begin
                start_in_child_stp = 1'b1;
            end
            STATE_MODE_STP_WAIT: begin
                //wait for child to finish
            end
            STATE_MODE_EVP_START, STATE_MODE_EVB_START, STATE_MODE_SMU_START: begin
                start_in_child_eval = 1'b1;
            end
            STATE_MODE_EVP_WAIT, STATE_MODE_EVB_WAIT, STATE_MODE_SMU_WAIT: begin
                //wait for child to finish
            end
            STATE_MODE_RST_START, STATE_MODE_RST_WAIT: begin
                //no read/writes for rst
            end
            STATE_WRITE_OUT: begin
                //push result and status to output fifo
                wr_result_out = 1'b1;
                wr_status_out = 1'b1;
            end
            STATE_END: begin
                done_out = 1'b1;
            end
            default: begin
                //nothing
            end
        endcase
    end

function integer log2;
        input [31 : 0] value;
        integer i;
        begin
            if (value == 1)
                log2 = 1;
            else begin
                i = value - 1;
                for (log2 = 0; i > 0; log2 = log2 + 1) begin
                    i = i >> 1;
                end
            end
        end
    endfunction

endmodule
