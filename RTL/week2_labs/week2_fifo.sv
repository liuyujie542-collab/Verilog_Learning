`timescale 1ns/1ps
module fifo4(
    input logic clk, rst_n, wr, rd,
    input logic [7:0] wdata,
    output logic [7:0] rdata,
    output logic full, empty
);
    logic [7:0] mem [0:3];
    logic [1:0] wp, rp;
    logic [2:0] used;
    assign full  = (used == 4);
    assign empty = (used == 0);
    wire put = wr && !full;
    wire get = rd && !empty;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            wp <= 0; rp <= 0; used <= 0; rdata <= 0;
        end else begin
            if (put) begin
`ifdef BUG
                mem[wp] <= get ? (wdata ^ 8'h01) : wdata;
`else
                mem[wp] <= wdata;
`endif
                wp <= wp + 1'b1;
            end
            if (get) begin
                rdata <= mem[rp];
                rp <= rp + 1'b1;
            end
            if (put && !get) used <= used + 1'b1;
            if (get && !put) used <= used - 1'b1;
        end
    end
endmodule

module tb;
    logic clk=0, rst_n=0, wr=0, rd=0;
    logic [7:0] wdata=0, rdata;
    logic full, empty;
    logic [7:0] q[$];
    logic [7:0] expected=0;
    int writes=0, reads=0;
    fifo4 dut(.*);
    always #5 clk = ~clk;

    task automatic step(input logic w, r, input logic [7:0] data);
        int n;
        @(negedge clk);
        rst_n=1; wr=w; rd=r; wdata=data;
        @(posedge clk);
        n = q.size();  // Both decisions use the pre-edge occupancy.
        if (rd && n > 0) begin
            expected = q.pop_front();
            reads++;
        end
        if (wr && n < 4) begin
            q.push_back(wdata);
            writes++;
        end
        #1;
        if (rdata !== expected)
            $fatal(1,"DATA t=%0d ns expected=%h actual=%h",$time,expected,rdata);
        if (full !== (q.size()==4) || empty !== (q.size()==0))
            $fatal(1,"FLAGS t=%0d ns size=%0d full=%b empty=%b",$time,q.size(),full,empty);
    endtask

    initial begin
        @(posedge clk); #1;
        if ({full,empty,rdata} !== {1'b0,1'b1,8'h00}) $fatal(1,"RESET");
        step(1,1,8'h11);  // Empty: write only.
        step(1,0,8'h22);
        step(1,0,8'h33);
        step(1,0,8'h44);
        step(1,0,8'h55);  // Full: reject the write.
        step(1,1,8'h66);  // Full: read 11 only.
        step(1,1,8'h77);  // Read 22 and write 77 at address 0.
        repeat (3) step(0,1,0);
        step(0,1,0);      // Empty: hold 77.
        if (writes!=5 || reads!=5 || q.size()!=0) $fatal(1,"TOTAL");
        $display("PASS writes=%0d reads=%0d remaining=%0d",writes,reads,q.size());
        $finish;
    end
    initial begin #500; $fatal(1,"TIMEOUT"); end
endmodule
