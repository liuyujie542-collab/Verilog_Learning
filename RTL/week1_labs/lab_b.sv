`timescale 1ns/1ps
module cdc_demo (
    input logic src_clk, dst_clk, rst_n, src_pulse,
    output logic level_out, event_out
);
    logic source_toggle, previous_toggle;
    (* ASYNC_REG = "TRUE" *) logic level_s1, level_s2, toggle_s1, toggle_s2;
    always_ff @(posedge src_clk) begin
        if (!rst_n) source_toggle <= 0;
        else if (src_pulse) source_toggle <= ~source_toggle;
    end
    always_ff @(posedge dst_clk) begin
        if (!rst_n) begin
            level_s1 <= 0; level_s2 <= 0;
            toggle_s1 <= 0; toggle_s2 <= 0; previous_toggle <= 0;
        end else begin
            level_s1 <= src_pulse; level_s2 <= level_s1;
            toggle_s1 <= source_toggle; toggle_s2 <= toggle_s1;
            previous_toggle <= toggle_s2;
        end
    end
    assign level_out = level_s2;
    assign event_out = toggle_s2 ^ previous_toggle;
endmodule

module tb_b;
    logic src_clk=0, dst_clk=0, rst_n=0, src_pulse=0;
    logic level_out, event_out;
    int level_high_cycles=0, events=0;
    cdc_demo dut(.*);
    always #3 src_clk = ~src_clk;
    always #10 dst_clk = ~dst_clk;
    always @(posedge dst_clk) begin
        if (rst_n && level_out) level_high_cycles++;
        if (rst_n && event_out) events++;
    end
    initial begin
        $dumpfile("lab_b.vcd"); $dumpvars(0,tb_b);
        #25 rst_n=1;
        #11 src_pulse=1; #6 src_pulse=0;
        #49;
        if (level_high_cycles!=0 || events!=1) $fatal(1,"Sparse event");
        $display("PASS B1: direct=0, toggle=1");
        #1 src_pulse=1; #6 src_pulse=0;
        #6 src_pulse=1; #4 src_pulse=0;
        #63;
        if (level_high_cycles!=0 || events!=1) $fatal(1,"Fast pair");
        $display("PASS B2: fast pair adds no events to either path");
        $finish;
    end
endmodule
