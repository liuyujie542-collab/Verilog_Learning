`timescale 1ns/1ps
module tb;
    logic clk=0, rst_n=0, wr=0, rd=0;
    logic [7:0] wdata=0, rdata;
    logic full, empty;
    fifo4 dut(.*);
    always #5 clk = ~clk;

    typedef enum logic [1:0] {IDLE, READ, WRITE, BOTH} op_t;
    typedef struct packed {op_t op; logic [7:0] data;} req_t;
    logic [7:0] q[$];
    logic [7:0] expected=0;

    function automatic req_t make_req(input op_t op, input logic [7:0] data);
        return {op, data};
    endfunction

    task automatic step(input req_t req);
        int n;
        @(negedge clk);
        rst_n=1; {wr,rd}=req.op; wdata=req.data;
        @(posedge clk);
        n = q.size();
        if (rd && n > 0) begin
            expected = q.pop_front();
        end
        if (wr && n < 4) begin
            q.push_back(wdata);
        end
        #1;
        $display("TRACE %0d %h %b %b",$time,rdata,full,empty);
        $display("MODEL %0d %h %b %b",$time,expected,q.size()==4,q.size()==0);
    endtask

    initial begin
        step(make_req(BOTH,  8'h11));
        step(make_req(WRITE, 8'h22));
        step(make_req(WRITE, 8'h33));
        step(make_req(WRITE, 8'h44));
        step(make_req(WRITE, 8'h55));
        step(make_req(BOTH,  8'h66));
        step(make_req(BOTH,  8'h77));
        repeat (4) step(make_req(READ, 8'h00));
        $finish;
    end
endmodule
