`timescale 1ns / 1ps

module pea_enable 
	#(parameter BUFFER_SIZE_IN = 64, parameter BUFFER_SIZE_OUT = 64)(
	input rst,
	//fifo and free space
	input [log2(BUFFER_SIZE_IN + 1)  - 1 : 0] pop_ctrl_fifo,
    input [log2(BUFFER_SIZE_IN + 1)  - 1 : 0] pop_data_fifo,
    input [log2(BUFFER_SIZE_OUT + 1) - 1 : 0] free_space_result_fifo,
    input [log2(BUFFER_SIZE_OUT + 1) - 1 : 0] free_space_status_fifo,

	input [2:0] mode, //7 modes in FSM2
	input [3:0] stp_n,//n needs to be 0-10
	input [7:0] evb_b, //b for EVB: all b x values are consumed in one firing
	output reg enable	
);
 	//modes
	localparam MODE_STP = 3'b000;
	localparam MODE_EVP = 3'b001;
	localparam MODE_EVB = 3'b010;
	localparam MODE_RST = 3'b011;
    localparam MODE_CCV = 3'b100;
    localparam MODE_SMU = 3'b101;
    localparam MODE_SETUP = 3'b110;


	wire [7:0] evb_out_count = (evb_b > 8'd31) ? 8'd1 : evb_b;

	always @(*) begin
		case (mode)
			
			MODE_STP: begin
				if ((pop_data_fifo >= (stp_n + 1'b1)) && (free_space_result_fifo >= 1) && (free_space_status_fifo >= 1))
					enable = 1'b1;
				else 
					enable = 1'b0;
			end

			MODE_EVP: begin
				if ((pop_data_fifo >= 1) && (free_space_result_fifo >= 1) && (free_space_status_fifo >= 1))
					enable = 1'b1;
				else 
					enable = 1'b0;
			end

			MODE_EVB: begin
                // b > 31 is an error
                if ((pop_data_fifo >= evb_b) && (free_space_result_fifo >= evb_out_count) && (free_space_status_fifo >= evb_out_count))
                    enable = 1'b1;
                else
                    enable = 1'b0;
            end

			MODE_RST: begin
                enable = 1'b1;
            end

            MODE_CCV: begin
                // CCV never writes output (success or error), so only x is needed
                if (pop_data_fifo >= 1)
                    enable = 1'b1;
                else
                    enable = 1'b0;
            end
            
            MODE_SMU: begin
                if ((pop_data_fifo >= 1) && (free_space_result_fifo >= 1) && (free_space_status_fifo >= 1))
                    enable = 1'b1;
                else
                    enable = 1'b0;
            end

			MODE_SETUP: begin
                if (pop_ctrl_fifo >= 1)
                    enable = 1'b1;
                else
                    enable = 1'b0;
            end

            default: begin
                enable = 1'b0;
            end
        endcase
    end

	// Log2 function for sizing ports to match FIFO pop/space widths
    function integer log2;
        input [31:0] value;
        integer i;
        begin
            if (value <= 1)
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

