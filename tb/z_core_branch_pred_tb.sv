`timescale 1ns/1ps
module z_core_branch_pred_tb;
    reg clk=0, rstn=0, branch_taken=0, is_branch=0, is_jump=0;
    reg [31:0] inst_addr_wr=0, branch_target_wr=0, inst_addr_rd=0;
    reg [4:0] ghr_snapshot=0;
    wire branch_taken_pred;
    wire [31:0] branch_target_pred;
    wire [4:0] ghr_out;
    z_core_branch_pred uut (.*);
    always #5 clk=~clk;
    task automatic train_jump(input [31:0] pc, input [31:0] target);
        begin
            @(negedge clk); is_jump=1; branch_taken=1; inst_addr_wr=pc; branch_target_wr=target;
            @(negedge clk); is_jump=0; branch_taken=0;
        end
    endtask
    task automatic expect_jump(input [31:0] pc, input bit taken, input [31:0] target);
        begin
            inst_addr_rd=pc; #1;
            if(branch_taken_pred !== taken || (taken && branch_target_pred!==target))
                $fatal(1,"Predictor PC=%h got %b/%h expected %b/%h",pc,branch_taken_pred,branch_target_pred,taken,target);
        end
    endtask
    initial begin
        if($test$plusargs("waves")) begin $dumpfile("z_core_branch_pred_tb.vcd"); $dumpvars(0,uut); end
        repeat(3) @(negedge clk); rstn=1;
        expect_jump('h100,0,0);
        train_jump('h100,'h202); train_jump('h102,'h304);
        expect_jump('h100,1,'h202); expect_jump('h102,1,'h304);
        expect_jump('h200,0,0); train_jump('h200,'h402);
        expect_jump('h100,0,0); expect_jump('h200,1,'h402);
        expect_jump('h102,1,'h304);
        @(negedge clk); rstn=0; @(negedge clk); rstn=1;
        expect_jump('h102,0,0);
        $display("PASS: predictor distinguishes both halfword PCs, checks tags, and resets");
        $finish;
    end
endmodule
