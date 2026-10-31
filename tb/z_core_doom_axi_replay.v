module z_core_doom_axi_replay (
    input clk, rstn,
    input awready, wready, bvalid, arready, rvalid,
    input [31:0] rdata,
    output awvalid, wvalid, bready, arvalid, rready,
    output [31:0] awaddr, wdata, araddr,
    output [3:0] strb,
    output [31:0] pc, trap_cause, trap_epc, trap_val,
    output trap, error, done, overlap
);
    `include "doom_replay_symbols.vh"
    z_core_control_u #(.INST_CACHE_DEPTH(8192), .DATA_CACHE_DEPTH(4096)) dut (
        .clk(clk), .rstn(rstn), .m_axil_awready(awready), .m_axil_wready(wready),
        .m_axil_bresp(2'b0), .m_axil_bvalid(bvalid), .m_axil_arready(arready),
        .m_axil_rdata(rdata), .m_axil_rresp(2'b0), .m_axil_rvalid(rvalid),
        .m_axil_awvalid(awvalid), .m_axil_wvalid(wvalid), .m_axil_bready(bready),
        .m_axil_arvalid(arvalid), .m_axil_rready(rready), .m_axil_awaddr(awaddr),
        .m_axil_wdata(wdata), .m_axil_araddr(araddr), .m_axil_wstrb(strb),
        .meip(1'b0), .mtip(1'b0), .msip(1'b0)
    );
    assign pc = dut.PC;
    assign trap = dut.trap_enter_r;
    assign trap_cause = dut.trap_mcause_r;
    assign trap_epc = dut.trap_mepc_r;
    assign trap_val = dut.trap_mtval_r;
    assign error = dut.id_ex_valid && dut.id_ex_pc == ERROR_PC && !dut.ex_stall;
    assign done = dut.id_ex_valid && dut.id_ex_pc == SPRITE_RETURN_PC && !dut.ex_stall;
    assign overlap = dut.fetch_wait && dut.mem_op_pending;
endmodule
