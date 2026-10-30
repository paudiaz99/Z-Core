/*

Copyright (c) 2025 Pau Díaz Cuesta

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

module z_core_fetch_buffer (
    input wire clk,
    input wire rstn,
    input wire [31:0] pc,
    input wire consume,
    input wire [31:0] next_pc,
    input wire flush,
    input wire [31:0] flush_pc,
    output wire [31:0] cache_addr,
    input wire [31:0] cache_addr_d,
    input wire [31:0] cache_data,
    input wire cache_hit,
    input wire fill_valid,
    input wire [31:0] fill_addr,
    input wire [31:0] fill_data,
    output wire valid,
    output wire [31:0] raw_inst,
    output wire compressed,
    output wire access_fault,
    output wire [31:0] fault_addr,
    output wire demand_miss,
    output wire [31:0] demand_addr
);
    reg [31:0] word_addr [0:1];
    reg [31:0] word_data [0:1];
    reg [1:0] word_valid;
    reg lookup_valid;

    wire [31:0] base = {pc[31:2], 2'b00};
    wire [31:0] following = base + 32'd4;
    wire [31:0] future_pc = flush ? flush_pc : consume ? next_pc : pc;
    wire [31:0] future_base = {future_pc[31:2], 2'b00};
    wire [31:0] future_following = future_base + 32'd4;
    reg [31:0] current_data, following_data, keep_data0, keep_data1;
    reg current_valid, following_valid, keep_valid0, keep_valid1;
    integer i;

    always @* begin
        current_data = 0; following_data = 0;
        current_valid = 0; following_valid = 0;
        keep_data0 = 0; keep_data1 = 0;
        keep_valid0 = 0; keep_valid1 = 0;
        for (i = 0; i < 2; i = i + 1) begin
            if (word_valid[i]) begin
                if (word_addr[i] == base) begin current_data = word_data[i]; current_valid = 1; end
                if (word_addr[i] == following) begin following_data = word_data[i]; following_valid = 1; end
                if (word_addr[i] == future_base) begin keep_data0 = word_data[i]; keep_valid0 = 1; end
                if (word_addr[i] == future_following) begin keep_data1 = word_data[i]; keep_valid1 = 1; end
            end
        end
        if (lookup_valid && cache_hit) begin
            if (cache_addr_d == base) begin current_data = cache_data; current_valid = 1; end
            if (cache_addr_d == following) begin following_data = cache_data; following_valid = 1; end
            if (cache_addr_d == future_base) begin keep_data0 = cache_data; keep_valid0 = 1; end
            if (cache_addr_d == future_following) begin keep_data1 = cache_data; keep_valid1 = 1; end
        end
        if (fill_valid) begin
            if (fill_addr == base) begin current_data = fill_data; current_valid = 1; end
            if (fill_addr == following) begin following_data = fill_data; following_valid = 1; end
            if (fill_addr == future_base) begin keep_data0 = fill_data; keep_valid0 = 1; end
            if (fill_addr == future_following) begin keep_data1 = fill_data; keep_valid1 = 1; end
        end
    end

    assign cache_addr = keep_valid0 ? future_following : future_base;
    wire [15:0] first_half = pc[1] ? current_data[31:16] : current_data[15:0];
    assign compressed = first_half[1:0] != 2'b11;
    wire needs_following = !compressed && pc[1];
    wire [31:0] assembled = compressed ? {16'b0, first_half} :
                           pc[1] ? {following_data[15:0], first_half} : current_data;

    // Check both halves before requesting memory.
    wire start_fault, end_fault;
    z_core_pma start_pma (
        .addr(pc), 
        .access_type(2'b00), 
        .access_fault(start_fault),
        .cacheable(), 
        .readable(), 
        .writable(), 
        .executable(), 
        .is_io()
    );
    z_core_pma end_pma (
        .addr(pc + 32'd2), 
        .access_type(2'b00), 
        .access_fault(end_fault),
        .cacheable(), 
        .readable(), 
        .writable(), 
        .executable(), 
        .is_io()
    );
    assign access_fault = start_fault || (current_valid && !compressed && end_fault);
    assign fault_addr = start_fault ? pc : pc + 32'd2;
    assign valid = access_fault || (current_valid && (!needs_following || following_valid));
    assign raw_inst = access_fault ? 32'h00000013 : assembled;
    assign demand_addr = current_valid ? following : base;
    assign demand_miss = !valid && lookup_valid && !cache_hit && cache_addr_d == demand_addr;

    always @(posedge clk) begin
        if (!rstn) begin
            word_valid <= 0;
            lookup_valid <= 0;
            word_addr[0] <= 0; word_addr[1] <= 0;
            word_data[0] <= 0; word_data[1] <= 0;
        end else begin
            lookup_valid <= 1;
            word_addr[0] <= future_base;
            word_addr[1] <= future_following;
            word_data[0] <= keep_data0;
            word_data[1] <= keep_data1;
            word_valid <= flush ? 2'b00 : {keep_valid1, keep_valid0};
        end
    end
endmodule
