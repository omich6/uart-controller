
`timescale 1ns/1ps

module sync_fifo_tb;

    localparam CLK_PERIOD = 20;
    localparam DATA_WIDTH = 8;
    localparam DEPTH = 4;

    reg clk;
    reg rst;
    reg wr_en;
    reg rd_en;
    reg [DATA_WIDTH-1:0] wr_data;

    wire [DATA_WIDTH-1:0] rd_data;
    wire full;
    wire empty;

    integer i;
    integer j;

    // Reference model
    reg [DATA_WIDTH-1:0] model_mem [0:DEPTH-1];
    integer model_count;

    reg model_wr_accept;
    reg model_rd_accept;

    reg [DATA_WIDTH-1:0] expected_rd_data;

    // DUT instantiation
    sync_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH)
    ) dut (
        .clk(clk),
        .rst(rst),
        .wr_en(wr_en),
        .rd_en(rd_en),
        .wr_data(wr_data),
        .rd_data(rd_data),
        .full(full),
        .empty(empty)
    );

    // Clock generation
    initial clk = 1'b0;

    always #(CLK_PERIOD / 2) clk = ~clk;

    // Simulation watchdog
    initial begin
        #1_000_000;
        $fatal(1, "Simulation timeout");
    end

    // Main test sequence
    initial begin
        rst = 1'b1;
        wr_en = 1'b0;
        rd_en = 1'b0;
        wr_data = 0;

        repeat (5) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;

        // Test 1: Reset
        check_flags(0,1);
        check_data(8'h00);

        $display("PASS: Test 1 - Reset");


        // Test 2: Basic write/read
        write_byte(8'hA5);
        check_flags(0,0);

        read_byte();
        check_data(8'hA5);
        check_flags(0,1);

        $display("PASS: Test 2 - Basic write/read");


        // Test 3: Fill FIFO
        write_byte(8'hA1);
        check_flags(0,0);

        write_byte(8'hB2);
        check_flags(0,0);

        write_byte(8'hC3);
        check_flags(0,0);

        write_byte(8'hD4);
        check_flags(1,0);

        $display("PASS: Test 3 - Full detection");


        // Test 4: Overflow rejection
        write_byte(8'hE5);
        check_flags(1,0);


        // Test 5: FIFO ordering
        read_byte();
        check_data(8'hA1);
        check_flags(0,0);

        read_byte();
        check_data(8'hB2);
        check_flags(0,0);

        read_byte();
        check_data(8'hC3);
        check_flags(0,0);

        read_byte();
        check_data(8'hD4);
        check_flags(0,1);

        $display("PASS: Test 4 - Overflow rejection");
        $display("PASS: Test 5 - FIFO ordering");


        // Test 6: Underflow rejection
        read_byte();
        check_data(8'hD4);
        check_flags(0,1);

        $display("PASS: Test 6 - Underflow rejection");


        // Test 7: Simultaneous read/write
        // when partially full
        write_byte(8'h11);
        write_byte(8'h22);

        simultaneous_rw(8'h33);
        check_data(8'h11);
        check_flags(0,0);

        read_byte();
        check_data(8'h22);

        read_byte();
        check_data(8'h33);
        check_flags(0,1);

        $display("PASS: Test 7 - Simultaneous read/write");


        // Test 8: Simultaneous read/write
        // when empty
        simultaneous_rw(8'h44);
        check_data(8'h33);
        check_flags(0,0);

        read_byte();
        check_data(8'h44);
        check_flags(0,1);

        $display("PASS: Test 8 - Simultaneous when empty");


        // Test 9: Simultaneous read/write
        // when full
        write_byte(8'h51);
        write_byte(8'h52);
        write_byte(8'h53);
        write_byte(8'h54);
        check_flags(1,0);

        simultaneous_rw(8'h55);
        check_data(8'h51);
        check_flags(0,0);

        read_byte();
        check_data(8'h52);

        read_byte();
        check_data(8'h53);

        read_byte();
        check_data(8'h54);
        check_flags(0,1);

        $display("PASS: Test 9 - Simultaneous when full");


        // Test 10: Repeated pointer wraparound
        write_byte(8'h00);

        for (i = 1; i <= 32; i = i + 1) begin
            simultaneous_rw(i[7:0]);
            check_data(i - 1);
            check_flags(0,0);
        end

        read_byte();
        check_data(8'h20);
        check_flags(0,1);

        $display("PASS: Test 10 - Pointer wraparound");


        // Test 11: Randomized verification
        model_count = 0;
        expected_rd_data = 8'h20;

        for (i = 0; i < 1000; i = i + 1) begin

            @(negedge clk);

            // Generate random stimulus
            wr_en = $urandom_range(1,0);
            rd_en = $urandom_range(1,0);
            wr_data = $urandom_range(255,0);

            // Determine accepted operations
            // using pre-operation occupancy
            model_wr_accept =
                wr_en && (model_count < DEPTH);

            model_rd_accept =
                rd_en && (model_count > 0);

            // Accepted read
            if (model_rd_accept) begin

                expected_rd_data = model_mem[0];

                for (j = 0; j < model_count - 1;
                     j = j + 1) begin

                    model_mem[j] = model_mem[j+1];

                end

                model_count = model_count - 1;

            end

            // Accepted write
            if (model_wr_accept) begin

                model_mem[model_count] = wr_data;
                model_count = model_count + 1;

            end

            @(posedge clk);
            #1;

            // Compare DUT against reference model
            if (rd_data !== expected_rd_data)
                $fatal(1,
                    "Random test %0d: Expected %h, received %h",
                    i, expected_rd_data, rd_data);

            if (full !== (model_count == DEPTH))
                $fatal(1,
                    "Random test %0d: Full flag mismatch",
                    i);

            if (empty !== (model_count == 0))
                $fatal(1,
                    "Random test %0d: Empty flag mismatch",
                    i);

        end

        @(negedge clk);
        wr_en = 0;
        rd_en = 0;

        // Verify all remaining randomized data
        while (model_count > 0) begin

            read_byte();
            check_data(model_mem[0]);

            for (j = 0; j < model_count - 1;
                 j = j + 1) begin

                model_mem[j] = model_mem[j+1];

            end

            model_count = model_count - 1;

            check_flags(0, model_count == 0);

        end

        check_flags(0,1);

        $display("PASS: Test 11 - 1000 randomized cycles");


        // Test 12: Reset recovery
        write_byte(8'hA1);
        write_byte(8'hB2);
        write_byte(8'hC3);

        // Reset with unread data
        @(negedge clk);
        rst = 1'b1;

        repeat (3) @(posedge clk);

        @(negedge clk);
        rst = 1'b0;

        check_flags(0,1);
        check_data(8'h00);

        // Verify normal operation after reset
        write_byte(8'hF7);

        read_byte();
        check_data(8'hF7);
        check_flags(0,1);

        $display("PASS: Test 12 - Reset recovery");

        $display("--------------------------");
        $display("ALL 12 FIFO TESTS PASSED");
        $display("--------------------------");

        $finish;

    end


    // Write request task
    task write_byte;
        input [DATA_WIDTH-1:0] data;
        begin
            @(negedge clk);
            wr_data = data;
            wr_en = 1'b1;

            @(negedge clk);
            wr_en = 1'b0;
        end
    endtask


    // Read request task
    task read_byte;
        begin
            @(negedge clk);
            rd_en = 1'b1;

            @(negedge clk);
            rd_en = 1'b0;
        end
    endtask


    // Data verification task
    task check_data;
        input [DATA_WIDTH-1:0] expected_data;
        begin
            if (rd_data !== expected_data)
                $fatal(1,
                    "Expected 0x%h, received 0x%h",
                    expected_data, rd_data);
        end
    endtask


    // Flag verification task
    task check_flags;
        input expected_full;
        input expected_empty;
        begin
            if (full !== expected_full ||
                empty !== expected_empty)

                $fatal(1,
                    "Flags: full=%b empty=%b, expected full=%b empty=%b",
                    full, empty,
                    expected_full, expected_empty);
        end
    endtask


    // Simultaneous read/write request task
    task simultaneous_rw;
        input [DATA_WIDTH-1:0] data;
        begin
            @(negedge clk);
            wr_data = data;
            wr_en = 1'b1;
            rd_en = 1'b1;

            @(negedge clk);
            wr_en = 1'b0;
            rd_en = 1'b0;
        end
    endtask

endmodule
