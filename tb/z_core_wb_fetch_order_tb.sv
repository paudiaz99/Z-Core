module z_core_wb_fetch_order_tb;
    reg clk = 0, rstn = 0;
    always #5 clk = ~clk;
    z_core_control_u #(.INST_CACHE_DEPTH(16), .DATA_CACHE_DEPTH(16)) dut (
        .clk(clk), .rstn(rstn), .m_axil_awready(1'b0), .m_axil_wready(1'b0),
        .m_axil_bresp(2'b0), .m_axil_bvalid(1'b0), .m_axil_arready(1'b0),
        .m_axil_rdata(32'b0), .m_axil_rresp(2'b0), .m_axil_rvalid(1'b0),
        .meip(1'b0), .mtip(1'b0), .msip(1'b0)
    );
    reg miss = 0, arrival = 0, drain = 0, busy = 0, ready = 0;
    reg line = 0;
    reg [31:0] word_data = 1;
    reg beat = 0;
    integer checks = 0, errors = 0;
    task check;
        input condition;
        input [639:0] label_text;
        begin
            checks = checks + 1;
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL: %0s fetch=%b pending=%b queued=%b", label_text,
                         dut.fetch_wait, dut.mem_op_pending, dut.wb_issue_valid);
            end
        end
    endtask
    task reset_case;
        begin
            @(negedge clk);
            rstn = 0; miss = 0; arrival = 0; drain = 0; busy = 0; ready = 0; beat = 0; line = 0;
            word_data = 1;
            repeat (2) @(negedge clk);
            rstn = 1;
            repeat (20) @(negedge clk);
        end
    endtask
    initial begin
        force dut.id_ex_valid = 0;
        force dut.ex_mem_valid = 0;
        force dut.cache_hit_q = 0;
        force dut.fetch_demand_miss = miss;
        force dut.pma_fetch_pc_cacheable = line;
        force dut.mem_busy = busy;
        force dut.mem_wr_out = 1'b0;
        force dut.mem_ready = ready;
        force dut.mem_rdata = word_data;
        force dut.mem_rvalid = beat;
        force dut.mem_rbeat = 2'b00;
        force dut.data_cache_dirty_writeback_enabled = 0;
        force dut.drain_wb = drain;
        force dut.wb_out_valid = arrival;
        force dut.wb_out_data = 32'h12345678;
        force dut.wb_out_address = 32'h200;
        force dut.wb_out_strb = 4'hf;

        reset_case();
        miss = 1; arrival = 1;
        #1;
        check(!dut.inst_cache_miss_issue, "buffer arrival excludes fetch miss event");
        @(posedge clk); #1;
        check(dut.mem_op_pending && !dut.fetch_wait, "buffer issue owns bus exclusively");
        @(negedge clk); arrival = 0; ready = 1;
        #1;
        check(!dut.ifill_beat && !dut.deliver_direct, "write response cannot fill instruction cache");
        @(posedge clk); #1;
        check(!dut.if_id_valid && !dut.fetch_wait, "stale read data is not decoded as an instruction");
        @(negedge clk); ready = 0;
        @(posedge clk); #1;
        check(dut.fetch_wait && !dut.mem_op_pending, "fetch starts after write response clears");
        @(negedge clk); word_data = 32'h00100513; ready = 1;
        #1;
        check(!dut.ifill_beat && dut.deliver_direct, "actual fetch response is delivered");
        @(posedge clk); #1;
        check(dut.if_id_valid && dut.if_id_ir == 32'h00100513, "fetched instruction is preserved");

        reset_case();
        miss = 1; drain = 1;
        #1;
        check(!dut.inst_cache_miss_issue, "buffer pop excludes fetch miss event");
        @(posedge clk); #1;
        check(!dut.fetch_wait, "fetch waits during registered buffer pop");
        @(negedge clk); drain = 0; arrival = 1;
        @(posedge clk); #1;
        check(dut.mem_op_pending && !dut.fetch_wait, "popped write wins following issue cycle");

        reset_case();
        arrival = 1; busy = 1;
        @(posedge clk); #1;
        check(dut.wb_issue_valid, "busy bus queues buffer output");
        @(negedge clk); arrival = 0; busy = 0; miss = 1;
        #1;
        check(!dut.inst_cache_miss_issue, "queued buffer issue excludes fetch event");
        @(posedge clk); #1;
        check(dut.mem_op_pending && !dut.fetch_wait && !dut.wb_issue_valid,
              "queued write wins bus over new fetch");

        reset_case();
        miss = 1;
        @(posedge clk); #1;
        check(dut.fetch_wait, "fetch already owns bus");
        @(negedge clk); arrival = 1;
        #1;
        check(!dut.mem_can_issue, "write cannot claim reserved fetch bus");
        @(posedge clk); #1;
        check(dut.fetch_wait && dut.wb_issue_valid && !dut.mem_op_pending,
              "buffer arrival is held behind active fetch");
        @(negedge clk); arrival = 0; ready = 1; word_data = 32'h00100513;
        @(posedge clk); #1;
        check(!dut.fetch_wait && dut.wb_issue_valid && !dut.mem_op_pending,
              "fetch completion retains queued write");
        @(negedge clk); ready = 0; miss = 0;
        @(posedge clk); #1;
        check(dut.mem_op_pending && !dut.wb_issue_valid, "held write issues after fetch completes");

        reset_case();
        miss = 1; ready = 1;
        #1;
        check(!dut.inst_cache_miss_issue, "completion pulse excludes new fetch event");
        @(posedge clk); #1;
        check(!dut.fetch_wait, "new fetch waits until previous completion clears");

        reset_case();
        line = 1; miss = 1;
        @(posedge clk); #1;
        check(dut.fetch_wait && dut.fetch_line && dut.idem_q_req, "cacheable fetch requests a queued line read");
        @(negedge clk); arrival = 1;
        #1;
        check(dut.mem_can_issue && !dut.idem_q_req, "line fetch leaves the single port free and waits for the write");
        @(posedge clk); #1;
        check(dut.mem_op_pending && dut.fetch_wait, "write issues while the line fetch is pending");
        @(negedge clk); arrival = 0;
        #1;
        check(dut.idem_q_req, "line fetch request resumes after the write is issued");

        if (errors) $fatal(1, "%0d/%0d fetch-order checks failed", errors, checks);
        $display("PASS: write-buffer/fetch ordering (%0d checks)", checks);
        $finish;
    end
endmodule
