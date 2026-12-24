
`timescale 1ns/1ps

module tb_i2c_system;

    reg clk;
    reg rst_n;

    reg start;
    reg [6:0] addr;
    reg rw;

    reg [7:0] data_in;
    reg data_valid;
    reg last_byte;

    wire data_ready;
    wire [7:0] data_out;
    wire data_out_valid;

    wire busy;
    wire ack_error;

    // Open-drain I2C bus with pull-ups
    tri1 scl;
    tri1 sda;

    // DUT
    i2c_system_top #(
        .SLAVE_ADDR(7'h50)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),

        .start(start),
        .addr(addr),
        .rw(rw),

        .data_in(data_in),
        .data_valid(data_valid),
        .last_byte(last_byte),

        .data_ready(data_ready),
        .data_out(data_out),
        .data_out_valid(data_out_valid),

        .busy(busy),
        .ack_error(ack_error),

        .scl(scl),
        .sda(sda)
    );

    // 50 MHz clock
    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    // Send one byte to the master
    task send_master_byte;

        input [7:0] tx_data;
        input final_byte;

        begin
            wait(data_ready == 1'b1);

            @(negedge clk);

            data_in = tx_data;
            last_byte = final_byte;
            data_valid = 1'b1;

            // Wait until master accepts the byte
            wait(data_ready == 1'b0);

            @(negedge clk);
            data_valid = 1'b0;

            $display("Master accepted byte: %h", tx_data);
        end

    endtask

    // Main test sequence
    initial begin

        // Generate waveform file
        $dumpfile("tb_i2c_system.vcd");
        $dumpvars(0, tb_i2c_system);

        // Initial values
        rst_n = 0;

        start = 0;
        addr = 7'h50;
        rw = 0;

        data_in = 8'h00;
        data_valid = 0;
        last_byte = 0;

        // Reset
        #200;
        rst_n = 1;

        #200;

        $display("--------------------------------");
        $display("I2C SYSTEM TEST STARTED");
        $display("--------------------------------");

        // Start write transaction
        @(negedge clk);
        start = 1;

        @(negedge clk);
        start = 0;

        // First byte: register address
        send_master_byte(8'h10, 1'b0);

        // Second byte: actual data
        send_master_byte(8'hA5, 1'b1);

        // Wait for transaction completion
        wait(busy == 1'b0);

        #500;

        // Check ACK error
        if (ack_error !== 1'b0) begin
            $display("FAIL: ACK error detected");
            $fatal;
        end

        $display("PASS: No ACK errors");

        // Check slave memory
        if (dut.slave_inst.mem[8'h10] !== 8'hA5) begin
            $display("FAIL: Memory write incorrect");
            $display("Expected: A5");
            $display("Actual: %h",
                     dut.slave_inst.mem[8'h10]);
            $fatal;
        end

        $display("PASS: Slave memory[0x10] = 0xA5");

        // Check bus idle state
        if (scl !== 1'b1 || sda !== 1'b1) begin
            $display("FAIL: I2C bus not idle");
            $fatal;
        end

        $display("PASS: I2C bus returned to idle");

        $display("--------------------------------");
        $display("I2C SYSTEM TEST PASSED");
        $display("--------------------------------");

        $finish;

    end

    // Simulation timeout
    initial begin
        #10000000;
        $display("FAIL: Simulation timeout");
        $fatal;
    end

endmodule
