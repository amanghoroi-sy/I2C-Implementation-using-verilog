
`timescale 1ns/1ps

module tb_i2c_master;

    reg clk;
    reg rst_n;
    reg start;
    reg [6:0] addr;
    reg [7:0] data;
    reg [7:0] data_in;
    reg last_byte;
    reg data_valid;
    reg rw;
    reg restart;

    wire data_ready;
    wire [7:0] data_out;
    wire data_out_valid;
    wire busy;
    wire ack_error;
    wire [7:0] rx_data;

    // Open-drain I2C bus with pull-ups
    tri1 scl;
    tri1 sda;

    // Testbench slave ACK driver
    reg slave_sda_low;

    assign sda = slave_sda_low ? 1'b0 : 1'bz;

    // DUT
    i2c_master #(
        .CLK_DIV(4),
        .STRETCH_TIMEOUT(500)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .addr(addr),
        .data(data),
        .data_in(data_in),
        .last_byte(last_byte),
        .data_valid(data_valid),
        .data_ready(data_ready),
        .data_out(data_out),
        .data_out_valid(data_out_valid),
        .scl(scl),
        .sda(sda),
        .busy(busy),
        .rw(rw),
        .ack_error(ack_error),
        .rx_data(rx_data),
        .restart(restart)
    );

    // Clock generation: 50 MHz
    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    // Reset and initial values
    initial begin
        
        $dumpfile("tb_i2c_master.vcd");
        $dumpvars(0, tb_i2c_master);

        rst_n = 0;
        start = 0;
        addr = 7'h50;
        data = 8'h00;
        data_in = 8'hA5;
        last_byte = 1'b1;
        data_valid = 0;
        rw = 0;
        restart = 0;
        slave_sda_low = 0;

        #100;
        rst_n = 1;

        #100;

        $display("--------------------------------");
        $display("I2C MASTER TEST STARTED");
        $display("--------------------------------");

        // Start transaction
        @(negedge clk);
        start = 1;

        @(negedge clk);
        start = 0;

        // Wait for address ACK and data request
        wait(data_ready == 1'b1);

        $display("Address ACK received");
        $display("Master requesting transmit data");

        // Provide data to master
        @(negedge clk);
        data_valid = 1;
        data_in = 8'hA5;

        wait(data_ready == 1'b0);

        @(negedge clk);
        data_valid = 0;

        $display("Data 0xA5 accepted by master");

        // Wait for transaction completion
        wait(busy == 1'b1);
        wait(busy == 1'b0);

        #100;

        if (ack_error == 0) begin
            $display("PASS: No ACK error detected");
        end
        else begin
            $display("FAIL: ACK error detected");
            $fatal;
        end

        if (scl === 1'b1 && sda === 1'b1) begin
            $display("PASS: I2C bus released after STOP");
        end
        else begin
            $display("FAIL: I2C bus not released");
            $fatal;
        end

        $display("--------------------------------");
        $display("I2C MASTER TEST COMPLETED");
        $display("--------------------------------");

        $finish;
    end

    // Simulated slave ACK behaviour
    integer bit_count;
    integer byte_count;

    reg [7:0] received_byte;

    initial begin
        bit_count = 0;
        byte_count = 0;
        received_byte = 0;
    end

    // Detect START condition
    always @(negedge sda) begin
        if (scl === 1'b1) begin
            bit_count = 0;
            received_byte = 0;
        end
    end

    // Sample transmitted bits on SCL rising edges
    always @(posedge scl) begin
        if (rst_n && busy) begin

            if (bit_count < 8) begin
                received_byte = {received_byte[6:0], sda};
                bit_count = bit_count + 1;
            end
            else if (bit_count == 8) begin

                if (byte_count == 0) begin
                    if (received_byte !== 8'hA0) begin
                        $display("FAIL: Address byte incorrect: %h",
                                 received_byte);
                        $fatal;
                    end

                    $display("PASS: Address byte = 0xA0");
                end

                else if (byte_count == 1) begin
                    if (received_byte !== 8'hA5) begin
                        $display("FAIL: Data byte incorrect: %h",
                                 received_byte);
                        $fatal;
                    end

                    $display("PASS: Data byte = 0xA5");
                end

                byte_count = byte_count + 1;
                bit_count = bit_count + 1;
            end
        end
    end

    // Pull SDA low during the ninth clock for ACK
    always @(negedge scl) begin
        if (rst_n && busy) begin

            if (bit_count == 8) begin
                slave_sda_low = 1'b1;
            end

            else if (bit_count == 9) begin
                slave_sda_low = 1'b0;
                bit_count = 0;
                received_byte = 0;
            end
        end
    end

    // Simulation timeout
    initial begin
        #1000000;
        $display("FAIL: Simulation timeout");
        $fatal;
    end

endmodule
