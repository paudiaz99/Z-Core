module z_core_wb_nonblocking_tb;
    reg clk = 0, rstn = 0;
    always #5 clk = ~clk;
    z_core_control_u #(.MSHR_EN(0), .INST_CACHE_DEPTH(16), .DATA_CACHE_DEPTH(16)) dut (
        .clk(clk), .rstn(rstn), .m_axil_awready(1'b0), .m_axil_wready(1'b0),
        .m_axil_bresp(2'b0), .m_axil_bvalid(1'b0), .m_axil_arready(1'b0),
        .m_axil_rdata(32'b0), .m_axil_rresp(2'b0), .m_axil_rvalid(1'b0),
        .meip(1'b0), .mtip(1'b0), .msip(1'b0)
    );
    reg valid = 0, load_op = 0, store_op = 0, hit = 0, arrival = 0;
    reg busy = 0, ready = 0, refill = 0, enqueue = 0, fence_op = 0;
    reg divide = 0, flush_op = 0, beat = 0;
    reg [1:0] beat_idx = 0;
    reg [31:0] address = 'h138, value = 'hdeadbeef, bus_value = 'hcafebabe;
    integer checks = 0, errors = 0, cycles;
    task check;
        input condition;
        input [639:0] label_text;
        begin
            checks = checks + 1;
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL: %0s pending=%b WB=%b stall=%b cs=%b", label_text,
                         dut.mem_op_pending, dut.mem_op_is_write_buffer_r, dut.ex_stall, dut.data_cache_cs);
            end
        end
    endtask
    task reset_case;
        begin
            @(negedge clk);
            rstn = 0; valid = 0; load_op = 0; store_op = 0; hit = 0;
            arrival = 0; busy = 0; ready = 0; refill = 0; enqueue = 0; beat = 0;
            fence_op = 0; divide = 0; flush_op = 0; address = 'h138;
            repeat (2) @(negedge clk);
            rstn = 1;
            repeat (20) @(negedge clk);
        end
    endtask
    task start_write;
        begin
            arrival = 1;
            @(posedge clk); #1;
            check(dut.mem_op_pending && dut.mem_op_is_write_buffer_r, "buffered write reserves bus");
            @(negedge clk); arrival = 0; busy = 1;
        end
    endtask
    initial begin
        force dut.id_ex_valid = divide;
        force dut.id_ex_is_div = divide;
        force dut.id_ex_funct3 = 3'b101;
        force dut.alu_in1 = 32'd128;
        force dut.alu_in2 = 32'd3;
        force dut.if_id_valid = fence_op;
        force dut.dec_is_fence = fence_op;
        force dut.prediction_flush = flush_op;
        force dut.fetch_wait = 0;
        force dut.mem_busy = busy;
        force dut.mem_wr_out = 1'b0;
        force dut.mem_ready = ready;
        force dut.mem_rdata = bus_value;
        force dut.mem_rvalid = beat;
        force dut.mem_rbeat = beat_idx;
        force dut.data_cache_cache_hit = hit;
        force dut.data_cache_data_out = value;
        force dut.data_cache_request_refill = refill;
        force dut.data_cache_dirty_writeback_enabled = enqueue;
        force dut.data_cache_dirty_writeback_addr = 32'h300;
        force dut.data_cache_dirty_writeback_line = {96'h0, 32'h89abcdef};
        force dut.instruction_hit_pred = 0;
        force dut.drain_wb = 0;
        force dut.wb_out_valid = arrival;
        force dut.wb_out_data = {96'h0, 32'h12345678};
        force dut.wb_out_address = 32'h200;
        force dut.ex_mem_valid = valid;
        force dut.ex_mem_is_load = load_op;
        force dut.ex_mem_is_store = store_op;
        force dut.ex_mem_reg_write = 1;
        force dut.ex_mem_retire = valid;
        force dut.ex_mem_rd = 5'd10;
        force dut.ex_mem_funct3 = 3'b010;
        force dut.ex_mem_alu_result = address;

        reset_case(); start_write();
        valid = 1; address = 'h76543210;
        #1;
        check(!dut.mem_stall && !dut.ex_stall, "independent ALU instruction runs during write");
        @(posedge clk); #1;
        check(dut.mem_wb_valid && dut.mem_wb_fwd_result == 'h76543210, "ALU result advances before write response");
        @(negedge clk); valid = 0;
        @(posedge clk); #1;
        check(dut.reg_file.reg_r10_q == 'h76543210, "ALU result reaches register while bus busy");
        @(negedge clk); valid = 1; load_op = 1; hit = 1; address = 'h138;
        #1;
        check(dut.data_cache_cs && !dut.ex_stall, "cached load runs during write");
        force dut.full_out = 1;
        #1;
        check(dut.data_cache_cs && !dut.ex_stall, "full buffer does not block a cache hit");
        hit = 0;
        #1;
        check(dut.ex_stall, "full buffer blocks a cache miss");
        hit = 1;
        release dut.full_out;
        @(posedge clk); #1;
        check(dut.mem_wb_valid && dut.mem_wb_fwd_result == 'hdeadbeef, "cached load returns its own value");
        @(negedge clk); load_op = 0; store_op = 1;
        #1;
        check(dut.data_cache_cs && dut.data_cache_wen && !dut.ex_stall, "cached store runs during write");
        check(dut.mem_wen && dut.mem_addr == 'h200 && dut.mem_wline_r[31:0] == 'h12345678,
              "CPU activity preserves buffered bus address and data");
        store_op = 0; valid = 0; hit = 0; flush_op = 1;
        @(posedge clk); #1;
        check(dut.mem_op_pending && dut.mem_wen && dut.mem_addr == 'h200, "branch flush preserves older buffered write");
        @(negedge clk); flush_op = 0; fence_op = 1;
        #1;
        check(dut.fence_stall, "fence waits for in-flight write");
        ready = 1; busy = 0;
        @(posedge clk); #1;
        check(!dut.mem_op_pending && !dut.fence_stall, "fence releases after write completes");

        reset_case(); start_write();
        enqueue = 1;
        @(posedge clk); #1;
        @(negedge clk); enqueue = 0; valid = 1; load_op = 1; address = 'h300;
        #1;
        check(dut.load_forward_use && !dut.ex_stall, "queued-word forwarding works during older write");
        @(posedge clk); #1;
        check(dut.mem_wb_valid && dut.mem_wb_fwd_result == 'h89abcdef, "forwarded word reaches writeback");

        reset_case(); start_write();
        valid = 1; load_op = 1; address = 'h200; refill = 1;
        #1;
        check(dut.ex_stall && !dut.ex_mem_load_completing, "load of in-flight word waits for memory");
        check(!dut.mem_can_issue, "cache refill cannot issue on busy bus");
        @(negedge clk); busy = 0;
        @(posedge clk); #1;
        check(dut.mem_op_pending && dut.mem_op_is_write_buffer_r, "refill cannot steal reserved write before busy asserts");
        @(negedge clk); ready = 1;
        #1;
        check(!dut.data_cache_refill_complete && !dut.ex_mem_load_completing,
              "write completion cannot refill or complete load");
        @(posedge clk); #1;
        check(!dut.mem_op_pending && !dut.mem_wb_valid, "write completes without retiring waiting load");
        @(negedge clk); ready = 0;
        @(posedge clk); #1;
        check(dut.mem_op_pending && !dut.mem_op_is_write_buffer_r, "waiting refill starts after write completes");
        @(negedge clk); busy = 1;
        #1;
        check(dut.mem_stall && dut.ex_stall && !dut.data_cache_cs, "CPU read remains blocking");
        beat = 1; beat_idx = address[3:2];
        @(posedge clk); #1;
        @(negedge clk); beat = 0;
        ready = 1; busy = 0;
        @(posedge clk); #1;
        check(dut.mem_wb_valid && dut.mem_wb_fwd_result == 'hcafebabe, "actual read response completes waiting load");

        reset_case(); start_write();
        valid = 1; store_op = 1; address = 'h04000000;
        #1;
        check(dut.ex_stall && !dut.uncached_req && !dut.data_cache_cs, "MMIO waits behind active write");
        ready = 1; busy = 0;
        @(posedge clk); #1;
        @(negedge clk); ready = 0;
        @(posedge clk); #1;
        check(dut.mem_op_pending && dut.mem_op_is_uncached_r && !dut.mem_op_is_write_buffer_r,
              "MMIO issues after buffered write completes");
        @(negedge clk); busy = 1;
        #1;
        check(dut.mem_stall && dut.ex_stall, "MMIO transaction remains blocking");

        reset_case();
        release dut.drain_wb;
        release dut.wb_out_valid;
        release dut.wb_out_data;
        release dut.wb_out_address;
        enqueue = 1;
        @(posedge clk); #1;
        @(negedge clk); enqueue = 0; divide = 1;
        #1;
        check(dut.div_stall && dut.drain_wb, "division starts drain without prediction hint");
        cycles = 0;
        while (!dut.mem_op_pending && cycles < 8) begin
            @(negedge clk); cycles = cycles + 1;
        end
        check(dut.mem_op_pending && dut.mem_op_is_write_buffer_r && dut.div_running,
              "division and buffered write execute together");
        busy = 1;
        cycles = 0;
        while (!dut.div_complete && cycles < 80) begin
            @(negedge clk); cycles = cycles + 1;
        end
        check(dut.div_complete && dut.div_final_result == 42, "division finishes with correct result");
        check(dut.mem_op_pending && !dut.mem_stall && !dut.ex_stall,
              "completed division is not held by longer buffered write");

        if (errors) $fatal(1, "%0d/%0d nonblocking checks failed", errors, checks);
        $display("PASS: nonblocking write-buffer drain (%0d checks)", checks);
        $finish;
    end
endmodule
