`timescale 1ns/1ps
interface fifo_if(input logic clk);
    logic rst_n, wr, rd, full, empty;
    logic [7:0] wdata, rdata;
    modport TB(input clk, rst_n, rdata, full, empty, output wr, rd, wdata);
endinterface

module tb;
    logic clk = 0;
    always #5 clk = ~clk;
    fifo_if bus(clk);
    fifo4 dut(clk, bus.rst_n, bus.wr, bus.rd, bus.wdata,
              bus.rdata, bus.full, bus.empty);
    stimulus test(bus);
    initial begin
        bus.rst_n = 0;
        @(negedge clk); bus.rst_n = 1;
    end
    initial begin #500; $fatal(1,"TIMEOUT"); end
endmodule

module stimulus(fifo_if.TB bus);
    logic [7:0] q[$];
    logic [7:0] expected = 0;
    int writes = 0, reads = 0;

    task automatic step(input logic w, r, input logic [7:0] data);
        int n;
        @(negedge bus.clk);
        bus.wr=w; bus.rd=r; bus.wdata=data;
        @(posedge bus.clk);
        n = q.size();
        if (bus.rd && n>0) begin
            expected = q.pop_front();
            reads++;
        end
        if (bus.wr && n<4) begin
            q.push_back(bus.wdata);
            writes++;
        end
        #1;
        $display("TRACE %0d %h %b %b",$time,bus.rdata,bus.full,bus.empty);
        if (bus.rdata !== expected || bus.full !== (q.size()==4) ||
            bus.empty !== (q.size()==0)) $fatal(1,"FIFO t=%0d",$time);
    endtask

    initial begin
        bus.wr=0; bus.rd=0; bus.wdata=0;
        @(posedge bus.clk); #1;
        if ({bus.full,bus.empty,bus.rdata} !== 10'h100) $fatal(1,"RESET");
        step(1,1,8'h11);  // Empty: write only.
        step(1,0,8'h22);
        step(1,0,8'h33);
        step(1,0,8'h44);
        step(1,0,8'h55);  // Full: reject.
        step(1,1,8'h66);  // Full: read only.
        step(1,1,8'h77);  // Both accepted.
        repeat (4) step(0,1,0);  // Drain, then one empty read.
        if (writes!=5 || reads!=5 || q.size()!=0) $fatal(1,"TOTAL");
        $display("PASS writes=%0d reads=%0d remaining=%0d",writes,reads,q.size());
        $finish;
    end
endmodule
