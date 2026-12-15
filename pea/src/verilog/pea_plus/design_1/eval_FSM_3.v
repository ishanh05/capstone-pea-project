`timescale 1ns/1ps

module eval_FSM_3 #(
    parameter WIDTH = 16,
    parameter RESULT_WIDTH = 32,
    parameter NUM_COEFFS = 11
)
(
    input clk, rst,
    input start_in,
    input signed [WIDTH - 1 : 0] data_in,
    input [NUM_COEFFS * WIDTH - 1 : 0] coeffs_in,

    output reg rd_data_out,
    output reg rd_en_ram,
    output reg signed [RESULT_WIDTH - 1 : 0] result_out,
    output reg done_out
);

    // STATE_READ pops x from the data FIFO; because the FIFO's data_out is
    // registered, x is only valid on data_in in the following STATE_LATCH.
    localparam STATE_IDLE = 3'b000, STATE_READ = 3'b001, STATE_STAGE_1 = 3'b010,
    STATE_STAGE_2 = 3'b011, STATE_STAGE_3 = 3'b100, STATE_STAGE_4 = 3'b101,
    STATE_LATCH = 3'b110, STATE_DONE = 3'b111;

    reg [2:0] state, next_state;

    //unpack coefficient vector from RAM
    wire signed [WIDTH - 1 : 0] c_ext [0 : NUM_COEFFS - 1];
    assign c_ext[0]  = coeffs_in[WIDTH * 1  - 1 : WIDTH * 0];
    assign c_ext[1]  = coeffs_in[WIDTH * 2  - 1 : WIDTH * 1];
    assign c_ext[2]  = coeffs_in[WIDTH * 3  - 1 : WIDTH * 2];
    assign c_ext[3]  = coeffs_in[WIDTH * 4  - 1 : WIDTH * 3];
    assign c_ext[4]  = coeffs_in[WIDTH * 5  - 1 : WIDTH * 4];
    assign c_ext[5]  = coeffs_in[WIDTH * 6  - 1 : WIDTH * 5];
    assign c_ext[6]  = coeffs_in[WIDTH * 7  - 1 : WIDTH * 6];
    assign c_ext[7]  = coeffs_in[WIDTH * 8  - 1 : WIDTH * 7];
    assign c_ext[8]  = coeffs_in[WIDTH * 9  - 1 : WIDTH * 8];
    assign c_ext[9]  = coeffs_in[WIDTH * 10 - 1 : WIDTH * 9];
    assign c_ext[10] = coeffs_in[WIDTH * 11 - 1 : WIDTH * 10];

    //prepare stages
    reg signed [WIDTH - 1 : 0]        x1;
    reg signed [RESULT_WIDTH - 1 : 0] x2, x4, x8;
    reg signed [RESULT_WIDTH - 1 : 0] p0, p1, p2, p3, p4;
    reg signed [RESULT_WIDTH - 1 : 0] h0, h1, h2;
    reg signed [RESULT_WIDTH - 1 : 0] f0;

    always @(posedge clk or negedge rst) begin
        if (!rst)
            state <= STATE_IDLE;
        else
            state <= next_state;
    end

    always @(*) begin
        case (state) 
            STATE_IDLE: begin
                if (start_in)
                    next_state = STATE_READ;
                else
                    next_state = STATE_IDLE;
            end
            STATE_READ: begin
                next_state = STATE_LATCH;
            end
            STATE_LATCH: begin
                next_state = STATE_STAGE_1;
            end
            STATE_STAGE_1: begin
                next_state = STATE_STAGE_2;
            end
            STATE_STAGE_2: begin
                next_state = STATE_STAGE_3;
            end
            STATE_STAGE_3: begin
                next_state = STATE_STAGE_4;
            end
            STATE_STAGE_4: begin
                next_state = STATE_DONE;
            end
            STATE_DONE: begin
                next_state = STATE_IDLE;
            end
            default: begin
                next_state = STATE_IDLE;
            end
        endcase
    end

    //estrins 
    always @(posedge clk or negedge rst) begin
        if (!rst) begin
            x1 <= 0; x2 <= 0; x4 <= 0; x8 <= 0;
            p0 <= 0; p1 <= 0; p2 <= 0; p3 <= 0; p4 <= 0;
            h0 <= 0; h1 <= 0; h2 <= 0;
            f0 <= 0;
            result_out <= 0;
        end
        else begin 
            case (state)
                STATE_LATCH: begin
                    x1 <= data_in; //x popped in STATE_READ is valid now
                end

                STATE_STAGE_1: begin
                    x2 <= x1 * x1;
                    p0 <= c_ext[0] + (c_ext[1] * x1);
                    p1 <= c_ext[2] + (c_ext[3] * x1);
                    p2 <= c_ext[4] + (c_ext[5] * x1);
                    p3 <= c_ext[6] + (c_ext[7] * x1);
                    p4 <= c_ext[8] + (c_ext[9] * x1);
                end

                STATE_STAGE_2: begin
                    x4 <= x2 * x2;
                    h0 <= p0 + (p1 * x2);
                    h1 <= p2 + (p3 * x2);
                    h2 <= p4 + (c_ext[10] * x2);
                end

                STATE_STAGE_3: begin
                    x8 <= x4 * x4;
                    f0 <= h0 + (h1 * x4);
                end

                STATE_STAGE_4: begin
                    result_out <= f0 + (h2 * x8);
                end

                default: begin
                    
                end
            endcase
        end
    end

    //rd flags
    always @(*) begin
        rd_data_out = 1'b0;
        rd_en_ram = 1'b0;
        done_out = 1'b0;
        case (state)
            STATE_READ: begin 
                rd_data_out = 1'b1;
                rd_en_ram = 1'b1;
            end
            STATE_LATCH, STATE_STAGE_1, STATE_STAGE_2: begin
                rd_en_ram = 1'b1;
            end
            STATE_STAGE_3, STATE_STAGE_4: begin
                //nothing
            end
            STATE_DONE: begin
                done_out = 1'b1;
            end
            default: begin
                
            end
        endcase
    end

endmodule
