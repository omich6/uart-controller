module sync_fifo #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH = 16
)(
    input clk,
    input rst,
    input wr_en,
    input rd_en,
    input [DATA_WIDTH-1:0] wr_data,
    output reg [DATA_WIDTH-1:0] rd_data,
    output wire full,
    output wire empty
);

    localparam PTR_WIDTH = $clog2(DEPTH);
    localparam COUNT_WIDTH = $clog2(DEPTH + 1);

    reg [PTR_WIDTH-1:0] wr_ptr;
    reg [PTR_WIDTH-1:0] rd_ptr;
    reg [COUNT_WIDTH-1:0] occupancy_counter;

    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    assign full = (occupancy_counter == DEPTH);
    assign empty = (occupancy_counter == 0);

    wire wr_accept;
    wire rd_accept;

    assign wr_accept = (!full && wr_en);
    assign rd_accept = (!empty && rd_en);

    always @(posedge clk) begin
        if (rst) begin
            occupancy_counter <= 0;
            wr_ptr <= 0;
            rd_ptr <= 0;
            rd_data <= 0;
        end else begin

            case ({wr_accept, rd_accept})

                // No operation
                2'b00: begin
                    occupancy_counter <= occupancy_counter;
                end

                // Read only
                2'b01: begin
                    rd_data <= mem[rd_ptr];
                    rd_ptr <= rd_ptr + 1'b1;
                    occupancy_counter <= occupancy_counter - 1'b1;
                end

                // Write only
                2'b10: begin
                    mem[wr_ptr] <= wr_data;
                    wr_ptr <= wr_ptr + 1'b1;
                    occupancy_counter <= occupancy_counter + 1'b1;
                end

                // Simultaneous read and write
                2'b11: begin
                    rd_data <= mem[rd_ptr];
                    mem[wr_ptr] <= wr_data;
                    rd_ptr <= rd_ptr + 1'b1;
                    wr_ptr <= wr_ptr + 1'b1;
                end

                default: begin
                end

            endcase
        end
    end

endmodule