
`timescale 1ns/1ps

module uart_controller_tb;

    localparam CLK_PERIOD = 20;
    localparam CLKS_PER_BIT = 434;
    localparam FIFO_DEPTH = 16;

    reg clk, rst;

    // Serial interface
    wire tx, rx;
    reg loopback_en, external_rx;

    assign rx = loopback_en ? tx : external_rx;

    // Host TX interface
    reg tx_wr_en;
    reg [7:0] tx_wr_data;
    wire tx_full, tx_empty, tx_busy;

    // Host RX interface
    reg rx_rd_en;
    wire [7:0] rx_rd_data;
    wire rx_empty, rx_full;

    // Error signals
    wire rx_overrun, framing_error;

    // Testbench variables
    integer i, overrun_count, framing_count;
    integer burst_size, total_bytes;
    integer overrun_before, framing_before;

    reg [7:0] expected_data [0:FIFO_DEPTH-1];

    uart_controller #(
        .FIFO_DEPTH(FIFO_DEPTH)
    ) dut (
        .clk(clk),
        .rst(rst),
        .rx(rx),
        .tx(tx),
        .tx_wr_en(tx_wr_en),
        .tx_wr_data(tx_wr_data),
        .tx_full(tx_full),
        .tx_empty(tx_empty),
        .tx_busy(tx_busy),
        .rx_rd_en(rx_rd_en),
        .rx_rd_data(rx_rd_data),
        .rx_empty(rx_empty),
        .rx_full(rx_full),
        .rx_overrun(rx_overrun),
        .framing_error(framing_error)
    );

    // Clock and watchdog
    initial clk = 0;
    always #(CLK_PERIOD/2) clk = ~clk;

    initial begin
        #100_000_000;
        $fatal(1, "Simulation timeout");
    end

    // Error event counters
    always @(posedge clk) begin
        if (rst) begin
            overrun_count <= 0;
            framing_count <= 0;
        end else begin
            if (rx_overrun)
                overrun_count <= overrun_count + 1;
            if (framing_error)
                framing_count <= framing_count + 1;
        end
    end

    // Host write with backpressure
    task write_byte;
        input [7:0] data;
        begin
            @(negedge clk);
            while (tx_full)
                @(negedge clk);
            tx_wr_data = data;
            tx_wr_en = 1;
            @(negedge clk);
            tx_wr_en = 0;
        end
    endtask

    // Host write without backpressure
    task force_write_byte;
        input [7:0] data;
        begin
            @(negedge clk);
            tx_wr_data = data;
            tx_wr_en = 1;
            @(negedge clk);
            tx_wr_en = 0;
        end
    endtask

    // Host read and data verification
    task read_check;
        input [7:0] expected;
        begin
            @(negedge clk);
            while (rx_empty)
                @(negedge clk);
            rx_rd_en = 1;
            @(negedge clk);
            rx_rd_en = 0;

            if (rx_rd_data !== expected)
                $fatal(1, "Expected %h, received %h",
                       expected, rx_rd_data);
        end
    endtask

    // Wait for complete TX inactivity
    task wait_tx_idle;
        begin
            @(negedge clk);
            while (tx_empty !== 1'b1 ||
                   tx_busy !== 1'b0 ||
                   dut.tx_state !== dut.TX_IDLE)
                @(negedge clk);
        end
    endtask

    // External UART frame generation
    task send_external_byte;
        input [7:0] data;
        input stop_bit;
        integer j;
        begin
            @(negedge clk);
            external_rx = 0;
            repeat (CLKS_PER_BIT) @(negedge clk);

            for (j = 0; j < 8; j = j + 1) begin
                external_rx = data[j];
                repeat (CLKS_PER_BIT) @(negedge clk);
            end

            external_rx = stop_bit;
            repeat (CLKS_PER_BIT) @(negedge clk);
            external_rx = 1;
        end
    endtask

    // Verify error counts
    task check_errors;
        input integer expected_overrun;
        input integer expected_framing;
        begin
            if (overrun_count !== expected_overrun ||
                framing_count !== expected_framing)
                $fatal(1,
                    "Errors: overrun=%0d (expected %0d), framing=%0d (expected %0d)",
                    overrun_count, expected_overrun,
                    framing_count, expected_framing);
        end
    endtask

    // Verify idle controller
    task check_idle;
        begin
            if (tx_empty !== 1'b1 || rx_empty !== 1'b1 ||
                tx_full !== 1'b0 || rx_full !== 1'b0 ||
                tx_busy !== 1'b0 || tx !== 1'b1 ||
                dut.tx_state !== dut.TX_IDLE ||
                dut.rx_busy !== 1'b0)
                $fatal(1, "Controller not idle");
        end
    endtask

    // Verify reset state
    task check_reset;
        begin
            check_idle();
            check_errors(0, 0);

            if (rx_rd_data !== 8'h00 ||
                rx_overrun !== 1'b0 ||
                framing_error !== 1'b0)
                $fatal(1, "Incorrect reset state");
        end
    endtask

    // Main test sequence
    initial begin

        rst = 1;
        tx_wr_en = 0;
        tx_wr_data = 0;
        rx_rd_en = 0;
        loopback_en = 1;
        external_rx = 1;

        // TEST 1: Reset verification
        repeat (5) @(negedge clk);
        rst = 0;
        check_reset();
        $display("TEST 1 PASSED: Reset verification");

        // TEST 2: Single-byte transfer
        write_byte(8'hA5);
        read_check(8'hA5);
        wait_tx_idle();
        check_idle();
        check_errors(0, 0);
        $display("TEST 2 PASSED: Single-byte transfer");

        // TEST 3: Second-byte transfer
        write_byte(8'h96);
        read_check(8'h96);
        wait_tx_idle();
        check_idle();
        check_errors(0, 0);
        $display("TEST 3 PASSED: Second-byte transfer");

        // TEST 4: Burst transmission and ordering
        for (i = 0; i < FIFO_DEPTH; i = i + 1)
            write_byte(i[7:0]);

        for (i = 0; i < FIFO_DEPTH; i = i + 1)
            read_check(i[7:0]);

        wait_tx_idle();
        check_idle();
        check_errors(0, 0);
        $display("TEST 4 PASSED: Burst transmission and ordering");

        // TEST 5: TX FIFO overflow protection
        write_byte(8'hA5);
        wait (tx_busy === 1'b1);

        for (i = 0; i < FIFO_DEPTH; i = i + 1)
            write_byte(i[7:0]);

        if (tx_full !== 1'b1)
            $fatal(1, "TX FIFO should be full");

        force_write_byte(8'hFF);

        if (tx_full !== 1'b1)
            $fatal(1, "Incorrect TX full flag");

        read_check(8'hA5);

        for (i = 0; i < FIFO_DEPTH; i = i + 1)
            read_check(i[7:0]);

        wait_tx_idle();
        repeat (12 * CLKS_PER_BIT) @(negedge clk);
        check_idle();
        check_errors(0, 0);
        $display("TEST 5 PASSED: TX overflow protection");

        // TEST 6: RX FIFO full detection
        loopback_en = 0;
        repeat (CLKS_PER_BIT) @(negedge clk);

        for (i = 0; i < FIFO_DEPTH; i = i + 1)
            send_external_byte(i[7:0], 1'b1);

        if (rx_full !== 1'b1 || rx_empty !== 1'b0)
            $fatal(1, "Incorrect RX FIFO flags");

        check_errors(0, 0);
        $display("TEST 6 PASSED: RX FIFO full detection");

        // TEST 7: RX overrun and data preservation
        send_external_byte(8'hAA, 1'b1);
        send_external_byte(8'hBB, 1'b1);

        check_errors(2, 0);

        if (rx_full !== 1'b1)
            $fatal(1, "RX FIFO should remain full");

        for (i = 0; i < FIFO_DEPTH; i = i + 1)
            read_check(i[7:0]);

        check_idle();

        // Verify recovery
        send_external_byte(8'hC3, 1'b1);
        read_check(8'hC3);
        check_idle();
        check_errors(2, 0);
        $display("TEST 7 PASSED: RX overrun and recovery");

        // TEST 8: Framing error and recovery
        send_external_byte(8'h42, 1'b0);
        repeat (CLKS_PER_BIT) @(negedge clk);

        check_errors(2, 1);

        if (rx_empty !== 1'b1)
            $fatal(1, "Invalid frame entered RX FIFO");

        send_external_byte(8'h7E, 1'b1);
        read_check(8'h7E);
        check_idle();
        check_errors(2, 1);
        $display("TEST 8 PASSED: Framing error and recovery");

        // TEST 9: Randomized burst testing
        loopback_en = 1;
        repeat (CLKS_PER_BIT) @(negedge clk);

        overrun_before = overrun_count;
        framing_before = framing_count;
        total_bytes = 0;

        while (total_bytes < 512) begin
            burst_size = $urandom_range(FIFO_DEPTH, 1);

            if (total_bytes + burst_size > 512)
                burst_size = 512 - total_bytes;

            for (i = 0; i < burst_size; i = i + 1) begin
                expected_data[i] = $urandom_range(255, 0);
                write_byte(expected_data[i]);
            end

            for (i = 0; i < burst_size; i = i + 1)
                read_check(expected_data[i]);

            if (rx_empty !== 1'b1)
                $fatal(1, "Unexpected queued data");

            total_bytes = total_bytes + burst_size;
        end

        wait_tx_idle();
        repeat (12 * CLKS_PER_BIT) @(negedge clk);
        check_idle();
        check_errors(overrun_before, framing_before);
        $display("TEST 9 PASSED: 512 randomized bytes");

        // TEST 10: Reset during active communication
        write_byte(8'hA5);
        wait (tx_busy === 1'b1);

        write_byte(8'hB6);
        write_byte(8'hC7);
        write_byte(8'hD8);

        repeat (3 * CLKS_PER_BIT) @(negedge clk);

        if (tx_busy !== 1'b1 ||
            dut.rx_busy !== 1'b1 ||
            tx_empty !== 1'b0)
            $fatal(1, "Incorrect pre-reset state");

        rst = 1;
        repeat (5) @(negedge clk);
        check_reset();
        rst = 0;

        repeat (20 * CLKS_PER_BIT) @(negedge clk);
        check_idle();
        check_errors(0, 0);

        // Verify post-reset recovery
        write_byte(8'hF9);
        read_check(8'hF9);

        wait_tx_idle();
        repeat (12 * CLKS_PER_BIT) @(negedge clk);
        check_idle();
        check_errors(0, 0);
        $display("TEST 10 PASSED: Reset during communication");

        $display("");
        $display("ALL UART CONTROLLER TESTS PASSED");
        $display("10/10 tests passed");
        $display("512 randomized bytes verified");
        $finish;
    end

endmodule
