`timescale 1ns/1ps

module uart_rx_tb;

    localparam CLK_PERIOD = 20;
    localparam CLKS_PER_BIT = 434;
    localparam BIT_PERIOD = CLK_PERIOD * CLKS_PER_BIT;

    reg clk;
    reg rst;
    reg rx;

    wire [7:0] rx_data;
    wire rx_valid;
    wire rx_busy;
    wire framing_error;

    integer valid_count;
    integer error_count;
    reg [7:0] last_data;

    integer test_byte;

    reg prev_valid;
    reg prev_error;

    uart_rx #(
        .CLKS_PER_BIT(CLKS_PER_BIT)
    ) dut1(
        .clk(clk),
        .rst(rst),
        .rx(rx),
        .rx_data(rx_data),
        .rx_valid(rx_valid),
        .rx_busy(rx_busy),
        .framing_error(framing_error)
    );

    initial begin
        clk = 1'b0;
    end

    always #(CLK_PERIOD / 2) clk = ~clk;

    initial begin
        rx = 1'b1;
        rst = 1'b1;

        repeat (5) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;

        repeat (2) @(negedge clk);

        // Test 1: Bit ordering
        send_uart_byte(8'h96, 1'b1);
        check_rx(1, 0, 8'h96, 1'b0);

        // Test 2: All zeros
        @(negedge clk);
        send_uart_byte(8'h00, 1'b1);
        check_rx(2, 0, 8'h00, 1'b0);

        // Test 3: All ones
        @(negedge clk);
        send_uart_byte(8'hFF, 1'b1);
        check_rx(3, 0, 8'hFF, 1'b0);

        // Test 4: Alternating bits
        @(negedge clk);
        send_uart_byte(8'h55, 1'b1);
        check_rx(4, 0, 8'h55, 1'b0);

        // Test 5: Opposite alternating bits
        @(negedge clk);
        send_uart_byte(8'hAA, 1'b1);
        check_rx(5, 0, 8'hAA, 1'b0);

        // Test 6: Back-to-back frames
        @(negedge clk);
        send_uart_byte(8'h37, 1'b1);
        send_uart_byte(8'hC2, 1'b1);
        check_rx(7, 0, 8'hC2, 1'b0);

        // Test 7: Exhaustive data verification
        for (test_byte = 0; test_byte < 256; test_byte = test_byte + 1) begin
            @(negedge clk);
            send_uart_byte(test_byte[7:0], 1'b1);
            check_rx(8 + test_byte, 0, test_byte[7:0], 1'b0);
        end

        // Test 8: False start rejection

        // Align to falling clock edge
        @(negedge clk);

        // Drive RX LOW
        rx = 1'b0;

        // Hold LOW for 100 clock cycles
        repeat (100) @(negedge clk);

        // Return RX HIGH
        rx = 1'b1;

        // Wait one full bit period
        repeat (CLKS_PER_BIT) @(negedge clk);

        // Check that no byte or framing error was generated
        check_rx(263, 0, 8'hFF, 1'b0);


        // Test 9: Recovery after false start

        // Align to falling clock edge
        @(negedge clk);

        // Transmit a valid 0xB3 frame
        send_uart_byte(8'hB3, 1'b1);

        // Check that the receiver successfully received it
        check_rx(264, 0, 8'hB3, 1'b0);

        // Test 10: Invalid stop bit
        @(negedge clk);
        send_uart_byte(8'h42, 1'b0);
        check_rx(264, 1, 8'hB3, 1'b0);

        // Verify that rx_data remains unchanged
        if (rx_data !== 8'hB3) begin
            $fatal(1, "Invalid frame corrupted rx_data: 0x%h", rx_data);
        end


        // Test 11: Stuck-low rejection
        rx = 1'b0;
        repeat (20 * CLKS_PER_BIT) @(negedge clk);
        check_rx(264, 1, 8'hB3, 1'b0);

        // Verify that rx_data remains unchanged
        if (rx_data !== 8'hB3) begin
            $fatal(1, "Stuck-low condition corrupted rx_data: 0x%h", rx_data);
        end


        // Test 12: Recovery after framing error
        @(negedge clk);
        rx = 1'b1;
        repeat (CLKS_PER_BIT) @(negedge clk);
        send_uart_byte(8'h7E, 1'b1);
        check_rx(265, 1, 8'h7E, 1'b0);
        

        // Test 13: Reset during active reception
        @(negedge clk);

        // Generate start bit
        rx = 1'b0;
        repeat (CLKS_PER_BIT) @(negedge clk);

        // Generate three data bits: HIGH, LOW, HIGH
        rx = 1'b1;
        repeat (CLKS_PER_BIT) @(negedge clk);

        rx = 1'b0;
        repeat (CLKS_PER_BIT) @(negedge clk);

        rx = 1'b1;
        repeat (CLKS_PER_BIT) @(negedge clk);

        // Verify active reception
        if (rx_busy !== 1'b1) begin
            $fatal(1, "Receiver not busy before reset");
        end

        // Assert reset and return RX to idle
        rst = 1'b1;
        rx = 1'b1;

        // Hold reset for five rising clock edges
        repeat (5) @(posedge clk);
        @(negedge clk);

        // Verify monitor counters, last_data and rx_busy
        check_rx(0, 0, 8'h00, 1'b0);

        // Directly verify DUT outputs
        if (rx_data !== 8'h00 ||
            rx_valid !== 1'b0 ||
            framing_error !== 1'b0) begin
            $fatal(1, "Receiver outputs not cleared after reset");
        end

        // Deassert reset
        rst = 1'b0;


        // Test 14: Recovery after reset
        repeat (2) @(negedge clk);

        send_uart_byte(8'hA7, 1'b1);
        check_rx(1, 0, 8'hA7, 1'b0);

        // Test 15: Faster transmitter
        @(negedge clk);
        send_uart_byte_custom(8'h55, 1'b1, 8506);
        check_rx(2, 0, 8'h55, 1'b0);


        // Test 16: Slower transmitter
        @(negedge clk);
        send_uart_byte_custom(8'hAA, 1'b1, 8854);
        check_rx(3, 0, 8'hAA, 1'b0);

        // Test 17: Start 5 ns after falling edge
        @(negedge clk);
        #5;
        send_uart_byte_custom(8'hD3, 1'b1, BIT_PERIOD);
        check_rx(4, 0, 8'hD3, 1'b0);


        // Test 18: Start 9 ns after falling edge
        @(negedge clk);
        #9;
        send_uart_byte_custom(8'h69, 1'b1, BIT_PERIOD);
        check_rx(5, 0, 8'h69, 1'b0);


        // Test 19: Start 11 ns after falling edge
        @(negedge clk);
        #11;
        send_uart_byte_custom(8'hE2, 1'b1, BIT_PERIOD);
        check_rx(6, 0, 8'hE2, 1'b0);

        $finish;

    end

    task send_uart_byte;
        input [7:0] data;
        input stop_bit;
        integer i;

        begin
            // Generate the start bit and hold it for one bit period
            rx = 1'b0;
            repeat (CLKS_PER_BIT) @(negedge clk);

            // Iterate through all eight data bits, LSB first
            for (i = 0; i < 8; i = i + 1) begin
                rx = data[i];
                repeat (CLKS_PER_BIT) @(negedge clk);
            end

            rx = stop_bit;
            repeat (CLKS_PER_BIT) @(negedge clk);

        end
    endtask

    always @(negedge clk) begin

        if (rst) begin
            valid_count = 0;
            error_count = 0;
            last_data = 8'b0;
        end else begin
            if (rx_valid) begin
                valid_count = valid_count + 1;
                last_data = rx_data;
            end
            if (framing_error) begin
                error_count = error_count + 1;
            end
        end

    end

    task check_rx;
        input integer expected_valid;
        input integer expected_error;
        input [7:0] expected_data;
        input expected_busy;

        begin
            // Wait 1 ns to avoid a race with the monitor
            #1;

            // Compare valid_count against expected_valid
            if (valid_count !== expected_valid) begin
                $fatal(1, "Expected valid_count = %0d, received %0d",
                    expected_valid, valid_count);
            end

            // Compare error_count against expected_error
            if (error_count !== expected_error) begin
                $fatal(1, "Expected error_count = %0d, received %0d",
                    expected_error, error_count);
            end

            // Compare last_data against expected_data
            if (last_data !== expected_data) begin
                $fatal(1, "Expected data = 0x%h, received 0x%h",
                    expected_data, last_data);
            end

            // Compare rx_busy against expected_busy
            if (rx_busy !== expected_busy) begin
                $fatal(1, "Expected rx_busy = %b, received %b",
                    expected_busy, rx_busy);
            end

            // Print a successful check message
            $display("PASS: valid=%0d, errors=%0d, data=0x%h, busy=%b",
                    valid_count, error_count, last_data, rx_busy);

        end
    endtask

    task send_uart_byte_custom;
        input [7:0] data;
        input stop_bit;
        input integer bit_duration;
        integer i;

        begin
            // Generate the start bit
            rx = 1'b0;
            #(bit_duration);

            // Iterate through eight data bits, LSB first
            for (i = 0; i < 8; i = i + 1) begin
                rx = data[i];
                #(bit_duration);
            end

            // Generate the stop bit
            rx = stop_bit;
            #(bit_duration);

        end
    endtask


    always @(negedge clk) begin
        if (rst) begin
            prev_valid = 1'b0;
            prev_error = 1'b0;
        end else begin
            // Check for consecutive valid cycles
            if (prev_valid && rx_valid) begin
                $fatal(1, "rx_valid asserted for multiple cycles");
            end

            // Check for consecutive error cycles
            if (prev_error && framing_error) begin
                $fatal(1, "framing_error asserted for multiple cycles");
            end

            // Check for simultaneous valid and error
            if (rx_valid && framing_error) begin
                $fatal(1, "rx_valid and framing_error asserted simultaneously");
            end

            // Store current values for the next cycle
            prev_valid = rx_valid;
            prev_error = framing_error;
        end
    end



    time start_time;
    time end_time;

    initial begin
        forever begin
            @(posedge rx_busy);
            start_time = $time;

            @(negedge rx_busy);
            end_time = $time;

            #1;

            if (rx_valid || framing_error) begin
                if ((end_time - start_time) !== 82460) begin
                    $fatal(1, "Incorrect RX latency: expected 82460 ns, got %0d ns",
                        end_time - start_time);
                end
            end
        end
    end



   
endmodule