`timescale 1ns/1ns
module z_core_geometry_tb;
    wire [2:0] awid, bid, arid, rid;
    reg clk = 0, rstn = 0;
    always #5 clk = ~clk;

    integer checks = 0, errors = 0;
    task check(input cond, input [1023:0] msg);
        begin
            checks = checks + 1;
            if (!cond) begin errors = errors + 1; $display("  [FAIL] %0s", msg); end
            else $display("  [PASS] %0s", msg);
        end
    endtask

    wire [31:0] awaddr, wdata, araddr, rdata;
    wire [2:0]  awprot, arprot;
    wire [7:0]  awlen, arlen;
    wire [3:0]  wstrb;
    wire [1:0]  bresp, rresp;
    wire        awvalid, awready, wvalid, wready, wlast, bvalid, bready;
    wire        arvalid, arready, rvalid, rready, rlast;

    z_core_control_u uut (
        .clk(clk), .rstn(rstn),
        .m_axil_awid(awid), .m_axil_bid(bid), .m_axil_arid(arid), .m_axil_rid(rid),
        .m_axil_awaddr(awaddr), .m_axil_awprot(awprot), .m_axil_awlen(awlen), .m_axil_awvalid(awvalid), .m_axil_awready(awready),
        .m_axil_wdata(wdata), .m_axil_wstrb(wstrb), .m_axil_wlast(wlast), .m_axil_wvalid(wvalid), .m_axil_wready(wready),
        .m_axil_bresp(bresp), .m_axil_bvalid(bvalid), .m_axil_bready(bready),
        .m_axil_araddr(araddr), .m_axil_arprot(arprot), .m_axil_arlen(arlen), .m_axil_arvalid(arvalid), .m_axil_arready(arready),
        .m_axil_rdata(rdata), .m_axil_rresp(rresp), .m_axil_rlast(rlast), .m_axil_rvalid(rvalid), .m_axil_rready(rready),
        .meip(1'b0), .mtip(1'b0), .msip(1'b0)
    );

    axil_ram #(.ADDR_WIDTH(16)) u_axil_ram (
        .clk(clk), .rstn(rstn),
        .s_axil_awid(awid), .s_axil_bid(bid), .s_axil_arid(arid), .s_axil_rid(rid),
        .s_axil_awaddr(awaddr[15:0]), .s_axil_awprot(awprot), .s_axil_awlen(awlen), .s_axil_awvalid(awvalid), .s_axil_awready(awready),
        .s_axil_wdata(wdata), .s_axil_wstrb(wstrb), .s_axil_wlast(wlast), .s_axil_wvalid(wvalid), .s_axil_wready(wready),
        .s_axil_bresp(bresp), .s_axil_bvalid(bvalid), .s_axil_bready(bready),
        .s_axil_araddr(araddr[15:0]), .s_axil_arprot(arprot), .s_axil_arlen(arlen), .s_axil_arvalid(arvalid), .s_axil_arready(arready),
        .s_axil_rdata(rdata), .s_axil_rresp(rresp), .s_axil_rlast(rlast), .s_axil_rvalid(rvalid), .s_axil_rready(rready)
    );

    integer ar_total = 0, ar_burst = 0, ar_code0 = 0, ar_data = 0;
    always @(posedge clk) if (arvalid && arready) begin
        ar_total = ar_total + 1;
        if (arlen == 8'd3) ar_burst = ar_burst + 1;
        if (araddr[31:4] == 28'h0) ar_code0 = ar_code0 + 1;
        if (araddr[31:4] == 28'h800) ar_data = ar_data + 1;
    end

    function automatic [31:0] enc_i(input [6:0] op, input [2:0] f3, input [4:0] rd, input [4:0] rs1, input integer imm);
        enc_i = {imm[11:0], rs1, f3, rd, op};
    endfunction

    integer k;
    initial begin
        check(uut.instr_cache.SETS == 1024, "I-cache: 1024 sets");
        check(uut.instr_cache.WAYS == 2, "I-cache: 2 ways");
        check(uut.instr_cache.LINE_WORDS == 4, "I-cache: 16-byte lines");
        check(uut.instr_cache.SETS * uut.instr_cache.WAYS * uut.instr_cache.LINE_WORDS * 4 == 32768, "I-cache: 32 KiB");
        check(uut.data_cache.SETS == 1024, "D-cache: 1024 sets");
        check(uut.data_cache.LINE_WORDS == 4, "D-cache: 16-byte lines");
        check(uut.data_cache.SETS * 2 * uut.data_cache.LINE_WORDS * 4 == 32768, "D-cache: 32 KiB (2 ways)");

        for (k = 0; k < 64; k = k + 1) u_axil_ram.mem[k] = 32'h00000013;
        u_axil_ram.mem[0] = {20'h00008, 5'd1, 7'h37};
        u_axil_ram.mem[1] = enc_i(7'h13, 0, 2, 0, 7);
        u_axil_ram.mem[2] = {7'b0, 5'd2, 5'd1, 3'b010, 5'd4, 7'h23};
        u_axil_ram.mem[3] = enc_i(7'h03, 3'b010, 3, 1, 4);
        u_axil_ram.mem[4] = enc_i(7'h03, 3'b010, 5, 1, 12);
        u_axil_ram.mem[5] = enc_i(7'h13, 0, 4, 3, 1);
        u_axil_ram.mem[6] = 32'h0000006f;
        u_axil_ram.mem[(32'h8000 >> 2) + 3] = 32'h1234_5678;

        repeat (5) @(negedge clk); rstn = 1;
        wait (uut.data_cache_flush_done === 1'b1);
        repeat (400) @(negedge clk);

        check(uut.reg_file.reg_r4_q == 8, "program result through the D-cache");
        check(uut.reg_file.reg_r5_q == 32'h1234_5678, "second word of the refilled line");
        check(ar_code0 == 1, "code line 0x0 read once");
        check(ar_data == 1, "data line 0x8000 read once (store miss refill, then hits)");
        check(ar_total == ar_burst, "every RAM read is an ARLEN=3 line burst");

        if (errors == 0) $display("PASS: shipped cache geometry (%0d checks)", checks);
        else $display("SOME TESTS FAILED: %0d of %0d checks", errors, checks);
        $finish;
    end
    initial begin #2000000; $display("TIMEOUT"); $finish; end
endmodule
