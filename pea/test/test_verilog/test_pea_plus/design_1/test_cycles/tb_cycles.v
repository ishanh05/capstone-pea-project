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

/*******************************************************************************
Cycle-count testbench for PEA design_1 (pea_invoke_top_module_FSM_1).

Same scheduler as test_basic/tb_pea.v, plus a passive monitor ("Cycle
counter" below) that reports how many clock cycles each instruction's
firings take. Results go to cycles.txt and stdout; out.txt is unchanged.

1. Reads assembler_output.txt (one hex word per line, produced by the
   assembler from commands.txt) and splits it into the control FIFO
   (instruction words) and the data FIFO (coefficients / x values).
2. Acts as the scheduler: whenever pea_enable says the current mode can
   fire, pulse invoke and wait for firing_complete. Per the LIDE-V invoke
   interface, the testbench owns the mode: it starts in SETUP, drives it to
   both pea_enable and the PEA's next_mode_in, and after each firing takes
   the PEA's next_mode_out as the mode for the next firing.
3. Stops once the control FIFO is empty and the PEA is back in SETUP mode.
4. Every result/status pair the PEA writes is logged to out.txt as
   "result: <r> status: <s>", which dxtest compares to correct-output.txt.

Diagnostics (firing trace, stalls, leftover tokens) go to stdout only, so
they show up in the simulator transcript without affecting out.txt.
*******************************************************************************/

`timescale 1ns/1ps

module tb_cycles;
    parameter DATA_WIDTH        = 16;
    parameter RESULT_WIDTH      = 32;
    parameter INPUT_FIFO_DEPTH  = 64;
    parameter OUTPUT_FIFO_DEPTH = 64;

    // Max clock cycles to wait for enable, or for one firing to complete.
    parameter STALL_LIMIT = 2000;

    localparam MODE_STP   = 3'b000;
    localparam MODE_EVP   = 3'b001;
    localparam MODE_EVB   = 3'b010;
    localparam MODE_RST   = 3'b011;
    localparam MODE_CCV   = 3'b100;
    localparam MODE_SMU   = 3'b101;
    localparam MODE_SETUP = 3'b110;

    localparam IN_W  = log2(INPUT_FIFO_DEPTH + 1);   // FIFO count width (0..depth)
    localparam OUT_W = log2(OUTPUT_FIFO_DEPTH + 1);  // FIFO count width (0..depth)

    reg clk;
    reg rst;
    reg invoke;

    // testbench -> FIFO write ports
    reg                      ctrl_wr_en;
    reg  [DATA_WIDTH - 1:0]  ctrl_wr_data;
    reg                      data_wr_en;
    reg  [DATA_WIDTH - 1:0]  data_wr_data;

    // FIFO <-> PEA
    wire [DATA_WIDTH - 1:0]   ctrl_fifo_out, data_fifo_out;
    wire [IN_W - 1:0]         ctrl_pop, data_pop, ctrl_free, data_free;
    wire                      rd_ctrl_fifo, rd_data_fifo;
    wire [RESULT_WIDTH - 1:0] res_out;
    wire [DATA_WIDTH - 1:0]   stat_out;
    wire                      wr_res_fifo, wr_stat_fifo;
    wire [OUT_W - 1:0]        res_pop, stat_pop, res_free, stat_free;
    wire [RESULT_WIDTH - 1:0] res_fifo_out;
    wire [DATA_WIDTH - 1:0]   stat_fifo_out;

    wire       firing_complete;
    reg  [2:0] current_mode;      // mode chosen by the scheduler (this testbench)
    wire [2:0] next_mode_out;     // mode the PEA requests for its next firing
    wire [3:0] param_n;
    wire [7:0] param_b;
    wire       enable;

    // testbench bookkeeping
    reg [DATA_WIDTH - 1:0] word;
    integer program_fd, out_fd, scan_status;
    integer operand_count, i;
    integer n_instr, n_data, n_firings, n_outputs, wait_cycles;

    //--------------------------------------------------------------------------
    // FIFOs
    //--------------------------------------------------------------------------
    fifo #(.buffer_size(INPUT_FIFO_DEPTH), .width(DATA_WIDTH)) ctrl_fifo (
        .clk(clk), .rst(rst),
        .wr_en(ctrl_wr_en), .rd_en(rd_ctrl_fifo),
        .data_in(ctrl_wr_data),
        .population(ctrl_pop), .free_space(ctrl_free),
        .data_out(ctrl_fifo_out)
    );

    fifo #(.buffer_size(INPUT_FIFO_DEPTH), .width(DATA_WIDTH)) data_fifo (
        .clk(clk), .rst(rst),
        .wr_en(data_wr_en), .rd_en(rd_data_fifo),
        .data_in(data_wr_data),
        .population(data_pop), .free_space(data_free),
        .data_out(data_fifo_out)
    );

    // Output FIFOs are never drained; they exist so pea_enable sees real
    // free-space values. Results are logged directly from the write ports.
    fifo #(.buffer_size(OUTPUT_FIFO_DEPTH), .width(RESULT_WIDTH)) result_fifo (
        .clk(clk), .rst(rst),
        .wr_en(wr_res_fifo), .rd_en(1'b0),
        .data_in(res_out),
        .population(res_pop), .free_space(res_free),
        .data_out(res_fifo_out)
    );

    fifo #(.buffer_size(OUTPUT_FIFO_DEPTH), .width(DATA_WIDTH)) status_fifo (
        .clk(clk), .rst(rst),
        .wr_en(wr_stat_fifo), .rd_en(1'b0),
        .data_in(stat_out),
        .population(stat_pop), .free_space(stat_free),
        .data_out(stat_fifo_out)
    );

    //--------------------------------------------------------------------------
    // Design under test
    //--------------------------------------------------------------------------
    pea_enable #(
        .BUFFER_SIZE_IN(INPUT_FIFO_DEPTH),
        .BUFFER_SIZE_OUT(OUTPUT_FIFO_DEPTH)
    ) enable_module (
        .rst(rst),
        .pop_ctrl_fifo(ctrl_pop),
        .pop_data_fifo(data_pop),
        .free_space_result_fifo(res_free),
        .free_space_status_fifo(stat_free),
        .mode(current_mode),
        .stp_n(param_n),
        .evb_b(param_b),
        .enable(enable)
    );

    pea_invoke_top_module_FSM_1 #(
        .DATA_WIDTH(DATA_WIDTH),
        .RESULT_WIDTH(RESULT_WIDTH),
        .BUFFER_SIZE_IN(INPUT_FIFO_DEPTH),
        .BUFFER_SIZE_OUT(OUTPUT_FIFO_DEPTH)
    ) pea (
        .clk(clk), .rst(rst),
        .invoke(invoke),
        .firing_complete(firing_complete),
        .ctrl_in(ctrl_fifo_out),
        .rd_ctrl_fifo(rd_ctrl_fifo),
        .data_in(data_fifo_out),
        .rd_data_fifo(rd_data_fifo),
        .res_out(res_out),
        .wr_res_fifo(wr_res_fifo),
        .stat_out(stat_out),
        .wr_stat_fifo(wr_stat_fifo),
        .next_mode_in(current_mode),
        .next_mode_out(next_mode_out),
        .param_n_out(param_n),
        .param_b_out(param_b)
    );

    //--------------------------------------------------------------------------
    // Cycle counter
    //
    // Passive monitor: for every firing, counts the clock cycles from the
    // rising edge where invoke is sampled high to the rising edge where
    // firing_complete is sampled high. That is the PEA's own latency; time the
    // testbench spends waiting on the enable function between firings is
    // not counted.
    //
    // Each instruction starts with a SETUP firing that decodes the
    // instruction word, followed by one or more mode firings (an EVB may fire
    // once per x value). The cycles of all firings that belong to one
    // instruction are added up and reported on one line, both on stdout and
    // in cycles.txt.
    //--------------------------------------------------------------------------
    reg  [DATA_WIDTH - 1:0] instr_log [0:INPUT_FIFO_DEPTH - 1];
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
        cur_mode    = MODE_SETUP;
        evp_n = 0; evp_total = 0;
        evb_n = 0; evb_total = 0; evb_x = 0;
        for (k = 0; k < 16; k = k + 1)
            poly_deg[k] = -1;
        cycles_fd = $fopen("cycles.txt") | 1;
        $fdisplay(cycles_fd, "PEA+ design_1 cycle counts (invoke -> firing_complete, per instruction)");
        $fdisplay(cycles_fd, "instr  A   N   b  firings | decode + fire = total | fire cycles per x");
    end

    always @(posedge clk) begin
        if (rst === 1'b1) begin
            if (in_firing) begin
                cyc = cyc + 1;
                if (firing_complete === 1'b1) begin
                    in_firing = 0;
                    record_firing(fire_mode, cyc);
                end
            end else if (invoke === 1'b1) begin
                in_firing = 1;
                cyc       = 0;
                fire_mode = current_mode;
            end
        end
    end

    task record_firing(input [2:0] mode, input integer c);
        begin
            if (mode == MODE_SETUP) begin
                flush_instr;
                n_decoded   = n_decoded + 1;
                cur_decode  = c;
                cur_fire    = 0;
                cur_firings = 0;
                cur_mode    = MODE_SETUP;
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
                w = instr_log[n_decoded - 1];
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
                    MODE_CCV: begin
                        // b column shows i (coefficient index)
                        $fdisplay(cycles_fd, "CCV   %2d  %2d  %2d  %4d    | %4d + %4d = %4d  |",
                                  a, poly_deg[a], b, cur_firings,
                                  cur_decode, cur_fire, cur_decode + cur_fire);
                    end
                    MODE_SMU: begin
                        // b column shows s (signed scalar)
                        $fdisplay(cycles_fd, "SMU   %2d  %2d %3d  %4d    | %4d + %4d = %4d  | %0.1f",
                                  a, poly_deg[a], $signed(w[7:0]), cur_firings,
                                  cur_decode, cur_fire, cur_decode + cur_fire,
                                  cur_fire * 1.0);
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

    //--------------------------------------------------------------------------
    // Clock
    //--------------------------------------------------------------------------
    initial begin
        clk = 0;
        forever #1 clk = ~clk;
    end

    //--------------------------------------------------------------------------
    // Output logger: every result/status write goes to out.txt
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (rst === 1'b1 && (wr_res_fifo === 1'b1 || wr_stat_fifo === 1'b1)) begin
            if (wr_res_fifo !== wr_stat_fifo)
                $display("WARNING t=%0t: wr_res_fifo=%b but wr_stat_fifo=%b",
                         $time, wr_res_fifo, wr_stat_fifo);
            $fdisplay(out_fd, "result: %0d status: %0d",
                      $signed(res_out), $signed(stat_out));
            $display("  t=%0t output -> result: %0d status: %0d",
                     $time, $signed(res_out), $signed(stat_out));
            n_outputs = n_outputs + 1;
        end
    end

    //--------------------------------------------------------------------------
    // Main stimulus
    //--------------------------------------------------------------------------
    initial begin
        rst          = 0;
        invoke       = 0;
        current_mode = MODE_SETUP;
        ctrl_wr_en   = 0;
        ctrl_wr_data = 0;
        data_wr_en   = 0;
        data_wr_data = 0;
        n_instr      = 0;
        n_data       = 0;
        n_firings    = 0;
        n_outputs    = 0;

        out_fd = $fopen("out.txt", "w");
        if (out_fd == 0) begin
            $display("ERROR: could not open out.txt");
            $finish;
        end

        program_fd = $fopen("assembler_output.txt", "r");
        if (program_fd == 0) begin
            $display("ERROR: could not open assembler_output.txt");
            $finish;
        end

        repeat (2) @(negedge clk);
        rst = 1;
        @(negedge clk);

        //---------------- load FIFOs from assembler output ----------------
        scan_status = $fscanf(program_fd, "%h\n", word);
        while (scan_status == 1) begin
            push_ctrl(word);

            case (word[15:12])
                4'h0:    operand_count = word[3:0] + 1;  // STP: N+1 coeffs
                4'h1:    operand_count = 1;              // EVP: x
                4'h2:    operand_count = word[7:0];      // EVB: b x-values (8-bit field, b > 31 is an error)
                4'h3:    operand_count = 0;              // RST
                4'h4:    operand_count = 1;              // CCV: x
                4'h5:    operand_count = 1;              // SMU: x
                default: begin
                    $display("ERROR: unknown opcode %h in assembler_output.txt",
                             word[15:12]);
                    $finish;
                end
            endcase

            for (i = 0; i < operand_count; i = i + 1) begin
                scan_status = $fscanf(program_fd, "%h\n", word);
                if (scan_status != 1) begin
                    $display("ERROR: assembler_output.txt ended mid-instruction");
                    $finish;
                end
                push_data(word);
            end

            scan_status = $fscanf(program_fd, "%h\n", word);
        end
        $fclose(program_fd);

        if (n_instr == 0) begin
            $display("ERROR: no instructions in assembler_output.txt");
            $finish;
        end
        @(negedge clk);
        if (ctrl_pop != n_instr || data_pop != n_data) begin
            $display("ERROR: FIFO load mismatch (ctrl %0d/%0d, data %0d/%0d)",
                     ctrl_pop, n_instr, data_pop, n_data);
            $finish;
        end
        $display("Loaded %0d instructions and %0d data tokens", n_instr, n_data);

        //---------------- run the actor until the program is consumed -------
        while (!(ctrl_pop == 0 && current_mode == MODE_SETUP)) begin
            // wait for the enable function to allow this mode to fire
            wait_cycles = 0;
            while (enable !== 1'b1) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > STALL_LIMIT) begin
                    $display("ERROR: stalled waiting for enable (mode=%s N=%0d ctrl_pop=%0d data_pop=%0d)",
                             mode_name(current_mode), param_n, ctrl_pop, data_pop);
                    finish_test;
                end
            end

            $display("t=%0t firing %0d: mode=%s N=%0d ctrl_pop=%0d data_pop=%0d",
                     $time, n_firings, mode_name(current_mode), param_n,
                     ctrl_pop, data_pop);

            invoke = 1;
            @(negedge clk);
            invoke = 0;

            wait_cycles = 0;
            while (firing_complete !== 1'b1) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > STALL_LIMIT) begin
                    $display("ERROR: firing %0d never completed (mode=%s)",
                             n_firings, mode_name(current_mode));
                    finish_test;
                end
            end
            current_mode = next_mode_out;   // scheduler adopts the requested mode
            @(negedge clk);
            n_firings = n_firings + 1;
        end

        finish_test;
    end

    //--------------------------------------------------------------------------
    // Global timeout
    //--------------------------------------------------------------------------
    initial begin
        #2000000;
        $display("ERROR: testbench timed out");
        finish_test;
    end

    //--------------------------------------------------------------------------
    // Helpers
    //--------------------------------------------------------------------------
    task push_ctrl(input [DATA_WIDTH - 1:0] w);
        begin
            if (n_instr >= INPUT_FIFO_DEPTH - 1) begin
                $display("ERROR: program has too many instructions for the control FIFO");
                $finish;
            end
            instr_log[n_instr] = w;
            ctrl_wr_data = w;
            ctrl_wr_en   = 1;
            @(negedge clk);
            ctrl_wr_en   = 0;
            n_instr      = n_instr + 1;
        end
    endtask

    task push_data(input [DATA_WIDTH - 1:0] w);
        begin
            if (n_data >= INPUT_FIFO_DEPTH - 1) begin
                $display("ERROR: program has too many data tokens for the data FIFO");
                $finish;
            end
            data_wr_data = w;
            data_wr_en   = 1;
            @(negedge clk);
            data_wr_en   = 0;
            n_data       = n_data + 1;
        end
    endtask

    task finish_test;
        begin
            $display("Done: %0d firings, %0d outputs", n_firings, n_outputs);
            if (data_pop != 0)
                $display("WARNING: %0d data tokens left unconsumed in the data FIFO",
                         data_pop);
            cycle_summary;
            $fclose(out_fd);
            $finish;
        end
    endtask

    function [8*5:1] mode_name(input [2:0] m);
        case (m)
            MODE_STP:   mode_name = "STP";
            MODE_EVP:   mode_name = "EVP";
            MODE_EVB:   mode_name = "EVB";
            MODE_RST:   mode_name = "RST";
            MODE_CCV:   mode_name = "CCV";
            MODE_SMU:   mode_name = "SMU";
            MODE_SETUP: mode_name = "SETUP";
            default:    mode_name = "???";
        endcase
    endfunction

    function integer log2;
        input [31:0] value;
        integer k;
        begin
            if (value <= 1)
                log2 = 1;
            else begin
                k = value - 1;
                for (log2 = 0; k > 0; log2 = log2 + 1)
                    k = k >> 1;
            end
        end
    endfunction

endmodule
