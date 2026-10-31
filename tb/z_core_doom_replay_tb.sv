module z_core_doom_replay_tb;
    reg clk=0,rstn=0;
    always #5 clk=~clk;
    `include "doom_replay_symbols.vh"
    z_core_control_u #(.INST_CACHE_DEPTH(8192),.DATA_CACHE_DEPTH(4096)) dut(
        .clk(clk),.rstn(rstn),.m_axil_awready(1'b0),.m_axil_wready(1'b0),
        .m_axil_bresp(2'b0),.m_axil_bvalid(1'b0),.m_axil_arready(1'b0),
        .m_axil_rdata(32'b0),.m_axil_rresp(2'b0),.m_axil_rvalid(1'b0),
        .meip(1'b0),.mtip(1'b0),.msip(1'b0));
    reg [31:0] ram[0:4194303], boot[0:63];
    reg [31:0] wad[0:WAD_WORDS-1];
    reg ready=0,busy=0;
    reg [31:0] rdata=0, addr, data;
    reg [3:0] strb;
    reg wr;
    integer delay_left=0,cycles=0,i,j,latency=6;
    integer error_wait=0;
    initial begin
        if ($value$plusargs("latency=%d",latency)) begin end
        for(i=0;i<4194304;i=i+1) ram[i]=0;
        for(i=0;i<64;i=i+1) boot[i]=32'h00000013;
        $readmemh("ram.hex",ram);
        $readmemh("boot.hex",boot);
        $readmemh("wad.hex",wad);
        force dut.mem_ready=ready;
        force dut.mem_busy=busy;
        force dut.mem_rdata=rdata;
        repeat(3) @(negedge clk);
        rstn=1;
    end
    always @(posedge clk) begin
        if(rstn) begin
            cycles=cycles+1;
            if(dut.fetch_wait && dut.mem_op_pending)
                $fatal(1,"Instruction/data bus ownership overlap PC=%h",dut.PC);
            if(dut.trap_enter_r)
                $fatal(1,"CPU trap cause=%h epc=%h val=%h",dut.trap_mcause_r,dut.trap_mepc_r,dut.trap_mtval_r);
            ready<=0;
            if(delay_left>0) begin
                delay_left<=delay_left-1;
                if(delay_left==1) begin
                    if(wr) begin
                        if(addr>=32'h10000000 && addr<32'h14000000) begin
                            for(j=0;j<4;j=j+1)
                                if(strb[j]) ram[addr[23:2]][j*8+:8]<=data[j*8+:8];
                        end else if(addr==32'h04000000) $write("%c",data[7:0]);
                    end else begin
                        if(addr<256) rdata<=boot[addr[7:2]];
                        else if(addr>=32'h12010000 && addr<32'h12010000+WAD_BYTES) rdata<=wad[(addr-32'h12010000)>>2];
                        else if(addr>=32'h10000000 && addr<32'h14000000) rdata<=ram[addr[23:2]];
                        else if(addr==32'h04000008) rdata<=1;
                        else rdata<=0;
                    end
                    ready<=1;busy<=0;
                end
            end else if(dut.mem_req && !ready) begin
                addr<=dut.mem_addr;data<=dut.mem_data_out_r;strb<=dut.mem_wstrb_r;wr<=dut.mem_wen;
                delay_left<=latency;busy<=1;
            end
            if(cycles%1000000==0) $display("\ncycles=%0d PC=%h",cycles,dut.PC);
            if(dut.id_ex_valid && dut.id_ex_pc==ERROR_PC && !dut.ex_stall) begin
                $display("\nI_Error entered, a0=%h a1=%h a2=%h",dut.reg_file.reg_r10_q,dut.reg_file.reg_r11_q,dut.reg_file.reg_r12_q);
                error_wait<=10000;
            end else if(error_wait>0) begin
                error_wait<=error_wait-1;
                if(error_wait==1) $fatal(1,"DOOM error in startup replay");
            end
            if(dut.id_ex_valid && dut.id_ex_pc==SPRITE_RETURN_PC && !dut.ex_stall) begin
                $display("\nPASS: sprite definitions completed from full DOOM startup (%0d cycles)",cycles);
                $finish;
            end
            if(cycles==50000000) $fatal(1,"Replay timeout PC=%h",dut.PC);
        end
    end
endmodule
