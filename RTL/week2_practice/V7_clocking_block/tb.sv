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

    task automatic step(input logic w, r, input logic [7:0] data);
        @(bus.drv_cb);
        bus.drv_cb.wr <= w;
        bus.drv_cb.rd <= r;
        bus.drv_cb.wdata <= data;
    endtask

    initial begin
        step(1,1,8'h11);  // Empty: write only.
        step(1,0,8'h22);
        step(1,0,8'h33);
        step(1,0,8'h44);
        step(1,0,8'h55);  // Full: reject.
        step(1,1,8'h66);  // Full: read only.
        step(1,1,8'h77);  // Both accepted.
        repeat (4) step(0,1,0);  // Drain, then one empty read.
        step(0,0,0);  // Idle after the last request.
    end

    initial begin
        int n;
        @(bus.mon_cb); // 5 ns: reset sampled by DUT.
        for (int k=0; k<=11; k++) begin
            @(bus.mon_cb); // Previous response, current request.
            if (k>0) $display("TRACE %0d %h %b %b",$time,
                               bus.mon_cb.rdata,bus.mon_cb.full,bus.mon_cb.empty);
            if (bus.mon_cb.rdata !== expected ||
                bus.mon_cb.full !== (q.size()==4) ||
                bus.mon_cb.empty !== (q.size()==0)) $fatal(1,"FIFO t=%0d",$time);
            if (k<11) begin
                n = q.size();
                if (bus.mon_cb.rd && n>0) begin
                    expected = q.pop_front();
                    reads++;
                end
                if (bus.mon_cb.wr && n<4) begin
                    q.push_back(bus.mon_cb.wdata);
                    writes++;
                end
            end
        end
        if (writes!=5 || reads!=5 || q.size()!=0) $fatal(1,"TOTAL");
        $display("PASS writes=%0d reads=%0d remaining=%0d",writes,reads,q.size());
        $finish;
    end
endmodule
