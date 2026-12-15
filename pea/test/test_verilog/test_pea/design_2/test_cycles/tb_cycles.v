/*******************************************************************************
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

/* Cycle-count testbench for PEA design_2: same scheduler as
   test_basic/tb_basic.v, plus a passive monitor ("Cycle counter" below) that
   reports how many clock cycles each instruction's firings take. Results go
   to cycles.txt and stdout; out.txt is unchanged. */

`timescale 1ns/1ps

module tb_cycles;
    parameter IDX = 8;
    parameter DEGREE = 10;
    parameter DATA_WIDTH = 16;
    parameter RESULT_WIDTH = 32;
    parameter INPUT_FIFO_DEPTH = 64;
    parameter OUTPUT_FIFO_DEPTH = 64;

    localparam MODE_STP = 3'b000;
    localparam MODE_EVP = 3'b001;
    localparam MODE_EVB = 3'b010;
    localparam MODE_RST = 3'b011;
    localparam MODE_FETCH = 3'b100;

    reg clk;
    reg rst;
    reg invoke;
    reg [2:0] next_mode_in;


    //enable-pea module connection
    reg [3:0] enable_N;
    reg [4:0] enable_b;

    wire enable;

    //pea-fifos module connections
    reg control_fifo_wr_en;
    reg [DATA_WIDTH - 1:0] control_fifo_data_in;
    reg data_fifo_wr_en;
    reg [DATA_WIDTH - 1:0] data_fifo_data_in;
    reg result_fifo_rd_en;
    reg status_fifo_rd_en;

    wire [DATA_WIDTH - 1:0] control_fifo_data_out;
    wire [DATA_WIDTH - 1:0] data_fifo_data_out;
    wire [log2(INPUT_FIFO_DEPTH + 1) - 1:0] control_fifo_population;
    wire [log2(INPUT_FIFO_DEPTH + 1) - 1:0] data_fifo_population;
    wire [log2(INPUT_FIFO_DEPTH + 1) - 1:0] control_fifo_free_space;
    wire [log2(INPUT_FIFO_DEPTH + 1) - 1:0] data_fifo_free_space;

    wire [RESULT_WIDTH - 1:0] result_fifo_data_in;
    wire [DATA_WIDTH - 1:0] status_fifo_data_in;
    wire [RESULT_WIDTH - 1:0] result_fifo_data_out;
    wire [DATA_WIDTH - 1:0] status_fifo_data_out;
    wire [log2(OUTPUT_FIFO_DEPTH + 1) - 1:0] result_fifo_population;
    wire [log2(OUTPUT_FIFO_DEPTH + 1) - 1:0] status_fifo_population;
    wire [log2(OUTPUT_FIFO_DEPTH + 1) - 1:0] result_fifo_free_space;
    wire [log2(OUTPUT_FIFO_DEPTH + 1) - 1:0] status_fifo_free_space;

    wire rd_data_fifo;
    wire rd_control_fifo;
    wire wr_result_fifo;
    wire wr_status_fifo;
    wire [2:0] next_mode_out;
    wire [RESULT_WIDTH - 1:0] result_out;
    wire [DATA_WIDTH - 1:0] status_out;
    wire FC;

    //tb variables
    reg [DATA_WIDTH - 1:0] instruction_mem [0:INPUT_FIFO_DEPTH - 1];
    reg [DATA_WIDTH - 1:0] file_word;
    integer program_fd;
    integer output_fd;
    integer scan_status;
    integer operand_count;
    integer operand_index;
    integer instruction_count;
    integer instruction_index;
    integer data_token_count;
    integer expected_output_count;
    integer output_index;

    //instantiate fifos
    fifo #(
        .buffer_size(INPUT_FIFO_DEPTH),
        .width(DATA_WIDTH)
    ) control_fifo (
        .clk(clk),
        .rst(rst),
        .wr_en(control_fifo_wr_en),
        .rd_en(rd_control_fifo),
        .data_in(control_fifo_data_in),
        .population(control_fifo_population),
        .free_space(control_fifo_free_space),
        .data_out(control_fifo_data_out)
    );

    fifo #(
        .buffer_size(INPUT_FIFO_DEPTH),
        .width(DATA_WIDTH)
    ) data_fifo (
        .clk(clk),
        .rst(rst),
        .wr_en(data_fifo_wr_en),
        .rd_en(rd_data_fifo),
        .data_in(data_fifo_data_in),
        .population(data_fifo_population),
        .free_space(data_fifo_free_space),
        .data_out(data_fifo_data_out)
    );

    fifo #(
        .buffer_size(OUTPUT_FIFO_DEPTH),
        .width(RESULT_WIDTH)
    ) result_fifo (
        .clk(clk),
        .rst(rst),
        .wr_en(wr_result_fifo),
        .rd_en(result_fifo_rd_en),
        .data_in(result_fifo_data_in),
        .population(result_fifo_population),
        .free_space(result_fifo_free_space),
        .data_out(result_fifo_data_out)
    );

    fifo #(
        .buffer_size(OUTPUT_FIFO_DEPTH),
        .width(DATA_WIDTH)
    ) status_fifo (
        .clk(clk),
        .rst(rst),
        .wr_en(wr_status_fifo),
        .rd_en(status_fifo_rd_en),
        .data_in(status_fifo_data_in),
        .population(status_fifo_population),
        .free_space(status_fifo_free_space),
        .data_out(status_fifo_data_out)
    );

    //instantiate enable and pea modules
    pea_enable #(
        .buffer_size(INPUT_FIFO_DEPTH),
        .buffer_size_out(OUTPUT_FIFO_DEPTH)
    ) enable_module (
        .pop_control_fifo(control_fifo_population),
        .pop_data_fifo(data_fifo_population),
        .free_space_result_fifo(result_fifo_free_space),
        .free_space_status_fifo(status_fifo_free_space),
        .mode(next_mode_in),
        .N(enable_N),
        .b(enable_b),
        .enable(enable)
    );

    pea_invoke_top_module_1 #(
        .idx(IDX),
        .degree(DEGREE),
        .width(DATA_WIDTH),
        .result_width(RESULT_WIDTH)
    ) pea (
        .clk(clk),
        .rst(rst),
        .data_in_fifo(data_fifo_data_out),
        .control_in_fifo(control_fifo_data_out),
        .invoke(invoke),
        .next_mode_in(next_mode_in),
        .rd_data_fifo(rd_data_fifo),
        .rd_control_fifo(rd_control_fifo),
        .next_mode_out(next_mode_out),
        .FC(FC),
        .wr_result_fifo(wr_result_fifo),
        .wr_status_fifo(wr_status_fifo),
        .result_out(result_fifo_data_in),
        .status_out(status_fifo_data_in)
    );

    //--------------------------------------------------------------------------
    // Cycle counter
    //
    // Passive monitor: for every firing, counts the clock cycles from the
    // rising edge where invoke is sampled high to the rising edge where
    // FC is sampled high. That is the PEA's own latency; time the
    // testbench spends waiting on the enable function between firings is
    // not counted.
    //
    // Each instruction starts with a FETCH firing that decodes the
    // instruction word, followed by one or more mode firings (an EVB may fire
    // once per x value). The cycles of all firings that belong to one
    // instruction are added up and reported on one line, both on stdout and
    // in cycles.txt.
    //--------------------------------------------------------------------------
    integer poly_deg [0:15];          // N loaded at each address (-1 = none)
    integer cycles_fd;                // cycles.txt + stdout (multichannel)
    integer cyc, in_firing, n_decoded, k;
    integer cur_decode, cur_fire, cur_firings;
    reg [2:0] cur_mode, fire_mode;
    integer evp_n, evp_total, evb_n, evb_total, evb_x;

    initial begin
        in_firing   = 0;
        n_decoded   = 0;
        cur_decode  = 0;
        cur_fire    = 0;
        cur_firings = 0;
        cur_mode    = MODE_FETCH;
        evp_n = 0; evp_total = 0;
        evb_n = 0; evb_total = 0; evb_x = 0;
        for (k = 0; k < 16; k = k + 1)
            poly_deg[k] = -1;
        cycles_fd = $fopen("cycles.txt") | 1;
        $fdisplay(cycles_fd, "PEA design_2 cycle counts (invoke -> FC, per instruction)");
        $fdisplay(cycles_fd, "instr  A   N   b  firings | decode + fire = total | fire cycles per x");
    end

    always @(posedge clk) begin
        if (rst === 1'b1) begin
            if (in_firing) begin
                cyc = cyc + 1;
                if (FC === 1'b1) begin
                    in_firing = 0;
                    record_firing(fire_mode, cyc);
                end
            end else if (invoke === 1'b1) begin
                in_firing = 1;
                cyc       = 0;
                fire_mode = next_mode_in;
            end
        end
    end

    task record_firing(input [2:0] mode, input integer c);
        begin
            if (mode == MODE_FETCH) begin
                flush_instr;
                n_decoded   = n_decoded + 1;
                cur_decode  = c;
                cur_fire    = 0;
                cur_firings = 0;
                cur_mode    = MODE_FETCH;
            end else begin
                cur_mode    = mode;
                cur_fire    = cur_fire + c;
                cur_firings = cur_firings + 1;
            end
        end
    endtask

    // Report the instruction whose firings have just finished.
    task flush_instr;
        reg [15:0] w;
        integer a, b;
        begin
            if (n_decoded > 0) begin
                w = instruction_mem[n_decoded - 1];
                a = w[11:8];
                b = w[7:0];
                case (cur_mode)
                    MODE_STP: begin
                        poly_deg[a] = w[3:0];
                        $fdisplay(cycles_fd, "STP   %2d  %2d   -  %4d    | %4d + %4d = %4d  |",
                                  a, poly_deg[a], cur_firings,
                                  cur_decode, cur_fire, cur_decode + cur_fire);
                    end
                    MODE_EVP: begin
                        evp_n     = evp_n + 1;
                        evp_total = evp_total + cur_fire;
                        $fdisplay(cycles_fd, "EVP   %2d  %2d   1  %4d    | %4d + %4d = %4d  | %0.1f",
                                  a, poly_deg[a], cur_firings,
                                  cur_decode, cur_fire, cur_decode + cur_fire,
                                  cur_fire * 1.0);
                    end
                    MODE_EVB: begin
                        evb_n     = evb_n + 1;
                        evb_total = evb_total + cur_fire;
                        evb_x     = evb_x + b;
                        $fdisplay(cycles_fd, "EVB   %2d  %2d  %2d  %4d    | %4d + %4d = %4d  | %0.1f",
                                  a, poly_deg[a], b, cur_firings,
                                  cur_decode, cur_fire, cur_decode + cur_fire,
                                  (b > 0) ? cur_fire * 1.0 / b : 0.0);
                    end
                    MODE_RST: begin
                        for (k = 0; k < 16; k = k + 1)
                            poly_deg[k] = -1;
                        $fdisplay(cycles_fd, "RST    -   -   -  %4d    | %4d + %4d = %4d  |",
                                  cur_firings, cur_decode, cur_fire, cur_decode + cur_fire);
                    end
                    default:
                        $fdisplay(cycles_fd, "%h  decoded in %0d cycles, no mode firing",
                                  w, cur_decode);
                endcase
            end
        end
    endtask

    task cycle_summary;
        begin
            flush_instr;
            if (in_firing)
                $fdisplay(cycles_fd, "WARNING: a firing was still in progress (%0d cycles so far)", cyc);
            if (evp_n > 0)
                $fdisplay(cycles_fd, "EVP: %0d instructions, %0d fire cycles total, %0.1f avg per EVP",
                          evp_n, evp_total, evp_total * 1.0 / evp_n);
            if (evb_n > 0)
                $fdisplay(cycles_fd, "EVB: %0d instructions, %0d x values, %0d fire cycles total, %0.1f avg per x",
                          evb_n, evb_x, evb_total, evb_total * 1.0 / evb_x);
            $fclose(cycles_fd & ~1);
        end
    endtask

    initial begin
        clk = 0;
        forever #1 clk = ~clk;
    end

    initial begin
        rst = 0;
        invoke = 0;
        next_mode_in = MODE_FETCH;
        control_fifo_wr_en = 0;
        control_fifo_data_in = 0;
        data_fifo_wr_en = 0;
        data_fifo_data_in = 0;
        result_fifo_rd_en = 0;
        status_fifo_rd_en = 0;
        enable_N = 0;
        enable_b = 0;
        instruction_count = 0;
        data_token_count = 0;

        repeat (2) @(negedge clk);
        rst = 1;
        @(negedge clk);
		
        program_fd = $fopen("assembler_output.txt", "r");
        if (program_fd == 0) begin
            $fdisplay(1, "couldnt open assembler_output.txt");
            $finish;
        end

        output_fd = $fopen("out.txt", "w");
        if (output_fd == 0) begin
            $fdisplay(1, "couldnt open out.txt");
            $finish;
        end

        scan_status = $fscanf(program_fd, "%h", file_word);
        while (scan_status == 1) begin
            if (instruction_count >= INPUT_FIFO_DEPTH) begin
                $fdisplay(1, "program has more instructions than the control fifo can hold");
                $finish;
            end

            //load insturction from assembler output file to control fifo
            instruction_mem[instruction_count] = file_word;
            instruction_count = instruction_count + 1;
            @(negedge clk);
            control_fifo_data_in = file_word; //instruction
            control_fifo_wr_en = 1; //enable
            @(negedge clk);
            control_fifo_wr_en = 0;

            case (file_word[15:12])
                4'h0: operand_count = file_word[3:0] + 1;
                4'h1: operand_count = 1;
                4'h2: operand_count = file_word[4:0];
                4'h3: operand_count = 0;
                default: begin
                    $fdisplay(1, "unknown instruction opcode %h",
                              file_word[15:12]);
                    $finish;
                end
            endcase

            for (operand_index = 0; operand_index < operand_count;
                 operand_index = operand_index + 1) begin
                scan_status = $fscanf(program_fd, "%h", file_word);
                if (scan_status != 1) begin
                    $fdisplay(1, "assembler output ended before instruction operands");
                    $finish;
                end
                if (data_token_count >= INPUT_FIFO_DEPTH) begin
                    $fdisplay(1, "program has more operands than the data fifo can hold");
                    $finish;
                end
                //load data into data fifo from assembler ouput, track data added
                data_token_count = data_token_count + 1;
                @(negedge clk);
                data_fifo_data_in = file_word; //data
                data_fifo_wr_en = 1; //enable
                @(negedge clk);
                data_fifo_wr_en = 0;
            end

            scan_status = $fscanf(program_fd, "%h", file_word);
        end

        //check fifos were loaded correctly
        if (scan_status == 0) begin
            $fdisplay(1, "wrong token in assembler_output.txt");
            $finish;
        end
        if (instruction_count == 0)begin
            $fdisplay(1, "assembler_output.txt contains no instructions"); 
            $finish;
        end

        $fclose(program_fd);
        if (control_fifo_population != instruction_count) begin
            $fdisplay(1, "error loading into control fifo");
            $finish;
        end
        if (data_fifo_population != data_token_count) begin
            $fdisplay(1, "operands missed loading into the data fifo");
            $finish;
        end

        for (instruction_index = 0; instruction_index < instruction_count;
             instruction_index = instruction_index + 1) begin
            //send N and b to pea enable to check if there are enough tokens
            enable_N = instruction_mem[instruction_index][3:0];
            enable_b = instruction_mem[instruction_index][4:0];

            //start pea in fetch mode
            next_mode_in = MODE_FETCH;
            while (enable !== 1'b1) begin
                @(negedge clk);
            end
			@(negedge clk);
            //invoke the pea fsm1 once enable module verifies tokens
            invoke = 1;
            @(negedge clk);
            invoke = 0;
            wait (FC === 1'b1);
            @(negedge FC);

            //connect mode out to mode in, pea will determine the next mode in fetch. 
            //once instruction is done pea goes back to fetch mode
            next_mode_in = next_mode_out;
            if (next_mode_in !== instruction_mem[instruction_index][14:12]) begin
                $fdisplay(1, "FETCH decoded an unexpected mode for instruction %0d",
                       instruction_index);
                $finish;
            end

            case (next_mode_in)
                MODE_EVP: expected_output_count = 1;
                MODE_EVB: expected_output_count = enable_b;
                default: expected_output_count = 0;
            endcase

            while (enable !== 1'b1) begin
				@(negedge clk);
            end
			@(negedge clk);
            invoke = 1;
            @(negedge clk);
            invoke = 0;
            wait (FC === 1'b1);
            @(negedge FC);

            if (result_fifo_population != expected_output_count ||
                status_fifo_population != expected_output_count) begin
                $fdisplay(1, "unexpected result/status FIFO population");
                $finish;
            end
			
            for (output_index = 0; output_index < expected_output_count;
                 output_index = output_index + 1) begin
                @(negedge clk);
                result_fifo_rd_en = 1; //enable pea write to fifo
                status_fifo_rd_en = 1;
                @(negedge clk);
                result_fifo_rd_en = 0;
                status_fifo_rd_en = 0;
                $fdisplay(output_fd, "result: %0d status: %0d", $signed(result_fifo_data_out),
                        $signed(status_fifo_data_out)); //print to output file
            end
        end

        cycle_summary;
        $fclose(output_fd);
        $display("PEA test completed; outputs written to out.txt");
        $finish;
    end

    initial begin
        #1000000;
        $fdisplay(1, "PEA testbench timed out");
        cycle_summary;
        $fclose(output_fd);
        $finish;
    end

    function integer log2;
        input [31:0] value;
        integer i;
        begin
            if (value <= 1) begin
                log2 = 1;
            end else begin
                i = value - 1;
                for (log2 = 0; i > 0; log2 = log2 + 1) begin
                    i = i >> 1;
                end
            end
        end
    endfunction

endmodule
