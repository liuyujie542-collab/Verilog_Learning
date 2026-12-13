`timescale 1ns/1ps
module edge_demo(input logic clk, rst_n, sig, output logic rise, fall, both);
    logic prev;
    always_ff @(posedge clk) begin
        if (!rst_n) begin prev<=0; rise<=0; fall<=0; both<=0; end
        else begin
            rise <= sig & ~prev;
            fall <= ~sig & prev;
            both <= sig ^ prev;
            prev <= sig;
        end
    end
endmodule

module bin2gray_demo #(parameter integer W=3)
    (input logic [W-1:0] b, output logic [W-1:0] g);
    assign g = b ^ (b >> 1);
endmodule

module gray2bin_demo #(parameter integer W=3)
    (input logic [W-1:0] g, output logic [W-1:0] b);
    always @* begin
        b[W-1] = g[W-1];
        for (integer i=W-2; i>=0; i=i-1) b[i] = b[i+1] ^ g[i];
    end
endmodule

module divider_demo(input logic clk, rst_n, ena,
                    output logic [2:0] count, output logic tick);
    assign tick = rst_n && ena && (count==3'd7);
    always_ff @(posedge clk) begin
        if (!rst_n) count <= 0;
        else if (ena) count <= count + 3'd1;
    end
endmodule

module tb_c;
    logic clk=0, rst_n=0, sig=0, ena=0;
    logic rise, fall, both, tick;
    logic [2:0] b=0, g, decoded, count;
    logic [2:0] expected [0:7];
    int ticks=0;
    always #5 clk=~clk;
    edge_demo e(clk,rst_n,sig,rise,fall,both);
    bin2gray_demo enc(b,g);
    gray2bin_demo dec(g,decoded);
    divider_demo div(clk,rst_n,ena,count,tick);
    always @(posedge clk) if (tick) ticks++;

    task automatic edge_case(input logic value, er, ef);
        @(negedge clk); sig=value;
        @(posedge clk); #1;
        if ({rise,fall,both} !== {er,ef,(er|ef)}) $fatal(1,"Edge case");
    endtask

    initial begin
        $dumpfile("lab_c.vcd"); $dumpvars(0,tb_c);
        expected[0]=0; expected[1]=1; expected[2]=3; expected[3]=2;
        expected[4]=6; expected[5]=7; expected[6]=5; expected[7]=4;
        for (int i=0; i<8; i++) begin
            b=i[2:0]; #1;
            if (g !== expected[i] || decoded !== b) $fatal(1,"Gray index %0d",i);
        end
        @(negedge clk); rst_n=1;
        edge_case(0,0,0); edge_case(1,1,0);
        edge_case(1,0,0); edge_case(0,0,1);
        @(negedge clk); ena=1;
        for (int j=1; j<=10; j++) begin
            @(posedge clk); #1;
            if (count !== j[2:0]) $fatal(1,"Count step %0d",j);
        end
        @(negedge clk); ena=0;
        repeat (3) @(posedge clk);
        #1;
        if (count !== 3'd2 || ticks != 1) $fatal(1,"Enable/tick");
        $display("PASS C: Gray table, round trip, edges, divider and enable");
        $finish;
    end
endmodule
