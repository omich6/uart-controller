module uart_rx (

    input clk,
    input rst,
    input rx,
    output reg [7:0] rx_data,
    output reg rx_valid,
    output reg rx_busy,
    output reg framing_error
);

    parameter CLKS_PER_BIT = 434;
    localparam HALF_BIT = CLKS_PER_BIT/2;
    localparam COUNTER_WIDTH = $clog2(CLKS_PER_BIT);

    localparam IDLE      = 3'b000;
    localparam START     = 3'b001;
    localparam DATA      = 3'b010;
    localparam STOP      = 3'b011;
    localparam WAIT_IDLE = 3'b100;

    reg rx_meta;
    reg rx_sync;

    reg [2:0] state;
    reg [COUNTER_WIDTH-1:0] clk_count;
    reg [2:0] bit_index;
    reg [7:0] rx_shift;

    always @(posedge clk) begin
        if (rst) begin
            rx_meta <= 1'b1;
            rx_sync <= 1'b1;
        end else begin
            rx_meta <= rx;
            rx_sync <= rx_meta;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            clk_count <= 0;
            bit_index <= 3'b0;
            rx_shift <= 8'b0;
            rx_data <= 8'b0;
            rx_valid <= 1'b0;
            rx_busy <= 1'b0;
            framing_error <= 1'b0;
        end else begin
            rx_valid <= 1'b0;
            framing_error <= 1'b0;

            case (state)
                IDLE: begin
                    clk_count <= 0;
                    bit_index <= 3'b0;
                    rx_busy <= 1'b0;
                    if (~rx_sync) begin
                        state <= START;
                        rx_busy <= 1'b1;
                    end
                end
                START: begin
                    if (clk_count == HALF_BIT - 1) begin
                        if (~rx_sync) begin
                            clk_count <= 0;
                            state <= DATA;
                            rx_busy <= 1'b1;
                        end else begin //false start... back to IDLE
                            clk_count <= 0;
                            state <= IDLE;
                            rx_busy <= 1'b0;
                        end
                    end else begin
                        clk_count <= clk_count + 1;
                    end
                end
                DATA: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        rx_shift <= {rx_sync, rx_shift[7:1]};
                        clk_count <= 0;

                        if (bit_index == 7) begin
                            state <= STOP;
                        end else begin
                            bit_index <= bit_index + 1;
                        end
                    end else begin
                        clk_count <= clk_count + 1;
                    end
                end
                STOP: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 0;

                        if (rx_sync == 1'b1) begin
                            //valid stop bit
                            rx_data <= rx_shift;
                            rx_valid <= 1'b1;
                            rx_busy <= 1'b0;
                            state <= IDLE;
                        end else begin
                            //invalid stop bit
                            framing_error <= 1'b1;
                            rx_busy <= 1'b0;
                            state <= WAIT_IDLE;
                        end
                    end else begin
                        clk_count <= clk_count + 1;
                    end
                end
                WAIT_IDLE: begin
                    if (rx_sync) begin
                        state <= IDLE;
                    end else begin
                        state <= WAIT_IDLE; //loop until rx_sync HI
                    end
                end
                default: begin
                    state <= IDLE;
                    clk_count <= 0;
                    bit_index <= 3'b0;
                    rx_busy <= 1'b0;
                end
            endcase
        end
    end

endmodule