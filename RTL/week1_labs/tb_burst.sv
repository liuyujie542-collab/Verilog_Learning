`timescale 1ns/1ps
module tb_burst;
    logic wclk=0, rclk=0, wrst_n=0, rrst_n=0, we=0, re=0;
    logic [7:0] wdata=0;
    wire [7:0] rdata;
    wire full, empty;
    fifo4_demo dut(.*);
    always #5 wclk = ~wclk;
    always #7 rclk = ~rclk;
    integer i;
    initial begin
        $dumpfile("burst.vcd"); $dumpvars(0,tb_burst);
        #22; wrst_n=1; rrst_n=1;
        for (i=1;i<=5;i++) begin
            @(negedge wclk); we=1; wdata=i*8'h11;
            @(posedge wclk);
            if (dut.w_take !== (i<=4)) $fatal(1,"ACCEPT request=%0d",i);
            #1;
            if (full !== (i>=4))
                $fatal(1,"FULL_LATE t=%0d ns request=%0d expected=%b actual=%b",
                       $time,i,(i>=4),full);
            if (dut.wb !== ((i<=4) ? i[2:0] : 3'd4)) $fatal(1,"WB request=%0d",i);
        end
        @(negedge wclk); we=0;
        wait (empty === 1'b0);
        for (i=1;i<=4;i++) begin
            @(negedge rclk); re=1;
            @(posedge rclk);
            if (dut.r_take !== 1'b1) $fatal(1,"Missing read %0d",i);
            #1;
            if (rdata !== (i*8'h11)) $fatal(1,"DATA read=%0d actual=%h",i,rdata);
            if (empty !== (i==4)) $fatal(1,"EMPTY read=%0d",i);
        end
        $display("PASS BURST: 5 requests, 4 accepted, 4 checked");
        $finish;
    end
    initial begin #500; $fatal(1,"Timeout"); end
endmodule
