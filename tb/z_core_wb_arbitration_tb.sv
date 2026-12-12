module z_core_wb_arbitration_tb;
    reg clk = 0, rstn = 0;
    always #5 clk = ~clk;
    z_core_control_u #(.MSHR_EN(0), .INST_CACHE_DEPTH(16), .DATA_CACHE_DEPTH(16)) dut (
        .clk(clk), .rstn(rstn), .m_axil_awready(1'b0), .m_axil_wready(1'b0),
        .m_axil_bresp(2'b0), .m_axil_bvalid(1'b0), .m_axil_arready(1'b0),
        .m_axil_rdata(32'b0), .m_axil_rresp(2'b0), .m_axil_rvalid(1'b0),
        .meip(1'b0), .mtip(1'b0), .msip(1'b0)
    );
    reg mem_valid = 0, is_load = 0, cache_hit = 0, wb_arrival = 0;
    reg bus_busy = 0, bus_ready = 0, refill = 0;
    reg beat = 0;
    reg [1:0] beat_idx = 0;
    reg [31:0] cache_word = 'hdeadbeef, bus_word = 'h100561e4;
    reg [31:0] address = 'h138;
    reg [2:0] width = 2;
    integer checks = 0, errors = 0;

    task check;
        input condition;
        input [639:0] label_text;
        begin
            checks = checks + 1;
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL: %0s (WB valid=%b result=%h cache_q=%b)",
                         label_text, dut.mem_wb_valid, dut.mem_wb_fwd_result, dut.data_cache_hit_q);
            end
        end
    endtask

    task reset_case;
        begin
            @(negedge clk);
            rstn = 0; mem_valid = 0; is_load = 0; cache_hit = 0;
            wb_arrival = 0; bus_busy = 0; bus_ready = 0; refill = 0; beat = 0;
            address = 'h138; width = 2;
            repeat (2) @(negedge clk);
            rstn = 1;
            repeat (20) @(negedge clk);
        end
    endtask

    initial begin
        force dut.id_ex_valid = 0;
        force dut.if_id_valid = 0;
        force dut.fetch_wait = 0;
        force dut.mem_busy = bus_busy;
        force dut.mem_wr_out = 1'b0;
        force dut.mem_ready = bus_ready;
        force dut.mem_rdata = bus_word;
        force dut.mem_rvalid = beat;
        force dut.mem_rbeat = beat_idx;
        force dut.data_cache_cache_hit = cache_hit;
        force dut.data_cache_data_out = cache_word;
        force dut.data_cache_request_refill = refill;
        force dut.data_cache_dirty_writeback_enabled = 0;
        force dut.drain_wb = 0;
        force dut.wb_out_valid = wb_arrival;
        force dut.wb_out_data = {96'h0, 32'h12345678};
        force dut.wb_out_address = 32'h200;
        force dut.ex_mem_valid = mem_valid;
        force dut.ex_mem_is_load = is_load;
        force dut.ex_mem_is_store = 0;
        force dut.ex_mem_reg_write = 1;
        force dut.ex_mem_retire = mem_valid;
        force dut.ex_mem_rd = 5'd10;
        force dut.ex_mem_funct3 = width;
        force dut.ex_mem_alu_result = address;

        reset_case();
        mem_valid = 1; is_load = 1; cache_hit = 1; wb_arrival = 1;
        #1;
        check(dut.data_cache_hit_comb && dut.mem_can_issue, "cache hit overlaps immediate buffer issue");
        @(posedge clk); #1;
        check(dut.mem_op_pending && dut.mem_op_is_write_buffer_r, "background write issued");
        check(dut.mem_wb_valid && dut.mem_wb_fwd_result == 'hdeadbeef,
              "cache-hit data survives immediate buffer issue");
        @(negedge clk); mem_valid = 0; cache_hit = 0; wb_arrival = 0;
        @(posedge clk); #1;
        check(dut.reg_file.reg_r10_q == 'hdeadbeef, "immediate-overlap load writes correct register data");

        reset_case();
        wb_arrival = 1; bus_busy = 1;
        @(posedge clk); #1;
        check(dut.wb_issue_valid && !dut.mem_op_pending, "buffer output waits for busy bus");
        @(negedge clk);
        wb_arrival = 0; bus_busy = 0; mem_valid = 1; is_load = 1; cache_hit = 1;
        address = 'h13b; width = 3'b100;
        @(posedge clk); #1;
        check(dut.mem_op_pending && !dut.wb_issue_valid, "queued buffer output issued");
        check(dut.mem_wb_valid && dut.mem_wb_fwd_result == 'hde,
              "LBU cache-hit data survives queued buffer issue");
        @(negedge clk); mem_valid = 0; cache_hit = 0;
        @(posedge clk); #1;
        check(dut.reg_file.reg_r10_q == 'hde, "queued-overlap LBU writes correct register data");

        reset_case();
        wb_arrival = 1;
        @(posedge clk); #1;
        @(negedge clk);
        wb_arrival = 0; mem_valid = 1; is_load = 1; bus_ready = 1;
        #1;
        check(dut.ex_stall, "cache miss remains stalled at background-write response");
        check(!dut.ex_mem_load_completing, "write response does not complete unrelated load");
        check(!dut.ex_mem_fwd_ok, "write response does not bypass stale bus data as a load");
        @(posedge clk); #1;
        check(!dut.mem_wb_valid && !dut.mem_wb_retire, "write response does not retire stalled load");
        @(negedge clk); bus_ready = 0; refill = 1;
        @(posedge clk); #1;
        check(dut.mem_op_pending && !dut.mem_op_is_write_buffer_r, "load issues after background write completes");
        @(negedge clk); beat = 1; beat_idx = 2'd2; bus_word = 'hcafebabe;
        @(negedge clk); beat = 0; bus_word = 'h0badf00d; bus_ready = 1;
        #1;
        check(dut.ex_mem_load_completing, "actual read response completes load");
        @(posedge clk); #1;
        check(dut.mem_wb_valid && dut.mem_wb_fwd_result == 'hcafebabe, "actual read response supplies load data");
        @(negedge clk); bus_ready = 0; refill = 0; mem_valid = 0;
        @(posedge clk); #1;
        check(dut.reg_file.reg_r10_q == 'hcafebabe, "actual read response reaches register file");

        reset_case();
        wb_arrival = 1;
        @(posedge clk); #1;
        @(negedge clk); wb_arrival = 0; bus_ready = 1; mem_valid = 1; address = 'h76543210;
        @(posedge clk); #1;
        check(dut.mem_wb_valid && dut.mem_wb_fwd_result == 'h76543210,
              "ALU instruction can advance when background write completes");

        if (errors) $fatal(1, "%0d/%0d arbitration checks failed", errors, checks);
        $display("PASS: write-buffer arbitration (%0d checks)", checks);
        $finish;
    end
endmodule
