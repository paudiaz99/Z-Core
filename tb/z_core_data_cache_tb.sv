`timescale 1ns/1ps
module z_core_data_cache_tb;
    localparam SETS = 4;
    localparam SB = $clog2(SETS);
    localparam SET_SPAN = SETS * 16;
    localparam MEM_WORDS = 1024;

    reg clk = 0, rstn = 0;
    always #5 clk = ~clk;

    integer checks = 0, errors = 0;
    task check(input cond, input [1023:0] msg);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                if (errors < 20) $display("  [FAIL] %0s (t=%0t)", msg, $time);
            end
        end
    endtask

    reg          clean_req = 0;
    wire         clean_done;
    reg          wen = 0, cs = 0, refill_complete = 0, pipeline_enable = 0;
    reg          write_buffer_forward, write_buffer_full = 0;
    reg  [3:0]   strb = 4'hF;
    reg  [31:0]  addr = 0, data_in = 0;
    reg  [127:0] wb_line_in = 0;
    reg          refill_beat_valid = 0;
    reg  [1:0]   refill_beat = 0;
    reg  [31:0]  refill_data = 0;
    wire [31:0]  data_out;
    wire         cache_hit_comb;
    wire         dirty_writeback_enabled;
    wire [31:0]  dirty_writeback_addr;
    wire [127:0] dirty_writeback_line;
    wire         request_refill;
    wire [31:0]  refill_addr;
    wire         cache_flush_done;

    z_core_data_cache #(.SETS(SETS)) dut (
        .clk(clk), .rstn(rstn),
        .clean_req(clean_req), .clean_done(clean_done),
        .wen(wen), .cs(cs), .strb(strb),
        .refill_complete(refill_complete), .pipeline_enable(pipeline_enable),
        .write_buffer_forward(write_buffer_forward), .write_buffer_full(write_buffer_full),
        .addr(addr), .data_in(data_in), .wb_line_in(wb_line_in),
        .refill_beat_valid(refill_beat_valid), .refill_beat(refill_beat), .refill_data(refill_data),
        .data_out(data_out), .cache_hit_comb(cache_hit_comb),
        .dirty_writeback_enabled(dirty_writeback_enabled),
        .dirty_writeback_addr(dirty_writeback_addr),
        .dirty_writeback_line(dirty_writeback_line),
        .request_refill(request_refill), .refill_addr(refill_addr),
        .cache_flush_done(cache_flush_done)
    );

    reg [31:0] mem [0:MEM_WORDS-1];
    reg [31:0] ref_m [0:MEM_WORDS-1];
    integer i;

    function [31:0] merge(input [31:0] old, input [31:0] nw, input [3:0] s);
        merge = {s[3] ? nw[31:24] : old[31:24], s[2] ? nw[23:16] : old[23:16],
                 s[1] ? nw[15:8]  : old[15:8],  s[0] ? nw[7:0]   : old[7:0]};
    endfunction

    integer wb_count = 0;
    always @(posedge clk) if (rstn && dirty_writeback_enabled) begin
        wb_count = wb_count + 1;
        check(dirty_writeback_addr[3:0] == 4'h0, "write-back address is line-aligned");
        for (i = 0; i < 4; i = i + 1)
            mem[(dirty_writeback_addr >> 2) % MEM_WORDS + i] = dirty_writeback_line[32*i +: 32];
    end

    integer refill_count = 0;
    reg     bus_pending = 0;
    reg     bus_active = 0;
    integer bus_wait = 0, beat_n = 0;
    reg [31:0] bus_line = 0;
    reg     rand_gaps = 0;
    always @(posedge clk) begin
        refill_beat_valid <= 0;
        refill_complete   <= 0;
        if (!rstn) begin
            bus_pending <= 0; bus_active <= 0;
        end else if (!bus_pending) begin
            if (request_refill && !refill_complete) begin
                bus_pending <= 1; bus_active <= 1; beat_n <= 0;
                bus_line <= refill_addr;
                bus_wait <= rand_gaps ? ($urandom % 6) : 1;
                refill_count = refill_count + 1;
            end
        end else if (bus_active) begin
            if (bus_wait > 0) bus_wait <= bus_wait - 1;
            else begin
                refill_beat_valid <= 1;
                refill_beat <= beat_n[1:0];
                refill_data <= mem[(bus_line >> 2) % MEM_WORDS + beat_n];
                beat_n <= beat_n + 1;
                bus_wait <= rand_gaps ? ($urandom % 3) : 0;
                if (beat_n == 3) bus_active <= 0;
            end
        end else begin
            refill_complete <= 1;
            bus_pending <= 0;
        end
    end

    reg        mem_v = 0, mem_st = 0;
    reg [3:0]  mem_sb = 0;
    reg [31:0] mem_a = 0, mem_d = 0;
    reg        ex_v = 0, ex_st = 0;
    reg [3:0]  ex_sb = 0;
    reg [31:0] ex_a = 0, ex_d = 0;
    reg        chk_v = 0;
    reg [31:0] chk_exp = 0, chk_a = 0;
    reg        hold_ex = 0;
    integer    done_ops = 0;

    wire mem_cs   = mem_v && !bus_pending && !refill_complete;
    wire mem_done = mem_cs && cache_hit_comb;
    wire ex_go    = ex_v && !hold_ex && (!mem_v || mem_done);

    reg        ovr = 0, ovr_pe = 0, ovr_cs = 0;
    reg [31:0] ovr_addr = 0;
    always @* begin
        cs = ovr ? ovr_cs : mem_cs;
        wen = ovr ? ovr_cs : (mem_cs && mem_st);
        strb = (mem_st && !ovr) ? mem_sb : 4'hF;
        data_in = mem_d;
        pipeline_enable = ovr ? ovr_pe : ex_go;
        addr = ovr ? ovr_addr : {ex_a[31:2], 2'b00};
        write_buffer_forward = ovr && ovr_cs;
    end

    always @(posedge clk) begin
        if (chk_v) check(data_out === chk_exp, "load returns the reference value");
        chk_v <= 0;
        if (rstn && mem_done) begin
            done_ops = done_ops + 1;
            if (mem_st) ref_m[(mem_a >> 2) % MEM_WORDS] = merge(ref_m[(mem_a >> 2) % MEM_WORDS], mem_d, mem_sb);
            else begin
                chk_v <= 1;
                chk_exp <= ref_m[(mem_a >> 2) % MEM_WORDS] & {{8{mem_sb[3]}}, {8{mem_sb[2]}}, {8{mem_sb[1]}}, {8{mem_sb[0]}}} | 32'h0;
                chk_a <= mem_a;
            end
        end
    end

    reg        q_v = 0, q_st = 0;
    reg [3:0]  q_sb = 0;
    reg [31:0] q_a = 0, q_d = 0;
    always @(posedge clk) begin
        if (rstn) begin
            if (mem_done || !mem_v) mem_v <= 0;
            if (ex_go) begin
                mem_v <= 1; mem_st <= ex_st; mem_sb <= ex_sb; mem_a <= ex_a; mem_d <= ex_d;
                ex_v <= 0;
            end
            if ((!ex_v || ex_go) && q_v) begin
                ex_v <= 1; ex_st <= q_st; ex_sb <= q_sb; ex_a <= q_a; ex_d <= q_d;
                q_v <= 0;
            end
        end
    end

    task op(input st, input [31:0] a, input [31:0] d, input [3:0] sb);
        begin
            @(negedge clk);
            while (q_v) @(negedge clk);
            q_v = 1; q_st = st; q_a = a; q_d = d; q_sb = st ? sb : 4'hF;
        end
    endtask
    task ld(input [31:0] a); op(0, a, 0, 4'hF); endtask
    task st(input [31:0] a, input [31:0] d); op(1, a, d, 4'hF); endtask
    task drain;
        integer g;
        begin
            g = 0;
            @(negedge clk);
            while ((q_v || ex_v || mem_v || bus_pending) && g < 2000) begin @(negedge clk); g = g + 1; end
            repeat (3) @(negedge clk);
            check(g < 2000, "pipeline drains");
        end
    endtask

    task do_reset;
        begin
            @(negedge clk); rstn = 0; q_v = 0; ex_v = 0; mem_v = 0;
            repeat (3) @(negedge clk); rstn = 1;
            for (i = 0; i < MEM_WORDS; i = i + 1) ref_m[i] = mem[i];
            while (!cache_flush_done) @(negedge clk);
            @(negedge clk);
        end
    endtask

    task do_clean;
        integer g;
        begin
            @(negedge clk); clean_req = 1; g = 0;
            while (!clean_done && g < 20000) begin @(negedge clk); g = g + 1; end
            check(clean_done, "clean walker completes");
            clean_req = 0; repeat (3) @(negedge clk);
        end
    endtask

    task mem_matches_ref(input [1023:0] msg);
        integer k, bad;
        begin
            bad = 0;
            for (k = 0; k < MEM_WORDS; k = k + 1) if (mem[k] !== ref_m[k]) begin
                if (bad < 4) $display("        mem[%h]=%h ref=%h", k*4, mem[k], ref_m[k]);
                bad = bad + 1;
            end
            check(bad == 0, msg);
            if (bad) $display("        %0d words differ", bad);
        end
    endtask

    function [31:0] L(input integer tag, input integer set, input integer word);
        L = tag * SET_SPAN + set * 16 + word * 4;
    endfunction

    integer n, r0, w0, k;
    reg [31:0] a, d;

    initial begin
        for (i = 0; i < MEM_WORDS; i = i + 1) begin mem[i] = 32'h1000_0000 + i * 4; ref_m[i] = mem[i]; end
        do_reset;

        r0 = refill_count;
        ld(L(1, 2, 1)); ld(L(1, 2, 0)); ld(L(1, 2, 3)); ld(L(1, 2, 2));
        drain;
        check(refill_count - r0 == 1, "D1: four words of one line cost one refill");

        r0 = refill_count;
        op(1, L(2, 1, 2), 32'hAABBCCDD, 4'b0010);
        ld(L(2, 1, 2)); ld(L(2, 1, 0)); ld(L(2, 1, 3));
        drain;
        check(refill_count - r0 == 1, "D2: store miss refills once, rest of line hits");

        do_reset;
        w0 = wb_count; r0 = refill_count;
        ld(L(1, 0, 0));
        ld(L(2, 0, 0));
        ld(L(1, 0, 1));
        ld(L(3, 0, 0));
        drain;
        check(wb_count == w0, "D3: clean eviction writes nothing back");
        r0 = refill_count;
        ld(L(1, 0, 2));
        drain;
        check(refill_count == r0, "D3: most recently used line kept");
        ld(L(2, 0, 3));
        drain;
        check(refill_count == r0 + 1, "D3: least recently used line was the victim");

        do_reset;
        w0 = wb_count;
        st(L(1, 3, 1), 32'h0BAD_F00D);
        ld(L(2, 3, 0)); ld(L(3, 3, 0));
        drain;
        check(wb_count == w0 + 1, "D4: dirty eviction emits one line write-back");
        check(mem[L(1, 3, 1) >> 2] == 32'h0BAD_F00D && mem[L(1, 3, 0) >> 2] == ref_m[L(1, 3, 0) >> 2],
              "D4: written-back line holds the store and the refilled words");

        do_reset;
        st(L(1, 1, 0), 32'h11110000);
        ld(L(1, 1, 1));
        st(L(1, 1, 2), 32'h22220000);
        st(L(1, 1, 3), 32'h33330000);
        ld(L(1, 1, 2));
        ld(L(2, 1, 0)); ld(L(3, 1, 0));
        ld(L(1, 1, 3));
        drain;
        mem_matches_ref("D5: memory consistent after same-line write paths (pre-clean, evicted words)");

        do_reset;
        r0 = refill_count;
        @(negedge clk);
        wb_line_in = {32'h4444_0003, 32'h4444_0002, 32'h4444_0001, 32'h4444_0000};
        for (k = 0; k < 4; k = k + 1) begin mem[(L(5, 2, k) >> 2)] = wb_line_in[32*k +: 32]; ref_m[(L(5, 2, k) >> 2)] = wb_line_in[32*k +: 32]; end
        @(negedge clk); ovr = 1; ovr_pe = 1; ovr_addr = L(5, 2, 1);
        @(negedge clk); ovr_pe = 0; ovr_cs = 1;
        @(negedge clk); ovr_cs = 0;
        @(negedge clk); ovr = 0;
        ld(L(5, 2, 3)); ld(L(5, 2, 0));
        drain;
        check(refill_count == r0, "D6: forwarded line installed without a refill");
        w0 = wb_count;
        ld(L(6, 2, 0)); ld(L(7, 2, 0));
        drain;
        check(wb_count == w0 + 1, "D6: forwarded line is dirty");

        do_reset;
        for (k = 0; k < SETS; k = k + 1) begin
            st(L(1, k, k % 4), 32'hC1EA_0000 + k);
            st(L(2, k, 3 - (k % 4)), 32'hC2EA_0000 + k);
        end
        drain;
        w0 = wb_count;
        do_clean;
        check(wb_count - w0 == 2 * SETS, "D7: clean writes back every dirty line once");
        mem_matches_ref("D7: memory equals reference after clean");
        w0 = wb_count;
        do_clean;
        check(wb_count == w0, "D7: second clean finds nothing dirty");

        do_reset;
        rand_gaps = 1;
        fork
            begin : wbfull_noise
                forever begin @(negedge clk); write_buffer_full = (($urandom % 8) == 0); end
            end
            begin : holds
                forever begin @(negedge clk); hold_ex = (($urandom % 10) == 0); end
            end
            begin
                for (n = 0; n < 3000; n = n + 1) begin
                    a = L($urandom % 6, $urandom % SETS, $urandom % 4);
                    d = $urandom;
                    case ($urandom % 3)
                        0: op(1, a, d, 4'hF);
                        1: op(1, a, d, 4'b0001 << ($urandom % 4));
                        default: ld(a);
                    endcase
                end
                drain;
                disable wbfull_noise; disable holds;
            end
        join
        write_buffer_full = 0; hold_ex = 0;
        do_clean;
        mem_matches_ref("R: memory equals reference after random run + clean");
        $display("random run: %0d ops, %0d refills, %0d write-backs", done_ops, refill_count, wb_count);

        if (errors == 0) $display("PASS: line D-cache (%0d checks)", checks);
        else $display("SOME TESTS FAILED: %0d of %0d checks", errors, checks);
        $finish;
    end


    reg trace = 0;
    initial trace = $test$plusargs("trace");
    always @(posedge clk) if (trace && rstn) begin
        if (cs) $display("%0t CS %s a=%h hit=%b rr=%b wbf=%b fwd=%b | h0=%b h1=%b v=%b%b t0=%h t1=%h d=%b%b lru=%b%b",
            $time, wen ? "ST" : "LD", dut.data_addr_q, cache_hit_comb, request_refill, write_buffer_full,
            write_buffer_forward, dut.set_one_hit, dut.set_two_hit, dut.valid_0_r, dut.valid_1_r,
            dut.tag_0_r, dut.tag_1_r, dut.dirty_0_r, dut.dirty_1_r, dut.lru_0_r, dut.lru_1_r);
        if (pipeline_enable) $display("%0t PE a=%h", $time, addr);
        if (refill_complete) $display("%0t REFILL %h way=%b", $time, refill_addr, dut.refill_buffer_set);
        if (dirty_writeback_enabled) $display("%0t WB %h", $time, dirty_writeback_addr);
        if (chk_v) $display("%0t CHK %h got=%h exp=%h", $time, chk_a, data_out, chk_exp);
    end

    initial begin #20000000; $display("TIMEOUT"); $finish; end
endmodule
