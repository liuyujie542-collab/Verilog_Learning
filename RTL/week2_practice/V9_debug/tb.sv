`timescale 1ns/1ps
module tb;
    logic clk=0, rst_n=0, wr=0, rd=0;
    logic [7:0] wdata=0, rdata, expected=0;
    logic full, empty;
    logic [7:0] q[$];
    integer checks=0;
    fifo4 dut(.*);
    always #5 clk = ~clk;

    task automatic step(input logic reset_n,w,r,input logic [7:0] d);
        int n;
        @(negedge clk);
        rst_n=reset_n; wr=w; rd=r; wdata=d;
        @(posedge clk);
        n=q.size();
        if (!rst_n) begin
            q.delete();
            expected=0;
        end else begin
            if (r && n>0) expected=q.pop_front();
            if (w && n<4) q.push_back(d);
        end
`ifdef EARLY
        if (rst_n && r && n>0 && rdata !== expected)
            $fatal(1,"EARLY t=%0d expected=%h actual=%h",$time,expected,rdata);
`endif
        #1;
        if (empty !== (q.size()==0))
            $fatal(1,"EMPTY t=%0d expected=%b actual=%b",$time,q.size()==0,empty);
        if (full !== (q.size()==4))
            $fatal(1,"FULL t=%0d expected=%b actual=%b",$time,q.size()==4,full);
        if (rdata !== expected)
            $fatal(1,"DATA t=%0d expected=%h actual=%h",$time,expected,rdata);
        checks++;
    endtask

    initial begin
        $dumpfile("debug.vcd");
        $dumpvars(0,tb);
        // Empty -> one -> empty. A successful read changes rdata.
        step(1,1,0,8'h12);
        step(1,0,1,0);
        // Simultaneous transfer at occupancy one.
        step(1,1,0,8'h34);
        step(1,1,1,8'hA5);
        step(1,0,1,0);
        // Fill, reject a write, then reuse the vacated location.
        for (int i=1; i<=4; i++) step(1,1,0,i);
        step(1,1,0,8'h99);
        step(1,0,1,0);
        step(1,1,0,8'h05);
        repeat (4) step(1,0,1,0);
        // Reset while nonempty. Keep both requests high during reset.
        step(1,1,0,8'hC7);
        step(0,1,1,8'hD8);
        step(1,0,1,0);
        if (checks!=19 || q.size()!=0) $fatal(1,"Incomplete run");
        $display("PASS checks=%0d",checks);
        $finish;
    end
    initial begin #500; $fatal(1,"Timeout"); end
endmodule
