`timescale 1ns/1ps

module stp_load_FSM_3 #( parameter WIDTH = 16 )
(
    input clk, rst,
    input start_in,
    input [3 : 0] deg_in,
    input [WIDTH - 1 : 0] data_in,
    input [3 : 0] start_idx_in,

    output reg rd_data_out,
    output reg wr_en_ram,
    output reg [3 : 0] idx_counter,
    output [WIDTH - 1 : 0] ram_data_out,
    output reg done_out
);

    // Each coefficient takes two states because the data FIFO's data_out is
    // registered: STATE_READ pops it, STATE_WRITE stores it one cycle later.
    localparam STATE_IDLE = 2'b00, STATE_READ = 2'b01, STATE_DONE = 2'b10, STATE_WRITE = 2'b11;
    reg [1 : 0] state, next_state;

    assign ram_data_out = data_in;

    always @(posedge clk or negedge rst) begin
        if (!rst)
            state <= STATE_IDLE;
        else
            state <= next_state;
    end

    always @(*) begin
        case (state)
            STATE_IDLE: begin
                if (start_in) begin
                    next_state = STATE_READ;
                end else begin
                    next_state = STATE_IDLE;
                end
            end

            STATE_READ: begin
                next_state = STATE_WRITE;
            end

            STATE_WRITE: begin
                if (idx_counter == deg_in) begin
                    next_state = STATE_DONE;
                end else begin
                    next_state = STATE_READ;
                end
            end

            STATE_DONE: begin
                next_state = STATE_IDLE;
            end

            default: begin
                next_state = STATE_IDLE;
            end
        endcase
    end

    //counter
    always @(posedge clk or negedge rst) begin
        if (!rst) begin
            idx_counter <= 4'b0000;
        end
        else begin 
            case (state)
                STATE_IDLE: begin
                    idx_counter <= start_idx_in; 
                end

                STATE_READ: begin
                    //hold index while the coefficient is fetched
                end

                STATE_WRITE: begin
                    //advance to the next coefficient after storing this one
                    if (idx_counter < deg_in)
                        idx_counter <= idx_counter + 1'b1;
                end

                STATE_DONE: begin
                    idx_counter <= 4'b0000;
                end

                default: begin
                    idx_counter <= 4'b0000;
                end
            endcase
        end
    end

    always @(*) begin
        rd_data_out = 1'b0;
        wr_en_ram   = 1'b0;
        done_out    = 1'b0;
        case (state)
            STATE_IDLE: begin
                rd_data_out = 1'b0;
                wr_en_ram   = 1'b0;
                done_out    = 1'b0;
            end

            STATE_READ: begin
                rd_data_out = 1'b1;   //pop coefficient; valid on data_in next cycle
                wr_en_ram   = 1'b0;
                done_out    = 1'b0;
            end

            STATE_WRITE: begin
                rd_data_out = 1'b0;
                wr_en_ram   = 1'b1;   //data_in now holds the popped coefficient
                done_out    = 1'b0;
            end

            STATE_DONE: begin
                rd_data_out = 1'b0;
                wr_en_ram   = 1'b0;
                done_out    = 1'b1;
            end
        endcase
    end

endmodule