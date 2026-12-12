/*
Copyright (c) 2025-2026 Pau Díaz Cuesta

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/

`timescale 1ns/1ps
module z_core_mshr_tb;
    reg clk = 0, rstn = 0;
    always #5 clk = ~clk;
    reg         alloc_valid = 0, alloc_store = 0, alloc_icache_hit = 0, alloc_user = 0;
    reg  [31:0] alloc_addr = 0, alloc_wdata = 0;
    reg  [4:0]  alloc_rd = 0;
    reg  [2:0]  alloc_funct3 = 2;
    reg  [3:0]  alloc_wstrb = 0;
    wire        alloc_ready, alloc_war;
    wire [3:0]  alloc_tag;
    wire        rd_req;
    wire [31:0] rd_addr;
    wire [1:0]  rd_slot;
    reg         rd_gnt = 0;
    reg         fill_valid = 0, fill_last = 0;
    reg  [1:0]  fill_slot = 0, fill_beat = 0;
    reg  [31:0] fill_data = 0;
    wire        svc_valid, svc_dirty;
    wire [1:0]  svc_pick;
    reg  [1:0]  svc_sel = 0;
    reg         svc_done = 0;
    wire [31:0] svc_addr, pick_addr;
    wire [127:0] svc_line;
    reg         complete_ready = 0;
    wire        complete_valid, complete_icache_hit, complete_user;
    wire [3:0]  complete_tag;
    wire [4:0]  complete_rd;
    wire [31:0] complete_value;
    wire        empty, cand_wait;
    wire [4:0]  loads;
    wire [2:0]  lines, data_wait;
    reg         write_valid = 0;
    reg  [4:0]  write_rd = 0, rs1 = 0, rs2 = 0;
    wire        rs1_pending, rs2_pending, complete_write;
    integer checks = 0, errors = 0;

    z_core_mshr dut(.*);
    z_core_scoreboard scoreboard(
        .clk(clk), .rstn(rstn),
        .set_valid(alloc_valid && alloc_ready && !alloc_store), .set_rd(alloc_rd), .set_tag(alloc_tag),
        .write_valid(write_valid), .write_rd(write_rd),
        .complete_valid(complete_valid && complete_ready), .complete_rd(complete_rd),
        .complete_tag(complete_tag), .complete_write(complete_write),
        .rs1(rs1), .rs2(rs2), .rs1_pending(rs1_pending), .rs2_pending(rs2_pending));

    task check(input cond, input [1023:0] msg);
        begin
            checks = checks + 1;
            if (cond !== 1'b1) begin errors = errors + 1; $display("[FAIL] %0s (t=%0t)", msg, $time); end
        end
    endtask
    task put_load(input [31:0] addr, input [4:0] rd, input [2:0] f3, input expect_ok);
        begin
            @(negedge clk); alloc_valid = 1; alloc_store = 0; alloc_addr = addr; alloc_rd = rd; alloc_funct3 = f3;
            #1; check(alloc_ready == expect_ok, "load allocation accepted or refused as expected");
            @(posedge clk); #1; alloc_valid = 0;
        end
    endtask
    task put_store(input [31:0] addr, input [31:0] wdata, input [3:0] strb, input expect_ok);
        begin
            @(negedge clk); alloc_valid = 1; alloc_store = 1; alloc_addr = addr; alloc_wdata = wdata; alloc_wstrb = strb;
            #1; check(alloc_ready == expect_ok, "store accepted or refused as expected");
            @(posedge clk); #1; alloc_valid = 0; alloc_store = 0;
        end
    endtask
    task grant(output [1:0] slot, output [31:0] line);
        integer w;
        begin
            w = 0;
            @(negedge clk);
            while (!rd_req && w < 5) begin @(negedge clk); w = w + 1; end
            check(rd_req, "a waiting entry requests its line read");
            slot = rd_slot; line = rd_addr;
            rd_gnt = 1;
            @(posedge clk); #1; rd_gnt = 0;
        end
    endtask
    task beats(input [1:0] slot, input [127:0] ln);
        integer b;
        begin
            for (b = 0; b < 4; b = b + 1) begin
                @(negedge clk); fill_valid = 1; fill_slot = slot; fill_beat = b; fill_last = (b == 3);
                fill_data = ln[32*b +: 32];
                @(posedge clk); #1; fill_valid = 0; fill_last = 0;
            end
        end
    endtask
    task install(input [1:0] sel);
        begin
            @(negedge clk); svc_sel = sel; svc_done = 1;
            @(posedge clk); #1; svc_done = 0;
        end
    endtask
    task take(input [4:0] rd, input [31:0] value, input expected_write);
        begin
            @(negedge clk);
            check(complete_valid, "a load of an arrived line is ready to complete");
            check(complete_rd == rd, "expected load completes");
            check(complete_value == value, "completion selects and extends the requested bytes");
            if (complete_rd != rd || complete_value != value)
                $display("       got rd=%0d value=%h, expected rd=%0d value=%h", complete_rd, complete_value, rd, value);
            complete_ready = 1;
            #1; check(complete_write == expected_write, "only the current register owner writes back");
            @(posedge clk); #1; complete_ready = 0;
        end
    endtask
    task reset_all;
        begin
            @(negedge clk); rstn = 0;
            alloc_valid = 0; fill_valid = 0; complete_ready = 0; write_valid = 0; rd_gnt = 0; svc_done = 0;
            repeat (2) @(negedge clk); rstn = 1; #1;
        end
    endtask

    reg [1:0]  e0, e1, e2;
    reg [31:0] l0, l1, l2;
    initial begin
        reset_all();
        check(empty && alloc_ready && !rd_req && !svc_valid && !complete_valid, "reset empties the MSHR");

        alloc_icache_hit = 1; alloc_user = 1;
        put_load('h1001, 1, 3'b000, 1);
        alloc_icache_hit = 0; alloc_user = 0;
        put_load('h1004, 2, 3'b010, 1);
        put_load('h100e, 3, 3'b101, 1);
        put_load('h1008, 4, 3'b001, 1);
        check(lines == 1 && loads == 4, "four loads of one line take one entry");
        put_load('h1000, 5, 3'b010, 0);
        rs1 = 5; #1; check(!rs1_pending, "refused load does not mark its register");
        put_load('h2008, 6, 3'b010, 1);
        check(lines == 2 && loads == 5, "second line takes a second entry");
        rs1 = 1; rs2 = 6; #1; check(rs1_pending && rs2_pending, "decode sees pending destinations");

        grant(e0, l0);
        check(l0 == 'h1000, "first entry requests line 0x1000");
        grant(e1, l1);
        check(l1 == 'h2000 && e1 != e0, "second entry requests line 0x2000");
        @(negedge clk); check(!rd_req, "no read request without a waiting entry");
        beats(e1, {32'h3, 32'h45454545, 32'h1, 32'h0});
        check(svc_valid && svc_pick == e1, "arrived line is offered to the installer");
        check(pick_addr == 'h2000, "the offered entry's line is presented for the installer's start");
        take(6, 32'h45454545, 1);
        beats(e0, {32'hfedc1234, 32'h0000_80ff, 32'h8899aabb, 32'h1122f380});
        check(complete_icache_hit && complete_user, "completion keeps fetch and privilege attributes");
        write_valid = 1; write_rd = 1;
        @(posedge clk); #1; write_valid = 0;
        take(1, 32'hfffffff3, 0);
        take(2, 32'h8899aabb, 1);
        take(3, 32'h0000fedc, 1);
        take(4, 32'hffff80ff, 1);
        install(e1); install(e0);
        @(negedge clk); check(empty && loads == 0, "installed entries with no loads are freed");

        put_store('h3004, 32'hAABB_0000, 4'b1100, 1);
        put_load('h3004, 7, 3'b010, 1);
        grant(e2, l2);
        check(l2 == 'h3000, "store-allocated entry requests its line");
        beats(e2, {32'h4444_4444, 32'h3333_3333, 32'h2222_2222, 32'h1111_1111});
        take(7, 32'hAABB_2222, 1);
        @(negedge clk); svc_sel = e2; #1;
        check(svc_dirty && svc_line == {32'h4444_4444, 32'h3333_3333, 32'hAABB_2222, 32'h1111_1111},
              "installer sees the merged line, dirty");
        install(e2);
        @(negedge clk); check(empty, "store entry freed after install");

        put_load('h4000, 8, 3'b010, 1);
        @(negedge clk); alloc_valid = 1; alloc_store = 1; alloc_addr = 'h4000; alloc_wdata = 32'h99; alloc_wstrb = 4'hF;
        #1; check(!alloc_ready && alloc_war, "store to a line with an older pending load waits");
        @(posedge clk); #1; alloc_valid = 0; alloc_store = 0;
        grant(e0, l0);
        beats(e0, {96'b0, 32'h1234});
        take(8, 32'h1234, 1);
        put_store('h4000, 32'h99, 4'hF, 1);
        @(negedge clk); svc_sel = e0; #1;
        check(svc_dirty && svc_line[31:0] == 32'h99, "store merged into the arrived line");
        install(e0);

        put_load('h5000, 9, 3'b010, 1);
        grant(e0, l0);
        @(negedge clk); fill_valid = 1; fill_slot = e0; fill_beat = 0; fill_last = 0; fill_data = 32'h5;
        alloc_valid = 0;
        @(posedge clk); #1; fill_valid = 0;
        @(negedge clk); fill_valid = 1; fill_beat = 1; fill_data = 32'h6;
        @(posedge clk); #1; fill_valid = 0;
        @(negedge clk); fill_valid = 1; fill_beat = 2; fill_data = 32'h7;
        @(posedge clk); #1; fill_valid = 0;
        @(negedge clk); fill_valid = 1; fill_beat = 3; fill_last = 1; fill_data = 32'h8;
        alloc_valid = 1; alloc_store = 0; alloc_addr = 'h500c; alloc_rd = 10; alloc_funct3 = 3'b010;
        #1; check(alloc_ready, "load merges on the last-beat edge");
        @(posedge clk); #1; fill_valid = 0; fill_last = 0; alloc_valid = 0;
        take(9, 32'h5, 1);
        take(10, 32'h8, 1);
        install(e0);

        put_load('h6000, 11, 3'b010, 1);
        put_load('h6004, 11, 3'b010, 1);
        grant(e0, l0);
        beats(e0, {64'b0, 32'h22, 32'h11});
        take(11, 32'h11, 0);
        take(11, 32'h22, 1);
        install(e0);
        put_load('h7000, 0, 3'b100, 1);
        rs1 = 0; #1; check(!rs1_pending, "x0 is never pending");
        grant(e0, l0); beats(e0, {4{32'hffffff80}});
        take(0, 'h80, 0);
        install(e0);
        @(negedge clk); check(empty, "all entries free at the end");
        reset_all();
        check(empty && !svc_valid && !complete_valid && !rd_req, "reset clears in-flight state");
        if (errors) $fatal(1, "MSHR/scoreboard: %0d failures of %0d checks", errors, checks);
        $display("PASS: MSHR and scoreboard (%0d checks)", checks);
        $finish;
    end
    initial begin #200000; $fatal(1, "MSHR test timeout"); end
endmodule
