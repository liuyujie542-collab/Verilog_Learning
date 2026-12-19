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
                mem[wp] <= wdata;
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
