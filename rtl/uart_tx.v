module uart_tx (

    input clk,
    input rst,
    input tx_start,
    input [7:0] tx_data,
    output reg tx_busy,
    output reg tx_done,
    output reg tx

);

    reg [1:0] state;

    localparam IDLE = 2'b00;
    localparam START = 2'b01;
    localparam DATA = 2'b10;
    localparam STOP = 2'b11;

    localparam CLKS_PER_BIT = 434;

    reg [8:0] baud_count;
    reg [2:0] bit_index;
    reg [7:0] data_reg;

    always @(posedge clk) begin

        if (rst) begin
            state <= IDLE;
            baud_count <= 9'b0;
            bit_index <= 3'b0;
            data_reg <= 8'b0;
            tx <= 1'b1; //high means no transmission occuring
            tx_done <= 1'b0;
            tx_busy <= 1'b0;
        end
        else begin
            case (state)
                IDLE: begin
                    tx <= 1'b1;
                    tx_done <= 1'b0;
                    tx_busy <= 1'b0;
                    baud_count <= 9'b0;
                    bit_index <= 3'b0;
                    
                    if (tx_start) begin
                        data_reg <= tx_data; //latch data immediately
                        tx_busy <= 1'b1; //set as busy immediately
                        tx <= 1'b0;
                        state <= START;
                    end

                end
                START: begin
                    
                    if (baud_count == CLKS_PER_BIT - 1) begin
                        baud_count <= 9'b0;
                        tx <= data_reg[0];
                        state <= DATA;
                    end else begin
                        baud_count <= baud_count + 1;
                    end

                end
                DATA: begin

                    if (baud_count == CLKS_PER_BIT - 1) begin
                        baud_count <= 9'b0;
                        if (bit_index == 7) begin
                            tx <= 1'b1; //must hold stop bit HI before declaring transmission complete
                            state <= STOP;
                        end else begin
                            bit_index <= bit_index + 1;
                            tx <= data_reg[bit_index + 1];
                        end
                    end else begin
                        baud_count <= baud_count + 1;
                    end

                end
                STOP: begin
                    
                    if (baud_count == CLKS_PER_BIT - 1) begin
                        tx <= 1'b1; //stays as 1
                        tx_busy <= 1'b0;
                        tx_done <= 1'b1;
                        baud_count <= 9'b0; //reset
                        state <= IDLE;
                    end else begin
                        baud_count <= baud_count + 1;
                    end

                end
                default: begin
                    state <= IDLE;
                    tx <= 1'b1;
                    tx_busy <= 1'b0;
                    tx_done <= 1'b0;
                    baud_count <= 9'b0;
                end
            endcase
        end
    end

endmodule