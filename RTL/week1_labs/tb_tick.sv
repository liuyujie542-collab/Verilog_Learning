`timescale 1ns/1ps
module tb_tick;
    logic clk=0, rst_n=0, ena=0;
    wire [2:0] count;
    wire tick;
    divider_demo dut(.*);
    always #5 clk = ~clk;
    integer steps=0, hits=0;
    logic expected_tick;

    // Reference: every eighth accepted enable, independent of dut.count.
    task automatic step(input logic reset_n, enable);
        @(negedge clk);
        rst_n = reset_n;
        ena = enable;
        @(posedge clk);
        expected_tick = reset_n && enable && ((steps + 1) % 8 == 0);
        if (tick !== expected_tick)
            $fatal(1,"TICK_PHASE t=%0d ns steps=%0d ena=%b expected=%b actual=%b",
                   $time,steps,ena,expected_tick,tick);
        if (tick) hits++;
        if (!reset_n) steps=0;
        else if (enable) steps++;
        #1;
        if (count !== steps[2:0])
            $fatal(1,"COUNT t=%0d ns expected=%d actual=%d",$time,steps[2:0],count);
    endtask

    initial begin
        $dumpfile("tick.vcd"); $dumpvars(0,tb_tick);
        step(0,0);
        repeat (7) step(1,1);
        repeat (2) step(1,0);
        step(1,1);
        repeat (7) step(1,1);
        step(0,1);
        repeat (8) step(1,1);
        if (hits != 2) $fatal(1,"Unexpected tick total %0d",hits);
        $display("PASS TICK: pause at 7, resume, reset at 7, hits=%0d",hits);
        $finish;
    end
    initial begin #500; $fatal(1,"Timeout"); end
endmodule
