`timescale 1ns/1ps

module uart_loopback_tb;

    localparam CLK_PERIOD = 20;
    localparam CLKS_PER_BIT = 434;
    localparam BIT_PERIOD = CLK_PERIOD * CLKS_PER_BIT;

    reg clk;
    reg rst;

    // Transmitter signals
    reg tx_start;
    reg [7:0] tx_data;
    wire tx_busy;
    wire tx_done;

    // Receiver signals
    wire [7:0] rx_data;
    wire rx_valid;
    wire rx_busy;
    wire framing_error;

    // Shared serial connection
    wire serial_line;

    // Verification counters
    integer i;
    integer tx_count;
    integer rx_count;

    // UART transmitter
    uart_tx tx1 (
        .clk(clk),
        .rst(rst),
        .tx_start(tx_start),
        .tx_data(tx_data),
        .tx_busy(tx_busy),
        .tx_done(tx_done),
        .tx(serial_line)
    );

    // UART receiver
    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) rx1 (
        .clk(clk),
        .rst(rst),
        .rx(serial_line),
        .rx_data(rx_data),
        .rx_valid(rx_valid),
        .rx_busy(rx_busy),
        .framing_error(framing_error)
    );

    // Clock generation
    initial begin
        clk = 1'b0;
    end

    always #(CLK_PERIOD / 2) clk = ~clk;


    // ==========================================
    // Main test sequence
    // ==========================================

    initial begin

        // Initialize and reset
        tx_start = 1'b0;
        tx_data = 8'b0;
        rst = 1'b1;

        repeat (5) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;


        // Test 1: Initial loopback verification
        send_byte(8'h96);
        check_loopback(8'h96);


        // Test 2: Exhaustive loopback verification
        for (i = 0; i < 256; i = i + 1) begin
            send_byte(i[7:0]);
            check_loopback(i[7:0]);
        end

        wait (!tx_busy);
        @(negedge clk);
        #1;

        $display("ALL 256 EXHAUSTIVE LOOPBACK TESTS PASSED");


        // Test 3: Transaction count verification
        if (tx_count !== 257 || rx_count !== 257) begin
            $fatal(1, "Transaction mismatch: TX=%0d, RX=%0d",
                   tx_count, rx_count);
        end

        $display("PASS: Transaction count: TX=%0d, RX=%0d",
                 tx_count, rx_count);


        // Test 4: Idle stability
        repeat (20 * CLKS_PER_BIT) @(negedge clk);
        #1;

        if (tx_count !== 257 ||
            rx_count !== 257 ||
            serial_line !== 1'b1 ||
            rx_busy !== 1'b0 ||
            tx_busy !== 1'b0) begin

            $fatal(1, "Idle stability test failed");
        end

        $display("PASS: Idle stability");


        // Test 5: Reset during active transmission
        send_byte(8'hA6);

        // Allow three bit periods to elapse
        repeat (3 * CLKS_PER_BIT) @(negedge clk);

        // Confirm both modules are active
        if (tx_busy !== 1'b1 || rx_busy !== 1'b1) begin
            $fatal(1, "Modules not busy before reset");
        end

        // Reset both modules
        rst = 1'b1;

        repeat (5) @(posedge clk);
        @(negedge clk);
        #1;

        // Verify reset outputs
        if (tx_busy !== 1'b0 ||
            tx_done !== 1'b0 ||
            rx_busy !== 1'b0 ||
            serial_line !== 1'b1 ||
            rx_data !== 8'h00 ||
            rx_valid !== 1'b0 ||
            framing_error !== 1'b0 ||
            tx_count !== 0 ||
            rx_count !== 0) begin

            $fatal(1, "Loopback reset failed");
        end

        rst = 1'b0;

        $display("PASS: Reset during active transmission");


        // Test 6: Post-reset recovery
        send_byte(8'hB7);
        check_loopback(8'hB7);

        wait (!tx_busy);
        @(negedge clk);
        #1;

        if (tx_count !== 1 || rx_count !== 1) begin
            $fatal(1, "Post-reset transaction mismatch: TX=%0d, RX=%0d",
                   tx_count, rx_count);
        end

        $display("PASS: Post-reset recovery");


        // Final result
        $display("----------------------------------------");
        $display("ALL LOOPBACK TESTS PASSED");
        $display("----------------------------------------");

        $finish;

    end


    // ==========================================
    // Simulation watchdog
    // ==========================================

    initial begin
        #30_000_000;
        $fatal(1, "Simulation timeout");
    end


    // ==========================================
    // Continuous framing error monitor
    // ==========================================

    always @(negedge clk) begin
        if (!rst && (framing_error !== 1'b0)) begin
            $fatal(1, "Unexpected framing error during loopback");
        end
    end


    // ==========================================
    // Transaction counting monitor
    // ==========================================

    always @(posedge clk) begin
        if (rst) begin
            tx_count = 0;
            rx_count = 0;
        end else begin

            // Count accepted transmission requests
            if (tx_start && !tx_busy) begin
                tx_count = tx_count + 1;
            end

            // Count successful receptions
            if (rx_valid) begin
                rx_count = rx_count + 1;
            end

        end
    end


    // ==========================================
    // Transmission stimulus task
    // ==========================================

    task send_byte;
        input [7:0] data;
        begin

            // Wait until transmitter is available
            wait (!tx_busy);

            // Provide data and assert start
            @(negedge clk);
            tx_data = data;
            tx_start = 1'b1;

            // Deassert start after one clock cycle
            @(negedge clk);
            tx_start = 1'b0;

        end
    endtask


    // ==========================================
    // Loopback verification task
    // ==========================================

    task check_loopback;
        input [7:0] expected_data;
        begin

            // Wait for successful reception
            wait (rx_valid);
            #1;

            // Verify received data
            if (rx_data !== expected_data) begin
                $fatal(1, "Expected 0x%h, received 0x%h",
                       expected_data, rx_data);
            end

            // Verify no framing error
            if (framing_error !== 1'b0) begin
                $fatal(1, "Unexpected framing error");
            end

            $display("PASS: TX = 0x%h, RX = 0x%h",
                     expected_data, rx_data);

        end
    endtask

endmodule