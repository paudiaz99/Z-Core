// **************************************************
//        Z-Core Data Cache Directed Testbench
//
//   Focuses on the dirty-bit policy of the refill path:
//   a line brought in by a load is clean (identical to
//   memory) and must not trigger a writeback when it is
//   evicted; a line brought in by a store is dirty and
//   must still be written back.
// **************************************************

`timescale 1ns/1ps

module z_core_data_cache_dirty_tb;

    localparam ENTRIES   = 16;                 // 2-way x 8 sets
    localparam SETS      = ENTRIES / 2;
    localparam IDX_W     = $clog2(SETS);       // 3
    localparam SET_SPAN  = SETS * 4;           // bytes between same-index addrs

    reg clk = 0;
    reg rstn;
    reg wen, cs, refill_complete, pipeline_enable;
    reg write_buffer_forward, write_buffer_full;
    reg [3:0] strb;
    reg [31:0] addr, data_in;

    wire [31:0] data_out;
    wire cache_hit_comb;
    wire dirty_writeback_enabled;
    wire [31:0] dirty_writeback_addr;
    wire [31:0] dirty_writeback_data;
    wire [3:0]  dirty_writeback_strb;
    wire request_refill;

    integer pass_count = 0;
    integer fail_count = 0;

    z_core_data_cache #(
        .CACHE_ENTRIES(ENTRIES)
    ) dut (
        .clk(clk),
        .rstn(rstn),
        .wen(wen),
        .cs(cs),
        .strb(strb),
        .refill_complete(refill_complete),
        .pipeline_enable(pipeline_enable),
        .write_buffer_forward(write_buffer_forward),
        .write_buffer_full(write_buffer_full),
        .addr(addr),
        .data_in(data_in),
        .data_out(data_out),
        .cache_hit_comb(cache_hit_comb),
        .dirty_writeback_enabled(dirty_writeback_enabled),
        .dirty_writeback_addr(dirty_writeback_addr),
        .dirty_writeback_data(dirty_writeback_data),
        .dirty_writeback_strb(dirty_writeback_strb),
        .request_refill(request_refill)
    );

    always #5 clk = ~clk;

    // Latches whether the most recent access asked for a writeback.
    reg saw_writeback;
    reg [31:0] saw_writeback_addr;
    reg [31:0] saw_writeback_data;

    always @(posedge clk) begin
        if (dirty_writeback_enabled) begin
            saw_writeback      <= 1'b1;
            saw_writeback_addr <= dirty_writeback_addr;
            saw_writeback_data <= dirty_writeback_data;
        end
    end

    task check(input cond, input [511:0] name);
        begin
            if (cond) begin
                pass_count = pass_count + 1;
                $display("  [PASS] %0s", name);
            end else begin
                fail_count = fail_count + 1;
                $display("  [FAIL] %0s", name);
            end
        end
    endtask

    task do_reset;
        begin
            rstn = 0;
            wen = 0; cs = 0; refill_complete = 0; pipeline_enable = 0;
            write_buffer_forward = 0; write_buffer_full = 0;
            strb = 4'b1111; addr = 0; data_in = 0;
            saw_writeback = 0;
            repeat (4) @(posedge clk);
            rstn = 1;
            @(posedge clk);
        end
    endtask

    // One cache access. If it misses, service the refill with mem_data.
    task access(input [31:0] a, input is_store, input [31:0] store_data,
                input [31:0] mem_data);
        begin
            // Cycle 1: present the address so the tag/valid/dirty pipeline
            // registers latch this line's state.
            addr = a; pipeline_enable = 1; cs = 0; wen = 0;
            @(posedge clk); #1;
            pipeline_enable = 0;

            // Cycle 2: perform the access against the latched state.
            cs = 1; wen = is_store; data_in = store_data; strb = 4'b1111;
            @(posedge clk); #1;

            // Service the refill if the cache asked for one.
            if (request_refill) begin
                cs = 0; wen = 0;
                data_in = mem_data;
                refill_complete = 1;
                @(posedge clk); #1;
                refill_complete = 0;
            end
            cs = 0; wen = 0;
            @(posedge clk); #1;
        end
    endtask

    initial begin
        $display("\n=== Z-Core Data Cache: refill dirty-bit policy ===\n");

        // ---------------------------------------------------------------
        // Test 1: lines filled by LOADS are clean -> no writeback on evict
        // ---------------------------------------------------------------
        $display("--- Test 1: load-filled lines evict without writeback ---");
        do_reset();

        access(32'h0000_0000, 1'b0, 32'h0, 32'hAAAA_0000); // fill way 0, index 0
        access(32'h0000_0000 + SET_SPAN,   1'b0, 32'h0, 32'hBBBB_0000); // fill way 1
        saw_writeback = 0;
        // Third distinct tag on the same index forces an eviction.
        access(32'h0000_0000 + 2*SET_SPAN, 1'b0, 32'h0, 32'hCCCC_0000);

        check(saw_writeback === 1'b0,
              "evicting a load-filled (clean) line raises no writeback");

        // ---------------------------------------------------------------
        // Test 2: lines filled by STORES are dirty -> writeback on evict
        // ---------------------------------------------------------------
        $display("\n--- Test 2: store-filled lines still write back ---");
        do_reset();

        access(32'h0000_0000, 1'b1, 32'h1234_5678, 32'hAAAA_0000); // store miss
        access(32'h0000_0000 + SET_SPAN,   1'b1, 32'h9ABC_DEF0, 32'hBBBB_0000);
        saw_writeback = 0;
        access(32'h0000_0000 + 2*SET_SPAN, 1'b0, 32'h0, 32'hCCCC_0000);

        check(saw_writeback === 1'b1,
              "evicting a store-filled (dirty) line raises a writeback");
        check(saw_writeback_data === 32'h1234_5678 ||
              saw_writeback_data === 32'h9ABC_DEF0,
              "written-back data is one of the stored values");

        // ---------------------------------------------------------------
        // Test 3: a store onto a load-filled line makes it dirty again
        // ---------------------------------------------------------------
        $display("\n--- Test 3: store onto a load-filled line marks it dirty ---");
        do_reset();

        access(32'h0000_0000, 1'b0, 32'h0, 32'hAAAA_0000);          // load fill
        access(32'h0000_0000, 1'b1, 32'hDEAD_BEEF, 32'h0);          // store hit
        access(32'h0000_0000 + SET_SPAN, 1'b0, 32'h0, 32'hBBBB_0000);
        saw_writeback = 0;
        access(32'h0000_0000 + 2*SET_SPAN, 1'b0, 32'h0, 32'hCCCC_0000);

        check(saw_writeback === 1'b1,
              "line written after a load fill is still written back");
        check(saw_writeback_data === 32'hDEAD_BEEF,
              "written-back data is the stored value (0xDEADBEEF)");

        // ---------------------------------------------------------------
        $display("\n ___________________________________________");
        $display("|            DATA CACHE TEST SUMMARY         |");
        $display("|  Total Tests: %0d", pass_count + fail_count);
        $display("|  Passed:      %0d", pass_count);
        $display("|  Failed:      %0d", fail_count);
        if (fail_count == 0)
            $display("|        ALL TESTS PASSED SUCCESSFULLY       ");
        else
            $display("|             SOME TESTS FAILED              ");
        $display("|___________________________________________|\n");

        $finish;
    end

    initial begin
        #200000;
        $display("ERROR: data cache testbench timeout");
        $finish;
    end

endmodule
