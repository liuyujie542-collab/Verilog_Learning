`timescale 1ns/1ps
module fifo4_demo (
    input logic wclk, rclk, wrst_n, rrst_n,
    input logic we, re,
    input logic [7:0] wdata,
    output logic [7:0] rdata,
    output logic full, empty
);
    logic [7:0] mem [0:3];
    logic [2:0] wb, rb, wg, rg;
    logic [2:0] wb_next, rb_next, wg_next, rg_next;
    (* ASYNC_REG = "TRUE" *) logic [2:0] rg_w1, rg_w2, wg_r1, wg_r2;
    wire w_take = we && !full;
    wire r_take = re && !empty;
    assign wb_next = wb + {2'b00, w_take};
    assign rb_next = rb + {2'b00, r_take};
    assign wg_next = wb_next ^ (wb_next >> 1);
    assign rg_next = rb_next ^ (rb_next >> 1);

    always_ff @(posedge wclk) begin
        if (!wrst_n) begin
            wb <= 0; wg <= 0; full <= 0;
            rg_w1 <= 0; rg_w2 <= 0;
        end else begin
            rg_w1 <= rg; rg_w2 <= rg_w1;
            wb <= wb_next; wg <= wg_next;
            full <= (wg_next == (rg_w2 ^ 3'b110));
            if (w_take) mem[wb[1:0]] <= wdata;
        end
    end
    always_ff @(posedge rclk) begin
        if (!rrst_n) begin
            rb <= 0; rg <= 0; empty <= 1; rdata <= 0;
            wg_r1 <= 0; wg_r2 <= 0;
        end else begin
            wg_r1 <= wg; wg_r2 <= wg_r1;
            rb <= rb_next; rg <= rg_next;
            empty <= (rg_next == wg_r2);
            if (r_take) rdata <= mem[rb[1:0]];
        end
    end
endmodule

module tb_a;
    logic wclk=0, rclk=0, wrst_n=0, rrst_n=0, we=0, re=0;
    logic [7:0] wdata=0, rdata;
    logic full, empty;
    fifo4_demo dut(.*);
    always #5 wclk = ~wclk;
    always #7 rclk = ~rclk;

    task automatic put(input logic [7:0] value, input logic accept);
        logic [2:0] old_ptr;
        @(negedge wclk); wdata=value; we=1; old_ptr=dut.wb;
        if (full !== !accept) $fatal(1,"Unexpected full before write");
        @(posedge wclk); #1;
        if (dut.wb !== (old_ptr + {2'b00,accept})) $fatal(1,"Write pointer");
        @(negedge wclk); we=0;
    endtask

    task automatic get(input logic [7:0] expected, input logic accept);
        logic [2:0] old_ptr;
        @(negedge rclk); re=1; old_ptr=dut.rb;
        if (empty !== !accept) $fatal(1,"Unexpected empty before read");
        @(posedge rclk); #1;
        if (dut.rb !== (old_ptr + {2'b00,accept})) $fatal(1,"Read pointer");
        if (rdata !== expected) $fatal(1,"Read %h expected %h",rdata,expected);
        @(negedge rclk); re=0;
    endtask

    initial begin
        $dumpfile("lab_a.vcd"); $dumpvars(0,tb_a);
        #22; wrst_n=1; rrst_n=1;
        get(8'h00,0);
        put(8'h11,1); put(8'h22,1); put(8'h33,1); put(8'h44,1);
        put(8'h99,0);
        repeat (4) @(negedge rclk);
        get(8'h11,1);
        repeat (4) @(negedge wclk);
        put(8'h55,1);
        repeat (4) @(negedge rclk);
        get(8'h22,1); get(8'h33,1); get(8'h44,1); get(8'h55,1);
        get(8'h55,0);
        $display("PASS A: order, wrap, full write blocked, empty read blocked");
        $finish;
    end
    initial begin #2000; $fatal(1,"Timeout A"); end
endmodule
