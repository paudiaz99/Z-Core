




module z_core_wb_forward_tb;
    reg clk = 0, rstn = 0;
    always #5 clk = ~clk;
    z_core_control_u #(.INST_CACHE_DEPTH(16), .DATA_CACHE_DEPTH(16)) dut (
        .clk(clk), .rstn(rstn), .m_axil_awready(1'b0), .m_axil_wready(1'b0),
        .m_axil_bresp(2'b0), .m_axil_bvalid(1'b0), .m_axil_arready(1'b0),
        .m_axil_rdata(32'b0), .m_axil_rresp(2'b0), .m_axil_rvalid(1'b0),
        .meip(1'b0), .mtip(1'b0), .msip(1'b0)
    );
    reg [31:0] mem_addr = 0, enqueue_addr = 0, enqueue_data = 0;
    reg [2:0] funct3 = 2;
    reg is_load = 0, enqueue = 0, mem_valid = 0, blocked = 0;
    integer checks = 0;

    task check_wb;
        input [31:0] expected;
        begin
            #1;
            if (dut.mem_wb_valid !== 1'b1 || dut.mem_wb_rd !== 5'd10 ||
                dut.mem_wb_fwd_result !== expected || dut.fwd_rs1_data !== expected ||
                dut.fwd_rs2_data !== expected)
                $fatal(1, "WB/bypass mismatch: got %h expected %h", dut.mem_wb_fwd_result, expected);
            checks = checks + 1;
        end
    endtask

    task load_case;
        input [2:0] width;
        input [1:0] offset;
        input [31:0] expected;
        begin
            @(negedge clk);
            mem_valid = 1; is_load = 1; funct3 = width;
            mem_addr = 32'h00000138 + offset;
            #1;
            if (dut.load_forward_use !== 1'b1)
                $fatal(1, "Buffer lookup missed width=%b offset=%d", width, offset);
            @(posedge clk); #1;
            @(negedge clk);
            is_load = 0; mem_addr = 'h12345678;
            check_wb(expected);
            @(posedge clk); #1;
            if (dut.reg_file.reg_r10_q !== expected)
                $fatal(1, "Register write mismatch: got %h expected %h", dut.reg_file.reg_r10_q, expected);
        end
    endtask

    initial begin
        repeat (2) @(negedge clk);


        force dut.mem_stall = blocked;
        force dut.ex_stall = blocked;
        force dut.mem_op_pending = 0;
        force dut.mem_ready = 0;
        force dut.fetch_wait = 0;
        force dut.data_cache_cache_hit = 0;
        force dut.drain_wb = 0;
        force dut.wb_out_valid = 0;
        force dut.wb_issue_valid = 0;
        force dut.id_ex_valid = 0;
        force dut.ex_mem_valid = mem_valid;
        force dut.ex_mem_is_store = 0;
        force dut.ex_mem_is_load = is_load;
        force dut.ex_mem_reg_write = 1;
        force dut.ex_mem_rd = 5'd10;
        force dut.ex_mem_funct3 = funct3;
        force dut.ex_mem_alu_result = mem_addr;
        force dut.id_ex_rs1_addr = 5'd10;
        force dut.id_ex_rs2_addr = 5'd10;
        force dut.ex_mem_fwd_ok = 0;
        force dut.data_cache_dirty_writeback_enabled = enqueue;
        force dut.data_cache_dirty_writeback_addr = enqueue_addr;
        force dut.data_cache_dirty_writeback_data = enqueue_data;
        rstn = 1;
        repeat (20) @(negedge clk);
        enqueue = 1; enqueue_addr = 'h00000138; enqueue_data = 'h80fe7f01;
        @(negedge clk);
        enqueue_addr = 'h0000013c; enqueue_data = 'hdeadbeef;
        @(negedge clk); enqueue = 0;

        load_case(3'b010, 0, 'h80fe7f01);
        load_case(3'b000, 0, 'h00000001);
        load_case(3'b000, 1, 'h0000007f);
        load_case(3'b000, 2, 'hfffffffe);
        load_case(3'b000, 3, 'hffffff80);
        load_case(3'b100, 0, 'h00000001);
        load_case(3'b100, 1, 'h0000007f);
        load_case(3'b100, 2, 'h000000fe);
        load_case(3'b100, 3, 'h00000080);
        load_case(3'b001, 0, 'h00007f01);
        load_case(3'b001, 2, 'hffff80fe);
        load_case(3'b101, 0, 'h00007f01);
        load_case(3'b101, 2, 'h000080fe);


        @(negedge clk); is_load = 0; mem_addr = 'h12345678;
        @(posedge clk); #1;
        @(negedge clk); is_load = 1; funct3 = 2; mem_addr = 'h00000138;
        check_wb('h12345678);
        @(posedge clk); #1;
        if (dut.reg_file.reg_r10_q !== 'h12345678) $fatal(1, "Younger load corrupted older ALU result");

        @(negedge clk); mem_addr = 'h0000013c;
        check_wb('h80fe7f01);
        @(posedge clk); #1;
        if (dut.reg_file.reg_r10_q !== 'h80fe7f01) $fatal(1, "Consecutive load corruption");
        @(negedge clk); is_load = 0; mem_addr = 0;
        check_wb('hdeadbeef);
        @(posedge clk); #1;
        if (dut.reg_file.reg_r10_q !== 'hdeadbeef) $fatal(1, "Last forwarded load lost");


        @(negedge clk); blocked = 1; is_load = 1; mem_addr = 'h00000138;
        @(posedge clk); #1;
        if (dut.mem_wb_valid !== 0) $fatal(1, "Stalled load retired");
        @(negedge clk); blocked = 0;
        @(posedge clk); #1;
        @(negedge clk); is_load = 0;
        check_wb('h80fe7f01);
        mem_valid = 0; is_load = 1;
        #1;
        if (dut.load_forward_use !== 0) $fatal(1, "Invalid MEM instruction forwarded");
        $display("PASS: buffer load forwarding (%0d WB/bypass checks)", checks);
        $finish;
    end
endmodule
