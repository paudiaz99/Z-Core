/*

Copyright (c) 2018 Alex Forencich

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.

*/

// Language: Verilog 2001

/*
 * AXI4-Lite RAM
 */
module axil_ram #
(
    // Width of data bus in bits
    parameter DATA_WIDTH = 32,
    // Width of address bus in bits
    parameter ADDR_WIDTH = 32,
    // Width of wstrb (width of data bus in words)
    parameter STRB_WIDTH = (DATA_WIDTH/8),
    // Extra pipeline register on output
    // Extra pipeline register on output
    parameter PIPELINE_OUTPUT = 0,
    parameter ID_WIDTH = 3
)
(
    input  wire                   clk,
    input  wire                   rstn,

    input  wire [ID_WIDTH-1:0]    s_axil_awid,
    input  wire [ADDR_WIDTH-1:0]  s_axil_awaddr,
    input  wire [2:0]             s_axil_awprot,
    input  wire [7:0]             s_axil_awlen,
    input  wire                   s_axil_awvalid,

    output wire                   s_axil_awready,
    input  wire [DATA_WIDTH-1:0]  s_axil_wdata,
    input  wire [STRB_WIDTH-1:0]  s_axil_wstrb,
    input  wire                   s_axil_wlast,
    input  wire                   s_axil_wvalid,
    output wire                   s_axil_wready,
    output wire [ID_WIDTH-1:0]    s_axil_bid,
    output wire [1:0]             s_axil_bresp,
    output wire                   s_axil_bvalid,
    input  wire                   s_axil_bready,
    input  wire [ID_WIDTH-1:0]    s_axil_arid,
    input  wire [ADDR_WIDTH-1:0]  s_axil_araddr,
    input  wire [2:0]             s_axil_arprot,
    input  wire [7:0]             s_axil_arlen,
    input  wire                   s_axil_arvalid,
    output wire                   s_axil_arready,
    output wire [ID_WIDTH-1:0]    s_axil_rid,
    output wire [DATA_WIDTH-1:0]  s_axil_rdata,
    output wire [1:0]             s_axil_rresp,
    output wire                   s_axil_rlast,
    output wire                   s_axil_rvalid,
    input  wire                   s_axil_rready
);

parameter VALID_ADDR_WIDTH = ADDR_WIDTH - $clog2(STRB_WIDTH);
parameter WORD_WIDTH = STRB_WIDTH;
parameter WORD_SIZE = DATA_WIDTH/WORD_WIDTH;

reg mem_wr_en;
reg mem_rd_en;

reg s_axil_awready_reg = 1'b0, s_axil_awready_next;
reg s_axil_wready_reg = 1'b0, s_axil_wready_next;
reg s_axil_bvalid_reg = 1'b0, s_axil_bvalid_next;
reg s_axil_arready_reg = 1'b0, s_axil_arready_next;
reg [DATA_WIDTH-1:0] s_axil_rdata_reg = {DATA_WIDTH{1'b0}}, s_axil_rdata_next;
reg s_axil_rvalid_reg = 1'b0, s_axil_rvalid_next;
reg [DATA_WIDTH-1:0] s_axil_rdata_pipe_reg = {DATA_WIDTH{1'b0}};
reg s_axil_rvalid_pipe_reg = 1'b0;

reg [7:0] rd_left = 8'd0;
reg [VALID_ADDR_WIDTH-1:0] rd_idx = {VALID_ADDR_WIDTH{1'b0}};
reg s_axil_rlast_reg = 1'b1, s_axil_rlast_pipe_reg = 1'b1;
reg wr_burst_active = 1'b0;
reg wr_burst_aw = 1'b0;
reg [7:0] wr_left = 8'd0;
reg [VALID_ADDR_WIDTH-1:0] wr_idx = {VALID_ADDR_WIDTH{1'b0}};
reg wr_burst_wready = 1'b0;
reg wr_burst_awready = 1'b0;

// (* RAM_STYLE="BLOCK" *)
reg [DATA_WIDTH-1:0] mem[(2**VALID_ADDR_WIDTH)-1:0];

wire [VALID_ADDR_WIDTH-1:0] s_axil_awaddr_valid = s_axil_awaddr >> (ADDR_WIDTH - VALID_ADDR_WIDTH);
wire [VALID_ADDR_WIDTH-1:0] s_axil_araddr_valid = s_axil_araddr >> (ADDR_WIDTH - VALID_ADDR_WIDTH);

assign s_axil_awready = s_axil_awready_reg | wr_burst_awready;
assign s_axil_wready = s_axil_wready_reg | wr_burst_wready;
assign s_axil_rlast = PIPELINE_OUTPUT ? s_axil_rlast_pipe_reg : s_axil_rlast_reg;
assign s_axil_bresp = 2'b00;

reg [ID_WIDTH-1:0] rid_reg = {ID_WIDTH{1'b0}}, rid_pipe_reg = {ID_WIDTH{1'b0}}, bid_reg = {ID_WIDTH{1'b0}};
assign s_axil_bid = bid_reg;
assign s_axil_rid = PIPELINE_OUTPUT ? rid_pipe_reg : rid_reg;
assign s_axil_bvalid = s_axil_bvalid_reg;
assign s_axil_arready = s_axil_arready_reg;
assign s_axil_rdata = PIPELINE_OUTPUT ? s_axil_rdata_pipe_reg : s_axil_rdata_reg;
assign s_axil_rresp = 2'b00;
assign s_axil_rvalid = PIPELINE_OUTPUT ? s_axil_rvalid_pipe_reg : s_axil_rvalid_reg;

integer i, j;

initial begin
    // two nested loops for smaller number of iterations per loop
    // workaround for synthesizer complaints about large loop counts
    for (i = 0; i < 2**VALID_ADDR_WIDTH; i = i + 2**(VALID_ADDR_WIDTH/2)) begin
        for (j = i; j < i + 2**(VALID_ADDR_WIDTH/2); j = j + 1) begin
            mem[j] = 0;
        end
    end


end

always @* begin
    mem_wr_en = 1'b0;

    s_axil_awready_next = 1'b0;
    s_axil_wready_next = 1'b0;
    s_axil_bvalid_next = s_axil_bvalid_reg && !s_axil_bready;

    if (s_axil_awvalid && s_axil_awlen == 8'd0 && !wr_burst_active && !wr_burst_awready &&
        s_axil_wvalid && (!s_axil_bvalid || s_axil_bready) && (!s_axil_awready && !s_axil_wready)) begin
        s_axil_awready_next = 1'b1;
        s_axil_wready_next = 1'b1;
        s_axil_bvalid_next = 1'b1;

        mem_wr_en = 1'b1;
    end
end

always @(posedge clk) begin
    s_axil_awready_reg <= s_axil_awready_next;
    s_axil_wready_reg <= s_axil_wready_next;
    s_axil_bvalid_reg <= s_axil_bvalid_next;
    if (mem_wr_en) bid_reg <= s_axil_awid;

    for (i = 0; i < WORD_WIDTH; i = i + 1) begin
        if (mem_wr_en && s_axil_wstrb[i]) begin
            mem[s_axil_awaddr_valid][WORD_SIZE*i +: WORD_SIZE] <= s_axil_wdata[WORD_SIZE*i +: WORD_SIZE];
        end
    end

    wr_burst_awready <= 1'b0;
    if (!wr_burst_active) begin
        if (wr_burst_awready && s_axil_awvalid) begin
            wr_burst_active <= 1'b1;
            wr_burst_wready <= 1'b1;
            bid_reg <= s_axil_awid;
            wr_idx  <= s_axil_awaddr_valid;
            wr_left <= s_axil_awlen;
        end else if (s_axil_awvalid && s_axil_awlen != 8'd0 && !s_axil_awready_reg &&
                     !s_axil_bvalid && !wr_burst_awready) begin
            wr_burst_awready <= 1'b1;
        end
    end else if (s_axil_wvalid && wr_burst_wready) begin
        for (i = 0; i < WORD_WIDTH; i = i + 1) begin
            if (s_axil_wstrb[i]) begin
                mem[wr_idx][WORD_SIZE*i +: WORD_SIZE] <= s_axil_wdata[WORD_SIZE*i +: WORD_SIZE];
            end
        end
        wr_idx <= wr_idx + 1'b1;
        if (wr_left == 8'd0) begin
            wr_burst_active <= 1'b0;
            wr_burst_wready <= 1'b0;
            s_axil_bvalid_reg <= 1'b1;
        end else begin
            wr_left <= wr_left - 8'd1;
        end
    end

    if (~rstn) begin
        s_axil_awready_reg <= 1'b0;
        s_axil_wready_reg <= 1'b0;
        s_axil_bvalid_reg <= 1'b0;
        wr_burst_active <= 1'b0;
        wr_burst_awready <= 1'b0;
        wr_burst_wready <= 1'b0;
    end
end

always @* begin
    mem_rd_en = 1'b0;

    s_axil_arready_next = 1'b0;
    s_axil_rvalid_next = s_axil_rvalid_reg && !(s_axil_rready || (PIPELINE_OUTPUT && !s_axil_rvalid_pipe_reg));

    if (rd_left != 8'd0) begin
        if (!s_axil_rvalid || s_axil_rready || (PIPELINE_OUTPUT && !s_axil_rvalid_pipe_reg)) begin
            s_axil_rvalid_next = 1'b1;
            mem_rd_en = 1'b1;
        end
    end else if (s_axil_arvalid && (!s_axil_rvalid || s_axil_rready || (PIPELINE_OUTPUT && !s_axil_rvalid_pipe_reg)) && (!s_axil_arready)) begin
        s_axil_arready_next = 1'b1;
        s_axil_rvalid_next = 1'b1;

        mem_rd_en = 1'b1;
    end
end

always @(posedge clk) begin
    s_axil_arready_reg <= s_axil_arready_next;
    s_axil_rvalid_reg <= s_axil_rvalid_next;

    if (mem_rd_en) begin
        if (rd_left != 8'd0) begin
            s_axil_rdata_reg <= mem[rd_idx];
            s_axil_rlast_reg <= (rd_left == 8'd1);
            rd_idx  <= rd_idx + 1'b1;
            rd_left <= rd_left - 8'd1;
        end else begin
            s_axil_rdata_reg <= mem[s_axil_araddr_valid];
            rid_reg <= s_axil_arid;
            s_axil_rlast_reg <= (s_axil_arlen == 8'd0);
            rd_idx  <= s_axil_araddr_valid + 1'b1;
            rd_left <= s_axil_arlen;
        end
    end

    if (!s_axil_rvalid_pipe_reg || s_axil_rready) begin
        s_axil_rdata_pipe_reg <= s_axil_rdata_reg;
        rid_pipe_reg <= rid_reg;
        s_axil_rvalid_pipe_reg <= s_axil_rvalid_reg;
        s_axil_rlast_pipe_reg <= s_axil_rlast_reg;
    end

    if (~rstn) begin
        s_axil_arready_reg <= 1'b0;
        s_axil_rvalid_reg <= 1'b0;
        s_axil_rvalid_pipe_reg <= 1'b0;
        rd_left <= 8'd0;
    end
end

endmodule