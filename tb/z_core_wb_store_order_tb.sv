module z_core_wb_store_order_tb;
    reg clk = 0, rstn = 0;
    always #5 clk = ~clk;
    z_core_control_u #(.MSHR_EN(0), .INST_CACHE_DEPTH(16), .DATA_CACHE_DEPTH(16)) dut (
        .clk(clk), .rstn(rstn), .m_axil_awready(1'b0), .m_axil_wready(1'b0),
        .m_axil_bresp(2'b0), .m_axil_bvalid(1'b0), .m_axil_arready(1'b0),
        .m_axil_rdata(32'b0), .m_axil_rresp(2'b0), .m_axil_rvalid(1'b0),
        .meip(1'b0), .mtip(1'b0), .msip(1'b0)
    );
    reg valid = 0, is_store = 0, sample = 0;
    wire is_load = !is_store;
    reg [31:0] address = 0, store_data = 0;
    reg [2:0] width = 2;
    reg [2:0] drain_hint = 0;
    reg bus_ready = 0, bus_busy = 0;
    reg [31:0] bus_data = 0;
    reg [31:0] ram [0:255];
    reg [31:0] pending_addr, pending_data;
    reg [3:0] pending_strb;
    reg pending_write;
    integer delay_left = 0, i, lane, errors = 0, checks = 0;
    reg [31:0] observed;

    reg bus_rvalid = 0, pending_burst = 0;
    reg [1:0] bus_rbeat = 0;
    reg [127:0] pending_line;
    integer beats_left = 0;
    always @(posedge clk) begin
        if (!rstn) begin
            bus_ready <= 0; bus_busy <= 0; bus_data <= 0; delay_left <= 0;
            bus_rvalid <= 0; beats_left <= 0;
            for (i = 0; i < 256; i = i + 1) ram[i] <= 0;
        end else begin
            bus_ready <= 0;
            bus_rvalid <= 0;
            if (beats_left != 0) begin
                bus_rvalid <= 1;
                bus_rbeat <= 4 - beats_left;
                bus_data <= ram[{pending_addr[9:4], 2'b00} + 4 - beats_left];
                beats_left <= beats_left - 1;
                if (beats_left == 1) delay_left <= -1;
            end else if (delay_left == -1) begin
                delay_left <= 0; bus_ready <= 1; bus_busy <= 0;
            end else if (delay_left != 0) begin
                delay_left <= delay_left - 1;
                if (delay_left == 1) begin
                    if (pending_write) begin
                        if (pending_burst)
                            for (lane = 0; lane < 4; lane = lane + 1)
                                ram[{pending_addr[9:4], 2'b00} + lane] <= pending_line[lane*32 +: 32];
                        else
                            for (lane = 0; lane < 4; lane = lane + 1)
                                if (pending_strb[lane])
                                    ram[pending_addr[9:2]][lane*8 +: 8] <= pending_data[lane*8 +: 8];
                        bus_ready <= 1; bus_busy <= 0;
                    end else if (pending_burst) begin
                        beats_left <= 4;
                    end else begin
                        bus_data <= ram[pending_addr[9:2]];
                        bus_ready <= 1; bus_busy <= 0;
                    end
                end
            end else if (dut.mem_req && !bus_ready) begin
                pending_addr <= dut.mem_addr;
                pending_data <= dut.mem_data_out_r;
                pending_line <= dut.mem_wline_r;
                pending_strb <= dut.mem_wstrb_r;
                pending_write <= dut.mem_wen;
                pending_burst <= dut.mem_burst_r;
                bus_busy <= 1; delay_left <= 3;
            end
        end
    end

    task access_word;
        input write_access;
        input [31:0] addr_in, data_in;
        input [2:0] width_in;
        integer cycles;
        reg complete;
        begin
            @(negedge clk);
            valid = 0; address = addr_in; store_data = data_in;
            width = width_in; is_store = write_access; sample = 1;
            @(negedge clk); sample = 0; valid = 1;
            cycles = 0; complete = 0;
            while (!complete && cycles < 200) begin
                @(posedge clk);
                complete = !dut.ex_stall && !dut.mem_stall;
                cycles = cycles + 1;
            end
            #1;
            if (!complete) $fatal(1, "Memory access timeout at %h", addr_in);
            observed = dut.mem_wb_fwd_result;
            @(negedge clk); valid = 0;
        end
    endtask

    task store_case;
        input [2:0] store_width;
        input [1:0] offset;
        input [31:0] data_in, expected;
        integer drain_cycles;
        begin
            @(negedge clk); rstn = 0; valid = 0; sample = 0; drain_hint = 0;
            repeat (2) @(negedge clk);
            rstn = 1;
            repeat (20) @(negedge clk);
            access_word(1, 'h100, 'h11223344, 2);
            access_word(1, 'h140, 'h55667788, 2);
            access_word(1, 'h180, 'h99aabbcc, 2);
            if (dut.empty_out || ram['h100/4] !== 0)
                $fatal(1, "Test setup did not leave dirty A pending in buffer");
            access_word(1, 'h100 + offset, data_in, store_width);
            access_word(0, 'h100, 0, 2);
            checks = checks + 1;
            if (observed !== expected) begin
                errors = errors + 1;
                $display("FAIL: buffered-word store width=%b offset=%d got=%h expected=%h",
                         store_width, offset, observed, expected);
            end
            access_word(1, 'h1c0, 'h12345678, 2);
            access_word(1, 'h200, 'h87654321, 2);
            drain_hint = 7; drain_cycles = 0;
            while ((!dut.empty_out || dut.wb_out_valid || dut.wb_issue_valid || dut.mem_op_pending)
                   && drain_cycles < 200) begin
                @(negedge clk);
                drain_cycles = drain_cycles + 1;
            end
            if (drain_cycles == 200) $fatal(1, "Buffer drain timeout");
            checks = checks + 1;
            if (ram['h100/4] !== expected) begin
                errors = errors + 1;
                $display("FAIL: final memory width=%b offset=%d got=%h expected=%h",
                         store_width, offset, ram['h100/4], expected);
            end
        end
    endtask

    initial begin
        force dut.id_ex_valid = 0;
        force dut.if_id_valid = 0;
        force dut.fetch_wait = 0;
        force dut.flush = 0;
        force dut.instruction_hit_pred = drain_hint;
        force dut.mem_busy = bus_busy;
        force dut.mem_wr_out = 1'b0;
        force dut.mem_ready = bus_ready;
        force dut.mem_rdata = bus_data;
        force dut.mem_rvalid = bus_rvalid;
        force dut.mem_rbeat = bus_rbeat;
        force dut.ex_mem_valid = valid;
        force dut.ex_mem_is_load = is_load;
        force dut.ex_mem_is_store = is_store;
        force dut.ex_mem_reg_write = is_load;
        force dut.ex_mem_retire = valid;
        force dut.ex_mem_rd = 5'd10;
        force dut.ex_mem_alu_result = address;
        force dut.ex_mem_rs2_data = store_data;
        force dut.ex_mem_funct3 = width;
        force dut.data_cache_addr = address;
        force dut.data_cache.pipeline_enable = sample;

        store_case(0, 0, 'haa, 'h112233aa);
        store_case(0, 1, 'haa, 'h1122aa44);
        store_case(0, 2, 'haa, 'h11aa3344);
        store_case(0, 3, 'haa, 'haa223344);
        store_case(1, 0, 'hbeef, 'h1122beef);
        store_case(1, 2, 'hbeef, 'hbeef3344);
        store_case(2, 0, 'hcafebabe, 'hcafebabe);
        if (errors) $fatal(1, "%0d/%0d buffered-word store checks failed", errors, checks);
        $display("PASS: buffered-word stores (%0d checks)", checks);
        $finish;
    end
endmodule
