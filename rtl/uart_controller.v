
module uart_controller #(
    parameter FIFO_DEPTH = 16
)(
    input clk,
    input rst,

    // Serial interface
    input rx,
    output wire tx,

    // Host TX interface
    input tx_wr_en,
    input [7:0] tx_wr_data,
    output wire tx_full,
    output wire tx_empty,
    output wire tx_busy,

    // Host RX interface
    input rx_rd_en,
    output wire [7:0] rx_rd_data,
    output wire rx_empty,
    output wire rx_full,

    // Error signals
    output reg rx_overrun,
    output wire framing_error
);

    // Internal TX signals
    wire [7:0] tx_fifo_rd_data;
    wire tx_fifo_rd_en;
    wire tx_start;
    wire tx_done;

    // Internal RX signals
    wire [7:0] rx_data;
    wire rx_valid;
    wire rx_busy;

    // TX controller states
    localparam TX_IDLE  = 1'b0;
    localparam TX_START = 1'b1;

    reg tx_state;


    // TX FIFO instantiation
    sync_fifo #(
        .DATA_WIDTH(8),
        .DEPTH(FIFO_DEPTH)
    ) tx_fifo (
        .clk(clk),
        .rst(rst),
        .wr_en(tx_wr_en),
        .rd_en(tx_fifo_rd_en),
        .wr_data(tx_wr_data),
        .rd_data(tx_fifo_rd_data),
        .full(tx_full),
        .empty(tx_empty)
    );


    // UART TX instantiation
    uart_tx transmitter (
        .clk(clk),
        .rst(rst),
        .tx_start(tx_start),
        .tx_data(tx_fifo_rd_data),
        .tx_busy(tx_busy),
        .tx_done(tx_done),
        .tx(tx)
    );


    // UART RX instantiation
    uart_rx receiver (
        .clk(clk),
        .rst(rst),
        .rx(rx),
        .rx_data(rx_data),
        .rx_valid(rx_valid),
        .rx_busy(rx_busy),
        .framing_error(framing_error)
    );


    // RX FIFO instantiation
    sync_fifo #(
        .DATA_WIDTH(8),
        .DEPTH(FIFO_DEPTH)
    ) rx_fifo (
        .clk(clk),
        .rst(rst),
        .wr_en(rx_valid),
        .rd_en(rx_rd_en),
        .wr_data(rx_data),
        .rd_data(rx_rd_data),
        .full(rx_full),
        .empty(rx_empty)
    );


    // TX control logic
    assign tx_fifo_rd_en = (tx_state == TX_IDLE)
                          && !tx_empty
                          && !tx_busy;

    assign tx_start = (tx_state == TX_START);

    always @(posedge clk) begin
        if (rst) begin
            tx_state <= TX_IDLE;
        end else begin
            case (tx_state)

                TX_IDLE: begin
                    if (tx_fifo_rd_en) begin
                        tx_state <= TX_START;
                    end
                end

                TX_START: begin
                    tx_state <= TX_IDLE;
                end

                default: begin
                    tx_state <= TX_IDLE;
                end

            endcase
        end
    end


    // RX overrun detection
    always @(posedge clk) begin
        if (rst) begin
            rx_overrun <= 1'b0;
        end else begin
            rx_overrun <= rx_valid && rx_full;
        end
    end

endmodule
