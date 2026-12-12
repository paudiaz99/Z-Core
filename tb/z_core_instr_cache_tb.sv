`timescale 1ns / 1ps
module z_core_instr_cache_tb;
    localparam SETS = 16, LW = 4;

    reg clk = 0, rstn = 0;
    always #5 clk = ~clk;

    integer pass_count = 0, fail_count = 0;
    task check(input cond, input [1023:0] msg);
        begin
            if (cond) pass_count = pass_count + 1;
            else begin fail_count = fail_count + 1; $display("[FAIL] %0s  (t=%0t)", msg, $time); end
        end
    endtask

    reg         invalidate = 0;
    reg  [31:0] addr_rd = 0;
    reg         fill_wen = 0, fill_last = 0;
    reg  [31:0] fill_addr = 0, fill_data = 0;
    reg  [31:0] probe_addr = 0;
    reg         sel = 0;

    wire [31:0] d0_addr_d, d0_data, d1_addr_d, d1_data;
    wire        d0_hit, d0_miss, d0_valid, d0_probe, d1_hit, d1_miss, d1_valid, d1_probe;

    z_core_instr_cache #(.SETS(SETS), .WAYS(1), .LINE_WORDS(LW)) dut0 (
        .clk(clk), .rstn(rstn), .invalidate(invalidate),
        .addr_rd(addr_rd), .addr_rd_d(d0_addr_d), .data_out(d0_data),
        .valid(d0_valid), .cache_hit(d0_hit), .cache_miss(d0_miss),
        .fill_wen(fill_wen && sel == 0), .fill_addr(fill_addr), .fill_data(fill_data), .fill_last(fill_last),
        .probe_addr(probe_addr), .probe_hit(d0_probe)
    );
    z_core_instr_cache #(.SETS(SETS), .WAYS(2), .LINE_WORDS(LW)) dut1 (
        .clk(clk), .rstn(rstn), .invalidate(invalidate),
        .addr_rd(addr_rd), .addr_rd_d(d1_addr_d), .data_out(d1_data),
        .valid(d1_valid), .cache_hit(d1_hit), .cache_miss(d1_miss),
        .fill_wen(fill_wen && sel == 1), .fill_addr(fill_addr), .fill_data(fill_data), .fill_last(fill_last),
        .probe_addr(probe_addr), .probe_hit(d1_probe)
    );

    wire        r_hit  = sel ? d1_hit  : d0_hit;
    wire [31:0] r_data = sel ? d1_data : d0_data;
    wire [31:0] r_addr = sel ? d1_addr_d : d0_addr_d;
    wire        r_probe = sel ? d1_probe : d0_probe;

    function [31:0] line_of(input [31:0] tag, input [3:0] set);
        line_of = (tag << 8) | (set << 4);
    endfunction
    function [31:0] word_val(input [31:0] line, input integer w);
        word_val = line ^ 32'hA5A5_0000 ^ (w << 2) ^ 32'h0000_1000;
    endfunction

    task lookup(input [31:0] a, input exp_hit, input [31:0] exp_data, input [1023:0] msg);
        begin
            @(negedge clk); addr_rd = a; fill_wen = 0; fill_last = 0;
            @(posedge clk); #1;
            check(r_hit === exp_hit, msg);
            if (exp_hit) check(r_data === exp_data, msg);
            check(r_addr === a, "addr_rd_d tracks addr_rd");
        end
    endtask

    task fill_line(input [31:0] line, input integer gap);
        integer w, g;
        begin
            for (w = 0; w < LW; w = w + 1) begin
                @(negedge clk);
                fill_wen = 1; fill_addr = line + (w << 2); fill_data = word_val(line, w);
                fill_last = (w == LW - 1);
                for (g = 0; g < gap; g = g + 1) begin
                    @(negedge clk); fill_wen = 0; fill_last = 0;
                end
            end
            @(negedge clk); fill_wen = 0; fill_last = 0;
        end
    endtask

    task check_line(input [31:0] line, input exp_hit, input [1023:0] msg);
        integer w;
        for (w = 0; w < LW; w = w + 1) lookup(line + (w << 2), exp_hit, word_val(line, w), msg);
    endtask

    task walk_wait;
        repeat (SETS + 4) @(negedge clk);
    endtask

    task do_reset;
        begin
            @(negedge clk); rstn = 0; repeat (3) @(negedge clk); rstn = 1; @(negedge clk);
            walk_wait;
        end
    endtask

    reg [31:0] A, B, C;
    integer w, d;

    initial begin
        repeat (3) @(negedge clk); rstn = 1;

        for (d = 0; d < 2; d = d + 1) begin
            sel = d;
            do_reset;
            A = line_of(32'h12, 4'd3);
            B = line_of(32'h34, 4'd3);
            C = line_of(32'h56, 4'd3);

            check_line(A, 0, "cold lookup misses");

            fill_line(A, 2);
            check_line(A, 1, "filled line hits on all words");

            @(negedge clk); fill_wen = 1; fill_addr = C; fill_data = word_val(C, 0); fill_last = 0;
            @(negedge clk); fill_wen = 1; fill_addr = C + 4; fill_data = word_val(C, 1);
            @(negedge clk); fill_wen = 0;
            lookup(C, 0, 0, "partly filled line word 0 misses before fill_last");
            lookup(C + 8, 0, 0, "partly filled line word 2 misses before fill_last");
            @(negedge clk); fill_wen = 1; fill_addr = C + 8; fill_data = word_val(C, 2);
            @(negedge clk); fill_wen = 1; fill_addr = C + 12; fill_data = word_val(C, 3); fill_last = 1;
            @(negedge clk); fill_wen = 0; fill_last = 0;
            check_line(C, 1, "line hits after fill_last");

            do_reset;
            fill_line(A, 0);
            check_line(A, 1, "A hits before conflicting fill");
            if (d == 1) begin
                fill_line(C, 0);
                check_line(A, 1, "A still hits with C in the other way");
                lookup(A, 1, word_val(A, 0), "touch A so C becomes LRU");
            end
            @(negedge clk); addr_rd = (d == 1) ? C : A;
            fill_wen = 1; fill_addr = B; fill_data = word_val(B, 0); fill_last = 0;
            @(posedge clk); #1;
            check(!(r_hit && r_data !== word_val((d == 1) ? C : A, 0)),
                  "victim lookup on first-beat edge never returns new data with old tag");
            @(negedge clk); fill_wen = 0;
            lookup((d == 1) ? C + 8 : A + 8, 0, 0, "victim line misses from the first beat on");
            if (d == 1) lookup(A + 4, 1, word_val(A, 1), "non-victim way unaffected by fill");
            for (w = 1; w < LW; w = w + 1) begin
                @(negedge clk); fill_wen = 1; fill_addr = B + (w << 2); fill_data = word_val(B, w); fill_last = (w == LW - 1);
            end
            @(negedge clk); fill_wen = 0; fill_last = 0;
            check_line(B, 1, "conflicting line hits after its fill");
            if (d == 0) check_line(A, 0, "direct-mapped: evicted line misses");
            else begin
                check_line(A, 1, "two-way: MRU line A survives");
                check_line(C, 0, "two-way: LRU line C was the victim");
            end

            do_reset;
            @(negedge clk); addr_rd = A + 4;
            fill_wen = 1; fill_addr = A + 4; fill_data = 32'hFEED_0004; fill_last = 0;
            @(posedge clk); #1;
            check(r_hit === 1'b1 && r_data === 32'hFEED_0004, "same-cycle fill+lookup returns the new word");
            @(negedge clk); fill_wen = 0;

            do_reset;
            fill_line(A, 1);
            fill_line(line_of(32'h77, 4'd9), 1);
            @(negedge clk); invalidate = 1; @(negedge clk); invalidate = 0;
            check_line(A, 0, "invalidate clears line A");
            check_line(line_of(32'h77, 4'd9), 0, "invalidate clears every set");

            @(negedge clk); fill_wen = 1; fill_addr = A; fill_data = word_val(A, 0); fill_last = 0;
            @(negedge clk); fill_wen = 1; fill_addr = A + 4; fill_data = word_val(A, 1);
            @(negedge clk); fill_wen = 0; invalidate = 1;
            @(negedge clk); invalidate = 0;
            for (w = 2; w < LW; w = w + 1) begin
                @(negedge clk); fill_wen = 1; fill_addr = A + (w << 2); fill_data = word_val(A, w); fill_last = (w == LW - 1);
            end
            @(negedge clk); fill_wen = 0; fill_last = 0;
            check_line(A, 0, "fill overtaken by invalidate is not installed");
            walk_wait;
            fill_line(A, 0);
            check_line(A, 1, "the next fill after an invalidate installs normally");

            @(negedge clk); probe_addr = A + 12; @(posedge clk); #1;
            check(r_probe === 1'b1, "probe hits a present line (any word)");
            @(negedge clk); probe_addr = B; @(posedge clk); #1;
            check(r_probe === 1'b0, "probe misses an absent line");
            @(negedge clk); probe_addr = line_of(32'h12, 4'd4); @(posedge clk); #1;
            check(r_probe === 1'b0, "probe misses same tag in another set");

            @(negedge clk); addr_rd = A;
            for (w = 1; w <= LW; w = w + 1) begin
                @(posedge clk); #1;
                check(r_hit === 1'b1 && r_data === word_val(A, w - 1) && r_addr === A + ((w - 1) << 2),
                      "1 lookup per cycle throughput");
                @(negedge clk); addr_rd = A + (w << 2);
            end
        end

        sel = 1; do_reset;
        fill_line(A, 0); fill_line(B, 0);
        check_line(A, 1, "two-way: A and B coexist (A)");
        check_line(B, 1, "two-way: A and B coexist (B)");
        lookup(A, 1, word_val(A, 0), "two-way: touch A");
        fill_line(C, 0);
        check_line(A, 1, "two-way: recently used A kept");
        check_line(B, 0, "two-way: least recently looked-up B evicted");
        check_line(C, 1, "two-way: C installed");
        @(negedge clk); probe_addr = A; @(posedge clk); #1; check(d1_probe === 1'b1, "two-way: probe sees way 0/1 (A)");
        @(negedge clk); probe_addr = C; @(posedge clk); #1; check(d1_probe === 1'b1, "two-way: probe sees way 0/1 (C)");

        $display("\nI-cache: PASSED %0d  FAILED %0d", pass_count, fail_count);
        if (fail_count == 0) $display("*** ALL TESTS PASSED ***");
        else $display("SOME TESTS FAILED");
        $finish;
    end

    initial begin #2000000; $display("TIMEOUT"); $finish; end
endmodule
