
`timescale 1ns/1ps

module uart_tx_tb;

    localparam CLKS_PER_BIT = 434;
    localparam HALF_BIT = 217;
    localparam CLK_PERIOD = 20;
    localparam BIT_PERIOD = CLKS_PER_BIT * CLK_PERIOD;

    reg clk;
    reg rst;
    reg tx_start;
    reg [7:0] tx_data;

    wire tx;
    wire tx_busy;
    wire tx_done;

    uart_tx dut1 (
        .clk(clk),
        .rst(rst),
        .tx_start(tx_start),
        .tx_data(tx_data),
        .tx(tx),
        .tx_busy(tx_busy),
        .tx_done(tx_done)
    );

    initial begin
        clk = 1'b0;
    end

    always #(CLK_PERIOD / 2) clk = ~clk;

    initial begin
        $dumpfile("sim/uart_tx.vcd");
        $dumpvars(0, uart_tx_tb);

        rst = 1'b1;
        tx_start = 1'b0;
        tx_data = 8'b0;

        repeat (2) @(negedge clk);
        rst = 1'b0;

        test_uart(8'h55);
        test_uart(8'hAA);
        test_uart(8'h00);
        test_uart(8'hFF);
        test_uart(8'hA3);

        test_data_latching();

        test_busy_rejection();

        test_reset_during_tx();

        test_exact_timing();

        $display("ALL UART TESTS PASSED");
        $finish;
    end

    task send_byte;
        input [7:0] data;

        begin
            // Wait for a falling clock edge
            @(negedge clk);

            // Assign data to tx_data
            tx_data = data;

            // Assert tx_start
            tx_start = 1'b1;

            // Wait for a falling clock edge
            @(negedge clk);

            // Deassert tx_start
            tx_start = 1'b0;
        end
    endtask

    task verify_frame;
        input [7:0] expected_data;
        integer i;

        begin
            @(negedge tx);

            repeat (HALF_BIT) @(negedge clk);

            if (tx === 1'b0) begin
                $display("PASS: Start bit");
            end else begin
                $fatal(1, "Incorrect start bit");
            end

            for (i = 0; i < 8; i = i + 1) begin
                repeat (CLKS_PER_BIT) @(negedge clk);

                if (tx === expected_data[i]) begin
                    $display("PASS: Data bit %0d", i);
                end else begin
                    $fatal(1, "Incorrect data bit %0d", i);
                end
            end

            repeat (CLKS_PER_BIT) @(negedge clk);

            if (tx === 1'b1 && tx_busy === 1'b1 && tx_done === 1'b0) begin
                $display("PASS: Stop bit");
            end else begin
                $fatal(1, "Incorrect stop bit or status signals");
            end

            repeat (HALF_BIT) @(negedge clk);

            if (tx === 1'b1 && tx_busy === 1'b1 && tx_done === 1'b0) begin
                $display("PASS: No premature completion");
            end else begin
                $fatal(1, "Incorrect status before completion");
            end

            @(negedge clk);

            if (tx === 1'b1 && tx_busy === 1'b0 && tx_done === 1'b1) begin
                $display("PASS: Correct frame completion");
            end else begin
                $fatal(1, "Incorrect completion timing");
            end

            @(negedge clk);

            if (tx === 1'b1 && tx_busy === 1'b0 && tx_done === 1'b0) begin
                $display("PASS: Single-cycle done pulse");
            end else begin
                $fatal(1, "Incorrect done pulse duration");
            end
        end
    endtask

    task test_uart;
        input [7:0] data;

        begin
            $display("Testing byte: %h", data);

            fork
                send_byte(data);
                verify_frame(data);
            join

            $display("PASS: Complete frame %h", data);
        end
    endtask

    initial begin
        #1000000;
        $fatal(1, "Simulation timeout");
    end

    task test_data_latching;

        begin
            $display("Testing data latching");

            fork
                begin
                    // Send 8'hA3 using send_byte
                    send_byte(8'hA3);
                    // Change tx_data to 8'hFF
                    tx_data = 8'hFF;
                end

                begin
                    // Verify that 8'hA3 is transmitted using verify_frame
                    verify_frame(8'hA3);
                end
            join

            $display("PASS: Data latching");
        end

    endtask

    task test_busy_rejection;

        begin
            $display("Testing busy request rejection");

            fork
                begin
                    send_byte(8'hA3);
                    repeat (CLKS_PER_BIT) @(negedge clk);
                    send_byte(8'hFF);
                end

                begin
                    verify_frame(8'hA3);
                end
            join

            repeat (CLKS_PER_BIT) begin
                @(negedge clk);

                if (tx !== 1'b1 || tx_busy !== 1'b0 || tx_done !== 1'b0) begin
                    $fatal(1, "Unexpected transmission after busy request");
                end
            end

            $display("PASS: Busy request rejection");
        end

    endtask

    task test_reset_during_tx;

        begin
            $display("Testing reset during transmission");

            // Send 8'h00
            send_byte(8'h00);

            // Wait three full bit periods
            repeat (3 * CLKS_PER_BIT) @(negedge clk);

            // Verify that the transmitter is busy
            if (tx_busy !== 1'b1 || tx !== 1'b0 || tx_done !== 1'b0) begin
                $fatal(1, "Incorrect status before reset");
            end

            // Assert reset
            rst = 1'b1;

            // Wait two falling clock edges
            repeat (2) @(negedge clk);

            // Verify tx, tx_busy and tx_done
            if (tx !== 1'b1 || tx_busy !== 1'b0 || tx_done !== 1'b0) begin
                $fatal(1, "Transmitter failed to reset");
            end

            // Deassert reset
            rst = 1'b0;

            // Verify recovery using test_uart(8'hA3)
            test_uart(8'hA3);

            $display("PASS: Reset during transmission");
        end

    endtask

    

    task test_exact_timing;

        time previous_time;
        time current_time;
        integer i;

        begin
            $display("Testing exact bit timing");

            fork
                begin
                    // Send 8'h55
                    send_byte(8'h55);
                end

                begin
                    // Wait for the falling edge of the start bit
                    @(negedge tx);

                    // Record the initial timestamp
                    previous_time = $time;

                    // Loop 9 times
                    for (i = 0; i < 9; i = i + 1) begin

                        // 1. Wait for the next tx transition
                        @(tx);

                        // 2. Record the current timestamp
                        current_time = $time;

                        // 3. Verify the elapsed time is correct
                        if ((current_time - previous_time) !== BIT_PERIOD) begin
                            $fatal(1, "Interval %0d: Expected %0d ns, got %0d ns",
                                i, BIT_PERIOD, current_time - previous_time);
                        end

                        // 4. Update previous_time
                        previous_time = current_time;
                    end

                    //check stop bit
                    // Check stop bit
                @(posedge tx_done);
                current_time = $time;

                if ((current_time - previous_time) !== BIT_PERIOD) begin
                    $fatal(1, "Incorrect stop bit duration: Expected %0d ns, got %0d ns",
                        BIT_PERIOD, current_time - previous_time);
                end

                // Verify final transmitter status
                @(negedge clk);

                if (tx !== 1'b1 || tx_busy !== 1'b0 || tx_done !== 1'b1) begin
                    $fatal(1, "Incorrect transmitter status after completion");
                end

                // Verify done pulse clears
                @(negedge clk);

                if (tx_done !== 1'b0) begin
                    $fatal(1, "Done pulse failed to clear");
                end

                end
            join

            $display("PASS: Exact bit timing");
        end

    endtask

endmodule
