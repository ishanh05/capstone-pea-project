`timescale 1ns/1ps

module pea_invoke_top_module_FSM_1 #(
    parameter DATA_WIDTH = 16,
    parameter RESULT_WIDTH = 32,
    parameter BUFFER_SIZE_IN = 64,
    parameter BUFFER_SIZE_OUT = 64
)(
    input clk,rst,
    input invoke,
    output reg firing_complete,

    //input
    input  [DATA_WIDTH - 1 : 0] ctrl_in,
    output rd_ctrl_fifo,
    input  [DATA_WIDTH - 1 : 0] data_in,
    output rd_data_fifo,

    //output
    output [RESULT_WIDTH - 1 : 0] res_out,
    output wr_res_fifo,
    output [DATA_WIDTH - 1 : 0] stat_out,
    output wr_stat_fifo,
    
    input  [2:0] next_mode_in,
    output [2:0] next_mode_out,

    output [3:0] param_n_out,
    output [7:0] param_b_out
);

    localparam STATE_IDLE = 2'b00, STATE_FIRING_START = 2'b01, 
               STATE_FIRING_WAIT = 2'b10;
    
      
    reg [1 : 0] state_module, next_state_module;
    reg start_fsm2;
    wire done_fsm2;

    pea_firing_state_FSM2 #(
        .DATA_WIDTH(DATA_WIDTH),
        .RESULT_WIDTH(RESULT_WIDTH)
    ) fsm2_inst (
        .clk(clk),
        .rst(rst),
        .ctrl_in(ctrl_in),
        .data_in(data_in),
        .rd_ctrl_in(rd_ctrl_fifo),
        .rd_data_in(rd_data_fifo),
        .wr_result_out(wr_res_fifo),
        .wr_status_out(wr_stat_fifo),
        .result_out(res_out),
        .status_out(stat_out),
        .start_in(start_fsm2),
        .done_out(done_fsm2),
        .next_mode_in(next_mode_in),
        .next_mode_out(next_mode_out),
        .N_out(param_n_out),
        .b_out(param_b_out)
    );
	
	always @(posedge clk or negedge rst)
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
	always @(*) begin
        case (state_module)
            STATE_IDLE: begin
                if (invoke)
                    next_state_module = STATE_FIRING_START;
                else
                    next_state_module = STATE_IDLE;
            end
            STATE_FIRING_START: begin
				next_state_module = STATE_FIRING_WAIT;
			end
            STATE_FIRING_WAIT: begin 
				if (done_fsm2)
					next_state_module = STATE_IDLE;
				else 
					next_state_module = STATE_FIRING_WAIT;
			end
            default: 
				next_state_module = STATE_IDLE;
        endcase
    end

    always @(*) begin
        case (state_module)
            STATE_IDLE: begin
                start_fsm2      = 1'b0;
                firing_complete = 1'b0;
            end
            STATE_FIRING_START: begin
                start_fsm2      = 1'b1;
                firing_complete = 1'b0;
            end
            STATE_FIRING_WAIT: begin
                start_fsm2      = 1'b0;
                firing_complete = done_fsm2;
            end
            default: begin
                start_fsm2      = 1'b0;
                firing_complete = 1'b0;
            end
        endcase
    end	

endmodule
