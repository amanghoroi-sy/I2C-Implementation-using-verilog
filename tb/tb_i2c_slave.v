
`timescale 1ns/1ps

module tb_i2c_slave;

    reg clk;
    reg rst;
    reg scl;

    tri1 sda;

    reg master_sda_low;

    // Slave address = 0x50
    i2c_slave #(
        .SLAVE_ADDR(7'h50)
    ) dut (
        .clk(clk),
        .rst(rst),
        .sck(scl),
        .sda(sda)
    );

    // Master-side open-drain SDA driver
    assign sda = master_sda_low ? 1'b0 : 1'bz;

    // 50 MHz system clock
    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    // Wait for internal clock cycles
    task wait_clocks;
        input integer count;
        integer i;
        begin
            for (i = 0; i < count; i = i + 1)
                @(posedge clk);
        end
    endtask

    // Generate I2C START condition
    task i2c_start;
        begin
            scl = 1;
            master_sda_low = 0;
            wait_clocks(10);

            master_sda_low = 1;
            wait_clocks(10);

            $display("START condition generated");
        end
    endtask

    // Transmit one byte, MSB first
    task send_byte;
        input [7:0] tx_byte;
        integer i;
        begin
            for (i = 7; i >= 0; i = i - 1) begin

                // SCL LOW: prepare data
                scl = 0;
                master_sda_low = ~tx_byte[i];
                wait_clocks(10);

                // SCL HIGH: slave samples data
                scl = 1;
                wait_clocks(10);

                // End clock pulse
                scl = 0;
                wait_clocks(10);
            end
        end
    endtask

    // Release SDA and check slave ACK
    task check_ack;
        begin
            // Master releases SDA
            scl = 0;
            master_sda_low = 0;
            wait_clocks(10);

            // Ninth clock: slave should pull SDA LOW
            scl = 1;
            wait_clocks(10);

            if (sda !== 1'b0) begin
                $display("FAIL: Slave did not generate ACK");
                $fatal;
            end
            else begin
                $display("PASS: Slave ACK received");
            end

            // Complete ACK clock
            scl = 0;
            wait_clocks(15);

            // Release SDA after ACK
            master_sda_low = 0;
            wait_clocks(5);
        end
    endtask

    // Generate I2C STOP condition
    task i2c_stop;
        begin
            scl = 0;
            master_sda_low = 1;
            wait_clocks(10);

            scl = 1;
            wait_clocks(10);

            master_sda_low = 0;
            wait_clocks(15);

            $display("STOP condition generated");
        end
    endtask

    // Main test sequence
    initial begin
        
        $dumpfile("tb_i2c_slave.vcd");
        $dumpvars(0, tb_i2c_slave);
        
        rst = 0;
        scl = 1;
        master_sda_low = 0;

        wait_clocks(10);
        rst = 1;
        wait_clocks(10);

        $display("--------------------------------");
        $display("I2C SLAVE TEST STARTED");
        $display("--------------------------------");

        // START
        i2c_start();

        // Slave address + WRITE
        send_byte(8'hA0);
        check_ack();

        $display("Address transmission completed");

        // Register address
        send_byte(8'h10);
        check_ack();

        $display("Register address transmission completed");

        // Data byte
        send_byte(8'hA5);
        check_ack();

        $display("Data transmission completed");

        // STOP
        i2c_stop();

        wait_clocks(20);

        // Verify internal slave memory
        if (dut.mem[8'h10] === 8'hA5) begin
            $display("PASS: Memory[0x10] = 0xA5");
        end
        else begin
            $display("FAIL: Memory[0x10] = %h",
                     dut.mem[8'h10]);
            $fatal;
        end

        $display("--------------------------------");
        $display("I2C SLAVE TEST PASSED");
        $display("--------------------------------");

        $finish;
    end

    // Simulation timeout
    initial begin
        #1000000;
        $display("FAIL: Simulation timeout");
        $fatal;
    end

endmodule
