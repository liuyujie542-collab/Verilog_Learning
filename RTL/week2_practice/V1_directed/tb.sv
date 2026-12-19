`timescale 1ns/1ps
module tb;
    logic clk=0, rst_n=0, wr=0, rd=0;
    logic [7:0] wdata=0, rdata;
    logic full, empty;
    fifo4 dut(.*);
    always #5 clk = ~clk;

    always @(posedge clk) if (rst_n) begin
        #1;
        $display("TRACE %0d %h %b %b",$time,rdata,full,empty);
    end

    initial begin
        @(negedge clk); rst_n=1; wr=1; rd=1; wdata=8'h11;
        @(negedge clk); rd=0; wdata=8'h22;
        @(negedge clk); wdata=8'h33;
        @(negedge clk); wdata=8'h44;
        @(negedge clk); wdata=8'h55;
        @(negedge clk); rd=1; wdata=8'h66;
        @(negedge clk); wdata=8'h77;
        @(negedge clk); wr=0; wdata=0;
        repeat (4) @(posedge clk);
        #2; $finish;
    end
endmodule
