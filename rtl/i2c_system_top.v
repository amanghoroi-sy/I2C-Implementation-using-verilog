
module i2c_system_top #(
    parameter [6:0] SLAVE_ADDR = 7'h50
)(
    input wire clk,
    input wire rst_n,

    // Master control
    input wire start,
    input wire [6:0] addr,
    input wire rw,

    // Master transmit interface
    input wire [7:0] data_in,
    input wire data_valid,
    input wire last_byte,
    output wire data_ready,

    // Master receive interface
    output wire [7:0] data_out,
    output wire data_out_valid,

    // Status
    output wire busy,
    output wire ack_error,

    // Shared I2C bus
    inout wire scl,
    inout wire sda
);

    wire [7:0] rx_data;

    // I2C MASTER
    i2c_master master_inst (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .addr(addr),
        .data(8'b0),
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
        .rx_data(rx_data)
    );

    // I2C SLAVE
    i2c_slave #(
        .SLAVE_ADDR(SLAVE_ADDR)
    ) slave_inst (
        .clk(clk),
        .rst(rst_n),
        .sck(scl),
        .sda(sda)
    );

endmodule
