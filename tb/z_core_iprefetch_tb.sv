`timescale 1ns/1ps
module z_core_iprefetch_tb;
    reg clk = 0, rstn = 0;
    always #5 clk = ~clk;

    integer checks = 0, errors = 0;
    task check(input cond, input [1023:0] msg);
        begin
            checks = checks + 1;
            if (!cond) begin errors = errors + 1; $display("  [FAIL] %0s (t=%0t)", msg, $time); end
        end
    endtask

    reg         enable = 1, line_enter = 0, grant = 0, cancel = 0;
    reg  [31:0] line_addr = 0;
    wire [31:0] probe_addr, req_addr;
    wire        req;

    reg [31:0] present [0:7];
    integer np = 0, k;
    reg probe_hit = 0;
    reg next_cacheable;
    always @(posedge clk) begin
        probe_hit <= 0;
        for (k = 0; k < np; k = k + 1) if (present[k] == {probe_addr[31:4], 4'b0}) probe_hit <= 1;
    end
    always @* next_cacheable = probe_addr < 32'h1000;

    z_core_iprefetch dut (
        .clk(clk), .rstn(rstn), .enable(enable),
        .line_enter(line_enter), .line_addr(line_addr),
        .probe_addr(probe_addr), .probe_hit(probe_hit),
        .next_cacheable(next_cacheable),
        .req(req), .req_addr(req_addr), .grant(grant), .cancel(cancel)
    );

    task enter(input [31:0] a);
        begin
            @(negedge clk); line_enter = 1; line_addr = a;
            @(negedge clk); line_enter = 0;
        end
    endtask
    task wait_cycles(input integer n); repeat (n) @(negedge clk); endtask

    initial begin
        repeat (3) @(negedge clk); rstn = 1; @(negedge clk);

        enter(32'h100);
        wait_cycles(3);
        check(req === 1'b1 && req_addr === 32'h110, "absent next line is requested");
        check(probe_addr === 32'h110, "probe looks at the next line");

        @(negedge clk); grant = 1; @(negedge clk); grant = 0;
        check(req === 1'b0, "grant clears the request");
        wait_cycles(3);
        check(req === 1'b0, "no re-request after grant without a new line");

        present[0] = 32'h210; np = 1;
        enter(32'h200);
        wait_cycles(4);
        check(req === 1'b0, "present next line is not requested");

        enter(32'hFF0);
        wait_cycles(4);
        check(req === 1'b0, "uncacheable next line is not requested");

        enter(32'h300);
        wait_cycles(3);
        check(req === 1'b1 && req_addr === 32'h310, "request for 0x310");
        enter(32'h400);
        wait_cycles(3);
        check(req === 1'b1 && req_addr === 32'h410, "newer line replaces the ungranted request");

        present[1] = 32'h410; np = 2;
        wait_cycles(3);
        check(req === 1'b0, "request withdrawn once the line is present");

        enter(32'h500);
        wait_cycles(3);
        check(req === 1'b1, "request for 0x510");
        @(negedge clk); cancel = 1; @(negedge clk); cancel = 0;
        check(req === 1'b0, "cancel drops the request");
        wait_cycles(3);
        check(req === 1'b0, "cancelled request stays dropped");

        enable = 0;
        enter(32'h600);
        wait_cycles(4);
        check(req === 1'b0, "disabled prefetcher never requests");
        enable = 1;

        @(negedge clk); line_enter = 1; line_addr = 32'h700;
        #1 check(probe_addr === 32'h710, "probe presented in the line_enter cycle");
        @(negedge clk); line_enter = 0;
        #1 check(req === 1'b0, "no request before the probe result is used");
        @(negedge clk);
        #1 check(req === 1'b1 && req_addr === 32'h710, "request two cycles after line_enter");

        enter(32'h704);
        #1 check(req === 1'b1 && req_addr === 32'h710, "same candidate keeps its request");

        if (errors == 0) $display("PASS: i-prefetch requester (%0d checks)", checks);
        else $display("SOME TESTS FAILED: %0d of %0d checks", errors, checks);
        $finish;
    end
    initial begin #100000; $display("TIMEOUT"); $finish; end
endmodule
