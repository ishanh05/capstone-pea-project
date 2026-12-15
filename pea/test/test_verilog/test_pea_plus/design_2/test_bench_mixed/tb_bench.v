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
Benchmark testbench for design_2 (pea[_plus]_invoke_top_module_1), PEA and PEA+.

Generated from test/test_verilog/benchmarks/tb/ -- edit it there and rerun
gen_benchmarks.py, not the copy in a test directory.

Runs a whole workload program and measures how long the actor takes to
complete it. Every design_1 and design_2 benchmark testbench uses the same
scheduler loop and the same measurement, so the numbers can be compared
across designs:

  Scheduler: all FIFOs are loaded before the first firing (so the actor never
  waits on input), then: wait for enable -> pulse invoke for one cycle ->
  wait for firing complete (FC) -> adopt next mode -> repeat. Design_2 needs
  the scheduler to give its enable function N and b, and to return to FETCH
  after every mode firing; both happen with no extra cycles. Output FIFOs are deep
  enough that they never fill, so enable never blocks on output space.

  busy cycles: sum over all firings of (posedge where invoke is sampled high
               -> posedge where FC is sampled high).
  end-to-end:  posedge of the first invoke -> posedge of the last FC. This adds the scheduler gaps between
               firings, so a design that needs more firings for the same
               work pays for them here.

bench.txt holds three lines: start time (first invoke), end time (last
firing complete) and the testbench clock period; summarize_benchmarks.py
computes cycles = (end - start) / clock from them. The full report
(firings, busy cycles by mode, ...) is printed to stdout / the transcript.
Every result/status pair is logged to out.txt for dxtest to compare with
correct-output.txt, so a benchmark only counts if its answers are right.
*******************************************************************************/

`timescale 1ns/1ps

module tb_bench;
    parameter DATA_WIDTH        = 16;
    parameter RESULT_WIDTH      = 32;
    parameter INPUT_FIFO_DEPTH  = 1024;
    parameter OUTPUT_FIFO_DEPTH = 1024;
    parameter PLUS              = 1;     // 1 = PEA+ (adds CCV/SMU modes)
    parameter IDX               = 8;
    parameter DEGREE            = 10;
    parameter STALL_LIMIT       = 2000;  // cycles to wait for enable / one firing
    parameter CLK_PERIOD        = 2;     // testbench clock period, ns

    localparam MODE_STP   = 3'b000;
    localparam MODE_EVP   = 3'b001;
    localparam MODE_EVB   = 3'b010;
    localparam MODE_RST   = 3'b011;
    localparam MODE_CCV   = 3'b100;      // PEA+ only
    localparam MODE_SMU   = 3'b101;      // PEA+ only
    localparam MODE_SETUP = PLUS ? 3'b110 : 3'b100;   // FETCH

    localparam IN_W  = log2(INPUT_FIFO_DEPTH + 1);
    localparam OUT_W = log2(OUTPUT_FIFO_DEPTH + 1);

    reg clk;
    reg rst;
    reg invoke;

    reg                      ctrl_wr_en;
    reg  [DATA_WIDTH - 1:0]  ctrl_wr_data;
    reg                      data_wr_en;
    reg  [DATA_WIDTH - 1:0]  data_wr_data;

    wire [DATA_WIDTH - 1:0]   ctrl_fifo_out, data_fifo_out;
    wire [IN_W - 1:0]         ctrl_pop, data_pop, ctrl_free, data_free;
    wire                      rd_ctrl_fifo, rd_data_fifo;
    wire [RESULT_WIDTH - 1:0] res_out;
    wire [DATA_WIDTH - 1:0]   stat_out;
    wire                      wr_res_fifo, wr_stat_fifo;
    wire [OUT_W - 1:0]        res_pop, stat_pop, res_free, stat_free;
    wire [RESULT_WIDTH - 1:0] res_fifo_out;
    wire [DATA_WIDTH - 1:0]   stat_fifo_out;

    wire       firing_complete;      // FC
    reg  [2:0] current_mode;
    wire [2:0] next_mode_out;
    wire       enable;
    reg  [3:0] enable_N;             // N / b of the instruction being run,
    reg  [7:0] enable_b;             // for design_2's enable function

    reg  [DATA_WIDTH - 1:0] instr_mem [0:INPUT_FIFO_DEPTH - 1];
    integer n_fetched;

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
    pea_plus_enable #(
        .buffer_size(INPUT_FIFO_DEPTH),
        .buffer_size_out(OUTPUT_FIFO_DEPTH)
    ) enable_module (
        .pop_control_fifo(ctrl_pop),
        .pop_data_fifo(data_pop),
        .free_space_result_fifo(res_free),
        .free_space_status_fifo(stat_free),
        .mode(current_mode),
        .N(enable_N),
        .b(enable_b),
        .enable(enable)
    );

    pea_plus_invoke_top_module_1 #(
        .idx(IDX),
        .degree(DEGREE),
        .width(DATA_WIDTH),
        .result_width(RESULT_WIDTH)
    ) pea (
        .clk(clk),
        .rst(rst),
        .data_in_fifo(data_fifo_out),
        .control_in_fifo(ctrl_fifo_out),
        .invoke(invoke),
        .next_mode_in(current_mode),
        .rd_data_fifo(rd_data_fifo),
        .rd_control_fifo(rd_ctrl_fifo),
        .next_mode_out(next_mode_out),
        .FC(firing_complete),
        .wr_result_fifo(wr_res_fifo),
        .wr_status_fifo(wr_stat_fifo),
        .result_out(res_out),
        .status_out(stat_out)
    );

    //--------------------------------------------------------------------------
    // Measurement (passive monitor)
    //--------------------------------------------------------------------------
    integer now;                       // posedge counter since reset release
    integer in_firing, fire_start, first_invoke, last_fc;
    realtime t_first_invoke, t_last_fc;  // simulated time (ns) of those edges
    integer busy_total;
    integer busy_mode  [0:7];          // busy cycles per mode
    integer fires_mode [0:7];          // firings per mode
    reg [2:0] fire_mode;
    integer k;

    initial begin
        now = 0; in_firing = 0; first_invoke = -1; last_fc = -1;
        busy_total = 0;
        for (k = 0; k < 8; k = k + 1) begin
            busy_mode[k]  = 0;
            fires_mode[k] = 0;
        end
    end

    always @(posedge clk) begin
        if (rst === 1'b1) begin
            if (in_firing) begin
                if (firing_complete === 1'b1) begin
                    in_firing  = 0;
                    last_fc    = now;
                    t_last_fc  = $realtime;
                    busy_total = busy_total + (now - fire_start);
                    busy_mode[fire_mode]  = busy_mode[fire_mode] + (now - fire_start);
                    fires_mode[fire_mode] = fires_mode[fire_mode] + 1;
                end
            end else if (invoke === 1'b1) begin
                in_firing  = 1;
                fire_start = now;
                fire_mode  = current_mode;
                if (first_invoke < 0) begin
                    first_invoke   = now;
                    t_first_invoke = $realtime;
                end
            end
            now = now + 1;
        end
    end

    task report;
        integer fd, total;
        begin
            total = last_fc - first_invoke;
            // bench.txt: start time, end time and clock period only
            fd = $fopen("bench.txt");
            $fdisplay(fd, "start time       %0.0f ns   (first invoke)", t_first_invoke);
            $fdisplay(fd, "end time         %0.0f ns   (last FC)", t_last_fc);
            $fdisplay(fd, "testbench clock  %0d ns", CLK_PERIOD);
            $fclose(fd);
            // full report: stdout only (simulation transcript)
            fd = 1;
            if (PLUS) $fdisplay(fd, "PEA+ design_2 benchmark");
            else      $fdisplay(fd, "PEA design_2 benchmark");
            $fdisplay(fd, "instructions        %0d", n_instr);
            $fdisplay(fd, "data tokens         %0d", n_data);
            $fdisplay(fd, "firings             %0d", n_firings);
            $fdisplay(fd, "outputs             %0d", n_outputs);
            $fdisplay(fd, "busy cycles         %0d  (sum of invoke -> firing_complete)", busy_total);
            $fdisplay(fd, "end-to-end cycles   %0d  (first invoke -> last firing_complete)", total);
            $fdisplay(fd, "simulated time      first invoke at %0.0f ns, last FC at %0.0f ns",
                      t_first_invoke, t_last_fc);
            $fdisplay(fd, "elapsed sim time    %0.0f ns = %0d cycles x %0d ns testbench clock",
                      t_last_fc - t_first_invoke, total, CLK_PERIOD);
            if (n_outputs > 0)
                $fdisplay(fd, "cycles per output   %0.2f", total * 1.0 / n_outputs);
            $fdisplay(fd, "busy cycles by mode (firings):");
            $fdisplay(fd, "  decode %0d (%0d)", busy_mode[MODE_SETUP], fires_mode[MODE_SETUP]);  // FETCH
            $fdisplay(fd, "  STP    %0d (%0d)", busy_mode[MODE_STP], fires_mode[MODE_STP]);
            $fdisplay(fd, "  EVP    %0d (%0d)", busy_mode[MODE_EVP], fires_mode[MODE_EVP]);
            $fdisplay(fd, "  EVB    %0d (%0d)", busy_mode[MODE_EVB], fires_mode[MODE_EVB]);
            $fdisplay(fd, "  RST    %0d (%0d)", busy_mode[MODE_RST], fires_mode[MODE_RST]);
            if (PLUS) begin
                $fdisplay(fd, "  CCV    %0d (%0d)", busy_mode[MODE_CCV], fires_mode[MODE_CCV]);
                $fdisplay(fd, "  SMU    %0d (%0d)", busy_mode[MODE_SMU], fires_mode[MODE_SMU]);
            end
            if (in_firing)
                $fdisplay(fd, "WARNING: a firing was still in progress");
        end
    endtask

    //--------------------------------------------------------------------------
    // Clock
    //--------------------------------------------------------------------------
    initial begin
        clk = 0;
        forever #(CLK_PERIOD / 2.0) clk = ~clk;
    end

    //--------------------------------------------------------------------------
    // Output logger: every result/status write goes to out.txt
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (rst === 1'b1 && (wr_res_fifo === 1'b1 || wr_stat_fifo === 1'b1)) begin
            $fdisplay(out_fd, "result: %0d status: %0d",
                      $signed(res_out), $signed(stat_out));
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
        n_fetched    = 0;
        enable_N     = 0;
        enable_b     = 0;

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
                4'h2:    operand_count = word[7:0];      // EVB: b x-values
                4'h3:    operand_count = 0;              // RST
                4'h4:    operand_count = 1;              // CCV: new coefficient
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

        @(negedge clk);
        if (ctrl_pop != n_instr || data_pop != n_data) begin
            $display("ERROR: FIFO load mismatch (ctrl %0d/%0d, data %0d/%0d)",
                     ctrl_pop, n_instr, data_pop, n_data);
            $finish;
        end
        $display("Loaded %0d instructions and %0d data tokens", n_instr, n_data);

        //---------------- scheduler ----------------
        while (!(n_fetched == n_instr && current_mode == MODE_SETUP)) begin
            wait_cycles = 0;
            while (enable !== 1'b1) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > STALL_LIMIT) begin
                    $display("ERROR: stalled waiting for enable (mode=%0d)", current_mode);
                    finish_test;
                end
            end

            invoke = 1;
            @(negedge clk);
            invoke = 0;

            wait_cycles = 0;
            while (firing_complete !== 1'b1) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > STALL_LIMIT) begin
                    $display("ERROR: firing %0d never completed (mode=%0d)",
                             n_firings, current_mode);
                    finish_test;
                end
            end
            if (current_mode == MODE_SETUP) begin
                // FETCH firing: run the decoded mode next, with its N / b
                enable_N     = instr_mem[n_fetched][3:0];
                enable_b     = instr_mem[n_fetched][7:0];
                n_fetched    = n_fetched + 1;
                current_mode = next_mode_out;
            end else begin
                current_mode = MODE_SETUP;   // design_2 returns to FETCH
            end
            @(negedge clk);
            n_firings = n_firings + 1;
        end

        finish_test;
    end

    initial begin
        #10000000;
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
            instr_mem[n_instr] = w;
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
            if (data_pop != 0)
                $display("WARNING: %0d data tokens left unconsumed in the data FIFO",
                         data_pop);
            report;
            $fclose(out_fd);
            $finish;
        end
    endtask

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
