`timescale 1ns/1ps
interface fifo_if(input logic clk);
    logic rst_n, wr, rd, full, empty;
    logic [7:0] wdata, rdata;
    clocking drv_cb @(posedge clk);
        default output #0;
        output wr, rd, wdata;
    endclocking
    clocking mon_cb @(posedge clk);
        default input #1step;
        input rst_n, wr, rd, wdata, rdata, full, empty;
    endclocking
    modport TB(clocking drv_cb, clocking mon_cb);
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

    task automatic driver(input logic w, r, input logic [7:0] data);
        @(bus.drv_cb);
        bus.drv_cb.wr <= w;
        bus.drv_cb.rd <= r;
        bus.drv_cb.wdata <= data;
    endtask

    task automatic testcase;
        driver(1,1,8'h11);  // Empty: write only.
        driver(1,0,8'h22);
        driver(1,0,8'h33);
        driver(1,0,8'h44);
        driver(1,0,8'h55);  // Full: reject.
        driver(1,1,8'h66);  // Full: read only.
        driver(1,1,8'h77);  // Both accepted.
        repeat (4) driver(0,1,0);  // Drain, then one empty read.
        driver(0,0,0);  // Idle after the last request.
    endtask
    initial testcase();

    task automatic reference_model(input logic w, r, input logic [7:0] data);
        int n;
        n = q.size();
        if (r && n>0) begin
            expected = q.pop_front();
            reads++;
        end
        if (w && n<4) begin
            q.push_back(data);
            writes++;
        end
    endtask

    task automatic scoreboard(input logic [7:0] value, input logic f, e);
        $display("TRACE %0d %h %b %b",$time,value,f,e);
        if (value !== expected)
            $fatal(1,"DATA t=%0d expected=%h actual=%h",$time,expected,value);
        if (f !== (q.size()==4) || e !== (q.size()==0)) $fatal(1,"FLAGS");
    endtask

    task automatic monitor;
        @(bus.mon_cb); // 5 ns: reset sampled by DUT.
        for (int k=0; k<=11; k++) begin
            @(bus.mon_cb);
            if (k==0) begin
                if ({bus.mon_cb.full,bus.mon_cb.empty,bus.mon_cb.rdata}
                    !== 10'h100) $fatal(1,"RESET");
            end else scoreboard(bus.mon_cb.rdata,bus.mon_cb.full,bus.mon_cb.empty);
            if (k<11) begin
                reference_model(bus.mon_cb.wr,bus.mon_cb.rd,bus.mon_cb.wdata);
`ifdef BUG_SAMPLE
                if (bus.mon_cb.rdata !== expected)
                    $fatal(1,"EARLY_SAMPLE t=%0d expected=%h actual=%h",
                           $time,expected,bus.mon_cb.rdata);
`endif
            end
        end
    endtask

    initial begin
        monitor();
        if (writes!=5 || reads!=5 || q.size()!=0) $fatal(1,"TOTAL");
        $display("PASS writes=%0d reads=%0d remaining=%0d",writes,reads,q.size());
        $finish;
    end
endmodule
