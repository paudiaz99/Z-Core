



module z_core_write_buffer_scoreboard_tb;
    reg clk = 0, rstn = 0;
    always #5 clk = ~clk;
    reg wr = 0, rd = 0;
    reg [31:0] addr = 0, data = 0, query = 0;
    wire full, empty, out_valid, forward_valid, address_pending;
    wire [31:0] out_addr, out_data, forward_data;
    wire [3:0] out_strb;

    z_core_write_buffer dut (
        .clk(clk), .rstn(rstn), .write_enable(wr), .read_enable(rd),
        .write_back_addr(addr), .write_back_data(data), .write_back_strb(4'hf),
        .load_address(query), .load_check(1'b1), .full_out(full), .empty_out(empty),
        .wb_out_valid(out_valid), .wb_out_address(out_addr), .wb_out_data(out_data),
        .wb_out_strb(out_strb), .load_forward_valid_out(forward_valid),
        .load_forward_out(forward_data), .address_pending_out(address_pending)
    );

    reg [31:0] model_addr [0:7], model_data [0:7];
    integer count = 0, cycles = 0, seed = 12345, n;
    reg random_wr, random_rd;
    reg [31:0] random_addr, random_data, random_query;

    task cycle;
        input write_en, read_en;
        input [31:0] write_addr, write_data, load_addr;
        reg expected_valid, expected_forward, expected_pending, accepted, bypass, match_any, merged;
        reg [31:0] expected_addr, expected_data, expected_forward_data;
        integer i, j;
        begin
            @(negedge clk);
            wr = write_en; rd = read_en;
            addr = write_addr; data = write_data; query = load_addr;
            match_any = 0;
            for (i = 0; i < count; i = i + 1) if (model_addr[i] == addr) match_any = 1;
            accepted = wr && ((count < 8) || rd || match_any);
            expected_forward = 0;
            expected_forward_data = 0;
            for (i = 0; i < count; i = i + 1)
                if (model_addr[i] == query) begin
                    expected_forward = 1;
                    expected_forward_data = model_data[i];
                end
            expected_pending = expected_forward || (wr && addr == query && ((count < 8) || match_any));
            if (accepted && addr == query) begin
                expected_forward = 1;
                expected_forward_data = data;
            end
            #1;
            if (forward_valid !== expected_forward ||
                (expected_forward && forward_data !== expected_forward_data))
                $fatal(1, "Forward mismatch at cycle %0d", cycles);
            if (address_pending !== expected_pending)
                $fatal(1, "Pending-address mismatch at cycle %0d", cycles);
            rd = !rd;
            #1;
            if (address_pending !== expected_pending)
                $fatal(1, "Pending address depends on drain at cycle %0d", cycles);
            rd = read_en;
            #1;

            bypass = rd && wr && count == 0;
            expected_valid = rd && (count > 0 || wr);
            expected_addr = bypass ? addr : model_addr[0];
            expected_data = bypass ? data : model_data[0];
            if (rd && count > 0) begin
                for (i = 0; i < count - 1; i = i + 1) begin
                    model_addr[i] = model_addr[i+1];
                    model_data[i] = model_data[i+1];
                end
                count = count - 1;
            end
            if (accepted && !bypass) begin
                merged = 0;
                for (i = 0; i < count; i = i + 1)
                    if (model_addr[i] == addr) begin model_data[i] = data; merged = 1; end
                if (!merged) begin
                    model_addr[count] = addr;
                    model_data[count] = data;
                    count = count + 1;
                end
            end
            @(posedge clk); #1;
            if (out_valid !== expected_valid ||
                (expected_valid && (out_addr !== expected_addr ||
                                    out_data !== expected_data || out_strb !== 4'hf)))
                $fatal(1, "Drain mismatch at cycle %0d", cycles);
            if (empty !== (count == 0) || full !== (count == 8) || dut.elem_count !== count)
                $fatal(1, "Count mismatch at cycle %0d: got %0d expected %0d", cycles, dut.elem_count, count);
            for (i = 0; i < 8; i = i + 1)
                for (j = i + 1; j < 8; j = j + 1)
                    if (dut.write_buffer_valid[i] && dut.write_buffer_valid[j] &&
                        dut.write_buffer_address[i] == dut.write_buffer_address[j])
                        $fatal(1, "Two entries for line %h at cycle %0d", dut.write_buffer_address[i], cycles);
            cycles = cycles + 1;
        end
    endtask

    initial begin
        repeat (2) @(negedge clk);
        rstn = 1;
        cycle(1, 0, 'h1000, 1, 'h1000);
        cycle(1, 0, 'h1004, 2, 'h1004);
        cycle(1, 1, 'h1004, 3, 'h1004);
        cycle(0, 1, 0, 0, 'h1004);
        cycle(1, 1, 'h1000, 4, 'h1000);
        cycle(1, 0, 'h1000, 5, 'h1000);
        cycle(1, 1, 'h1000, 6, 'h1000);
        cycle(0, 1, 0, 0, 'h1000);
        for (n = 0; n < 8; n = n + 1)
            cycle(1, 0, 'h1000 + 4*n, n, 'h1000);
        cycle(1, 0, 'h2000, 99, 'h2000);
        cycle(1, 0, 'h101c, 100, 'h101c);
        cycle(1, 1, 'h101c, 101, 'h101c);
        for (n = 0; n < 5000; n = n + 1) begin
            random_wr = $random(seed);
            random_rd = $random(seed);
            random_addr = 'h1000 + 4*($random(seed) & 15);
            if (count > 0 && ($random(seed) & 3) == 0)
                random_addr = model_addr[($random(seed) & 32'h7fffffff) % count];
            random_data = $random(seed);
            random_query = ($random(seed) & 1) ? random_addr : 'h1000 + 4*($random(seed) & 15);
            cycle(random_wr, random_rd, random_addr, random_data, random_query);
        end
        while (count > 0) cycle(0, 1, 0, 0, 0);
        cycle(0, 1, 0, 0, 0);
        $display("PASS: write buffer (%0d scoreboard cycles)", cycles);
        $finish;
    end
endmodule
