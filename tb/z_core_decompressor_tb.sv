`timescale 1ns/1ps
module z_core_decompressor_tb;
// Test-side assemblers: construct compressed encodings from semantic operands.
function automatic [15:0] c_ci(input [2:0] op, input integer rd, input integer imm);
    c_ci = {op, imm[5], rd[4:0], imm[4:0], 2'b01};
endfunction
function automatic [15:0] c_cj(input [2:0] op, input integer offset);
    c_cj = {op, offset[11], offset[4], offset[9:8], offset[10], offset[6],
            offset[7], offset[3:1], offset[5], 2'b01};
endfunction
function automatic [15:0] c_cb(input bit ne, input integer rs1, input integer offset);
    c_cb = {2'b11, ne, offset[8], offset[4:3], rs1[2:0], offset[7:6],
            offset[2:1], offset[5], 2'b01};
endfunction
function automatic [15:0] c_mem(input bit store, input integer r, input integer base, input integer offset);
    c_mem = {store, 2'b10, offset[5:3], base[2:0], offset[2], offset[6], r[2:0], 2'b00};
endfunction
function automatic [15:0] c_addi4spn(input integer rd, input integer imm);
    c_addi4spn = {3'b000, imm[5:4], imm[9:6], imm[2], imm[3], rd[2:0], 2'b00};
endfunction
function automatic [15:0] c_addi16sp(input integer imm);
    c_addi16sp = {3'b011, imm[9], 5'd2, imm[4], imm[6], imm[8:7], imm[5], 2'b01};
endfunction
function automatic [15:0] c_shift(input [1:0] op, input integer rd, input integer imm);
    c_shift = {3'b100, imm[5], op, rd[2:0], imm[4:0], 2'b01};
endfunction
function automatic [15:0] c_alu(input [1:0] op, input integer rd, input integer rs2);
    c_alu = {6'b100011, rd[2:0], op, rs2[2:0], 2'b01};
endfunction
function automatic [15:0] c_slli(input integer rd, input integer shamt);
    c_slli = {3'b000, shamt[5], rd[4:0], shamt[4:0], 2'b10};
endfunction
function automatic [15:0] c_lwsp(input integer rd, input integer offset);
    c_lwsp = {3'b010, offset[5], rd[4:0], offset[4:2], offset[7:6], 2'b10};
endfunction
function automatic [15:0] c_swsp(input integer rs2, input integer offset);
    c_swsp = {3'b110, offset[5:2], offset[7:6], rs2[4:0], 2'b10};
endfunction
function automatic [15:0] c_cr(input bit high, input integer rd, input integer rs2);
    c_cr = {3'b100, high, rd[4:0], rs2[4:0], 2'b10};
endfunction
function automatic [31:0] rv_i(input [6:0] op, input integer rd, input [2:0] f3, input integer rs1, input integer imm);
    rv_i = {imm[11:0], rs1[4:0], f3, rd[4:0], op};
endfunction
function automatic [31:0] rv_r(input integer rd, input [2:0] f3, input integer rs1, input integer rs2, input [6:0] f7);
    rv_r = {f7, rs2[4:0], rs1[4:0], f3, rd[4:0], 7'h33};
endfunction
function automatic [31:0] rv_s(input integer rs2, input integer rs1, input integer imm);
    rv_s = {imm[11:5], rs2[4:0], rs1[4:0], 3'b010, imm[4:0], 7'h23};
endfunction
function automatic [31:0] rv_j(input integer rd, input integer imm);
    rv_j = {imm[20], imm[10:1], imm[11], imm[19:12], rd[4:0], 7'h6f};
endfunction
function automatic [31:0] rv_b(input bit ne, input integer rs1, input integer imm);
    rv_b = {imm[12], imm[10:5], 5'b0, rs1[4:0], 2'b00, ne, imm[4:1], imm[11], 7'h63};
endfunction
    reg [15:0] inst;
    wire [31:0] expanded;
    wire illegal;
    z_core_decompressor uut (.*);
    reg [31:0] expected [0:65535];
    reg reserved [0:65535];
    integer n, rd, rs, imm, op, legal_count;

    task automatic define_inst(input [15:0] c, input [31:0] standard);
        begin
            if (!reserved[c]) $fatal(1, "Duplicate test encoding %h", c);
            expected[c] = standard;
            reserved[c] = 0;
        end
    endtask

    initial begin
        if ($test$plusargs("waves")) begin
            $dumpfile("z_core_decompressor_tb.vcd"); $dumpvars(0, uut);
        end
        for (n=0; n<65536; n=n+1) begin expected[n]=32'h13; reserved[n]=1; end
        for (rd=0; rd<32; rd=rd+1) begin
            for (imm=-32; imm<32; imm=imm+1) begin
                define_inst(c_ci(0,rd,imm), rv_i('h13,rd,0,rd,imm));
                define_inst(c_ci(2,rd,imm), rv_i('h13,rd,0,0,imm));
                if (imm!=0 && rd!=2) define_inst(c_ci(3,rd,imm), (imm << 12) | (rd << 7) | 'h37);
            end
            for (imm=0; imm<32; imm=imm+1)
                define_inst(c_slli(rd,imm), rv_i('h13,rd,1,rd,imm));
            for (imm=0; imm<256; imm=imm+4) begin
                if (rd!=0) define_inst(c_lwsp(rd,imm), rv_i('h03,rd,2,2,imm));
                define_inst(c_swsp(rd,imm), rv_s(rd,2,imm));
            end
            if (rd!=0) begin
                define_inst(c_cr(0,rd,0), rv_i('h67,0,0,rd,0));
                define_inst(c_cr(1,rd,0), rv_i('h67,1,0,rd,0));
            end
            for (rs=1; rs<32; rs=rs+1) begin
                define_inst(c_cr(0,rd,rs), rv_r(rd,0,0,rs,0));
                define_inst(c_cr(1,rd,rs), rv_r(rd,0,rd,rs,0));
            end
        end
        define_inst(16'h9002,32'h00100073);
        for (imm=-512; imm<512; imm=imm+16)
            if (imm!=0) define_inst(c_addi16sp(imm), rv_i('h13,2,0,2,imm));
        for (imm=-2048; imm<2048; imm=imm+2) begin
            define_inst(c_cj(1,imm), rv_j(1,imm));
            define_inst(c_cj(5,imm), rv_j(0,imm));
        end
        for (rd=8; rd<16; rd=rd+1) begin
            for (imm=4; imm<1024; imm=imm+4)
                define_inst(c_addi4spn(rd,imm), rv_i('h13,rd,0,2,imm));
            for (rs=8; rs<16; rs=rs+1) begin
                for (imm=0; imm<128; imm=imm+4) begin
                    define_inst(c_mem(0,rd,rs,imm), rv_i('h03,rd,2,rs,imm));
                    define_inst(c_mem(1,rd,rs,imm), rv_s(rd,rs,imm));
                end
                define_inst(c_alu(0,rd,rs), rv_r(rd,0,rd,rs,'h20));
                define_inst(c_alu(1,rd,rs), rv_r(rd,4,rd,rs,0));
                define_inst(c_alu(2,rd,rs), rv_r(rd,6,rd,rs,0));
                define_inst(c_alu(3,rd,rs), rv_r(rd,7,rd,rs,0));
            end
            for (imm=-256; imm<256; imm=imm+2) begin
                define_inst(c_cb(0,rd,imm),rv_b(0,rd,imm));
                define_inst(c_cb(1,rd,imm),rv_b(1,rd,imm));
            end
            for (imm=-32; imm<32; imm=imm+1)
                define_inst(c_shift(2,rd,imm),rv_i('h13,rd,7,rd,imm));
            for (imm=0; imm<32; imm=imm+1) begin
                define_inst(c_shift(0,rd,imm),rv_i('h13,rd,5,rd,imm));
                define_inst(c_shift(1,rd,imm),rv_i('h13,rd,5,rd,'h400+imm));
            end
        end
        legal_count=0;
        for (n=0; n<65536; n=n+1) begin
            inst=n[15:0]; #1;
            if (illegal !== reserved[n] || expanded !== expected[n])
                $fatal(1,"C=%h: got illegal=%b expanded=%h; expected %b %h",inst,illegal,expanded,reserved[n],expected[n]);
            if (!illegal) legal_count=legal_count+1;
        end
        $display("PASS: all 65536 decompressor inputs (%0d legal/HINT encodings)",legal_count);
        $finish;
    end
endmodule
