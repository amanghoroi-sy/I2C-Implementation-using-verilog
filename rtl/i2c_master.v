module i2c_master(
    input wire clk,
    input wire rst_n,
    input wire start,
    input wire [6:0] addr,
    input wire [7:0] data,
    input wire [7:0] data_in,
    input wire last_byte,
    input wire data_valid,
    output reg data_ready,
    output reg [7:0] data_out,
    output reg data_out_valid,    
    inout wire scl,
    inout wire sda,
    output reg busy,
    input wire rw,
    output reg ack_error,
    output reg [7:0] rx_data,
    input wire restart);

reg [4:0] state;
reg [7:0] tx_byte;
reg [7:0] rx_byte;
reg [3:0] bit_ent;
reg [7:0] data_reg;
reg sda_oe;
reg scl_oe;
reg last_byte_reg;
reg sda_meta;
reg sda_sync;
reg scl_meta;
reg scl_sync;
reg [15:0] stretch_count;
reg stretch_timeout;

parameter CLK_DIV = 250;
parameter STRETCH_TIMEOUT = 50000;

wire scl_waiting;

assign scl_waiting =
    (state == ADDR_HIGH) ||
    (state == ACK1_HIGH) ||
    (state == DATA_HIGH) ||
    (state == ACK2_HIGH) ||
    (state == READ_HIGH) ||
    (state == MASTER_NACK_HIGH)||
    (state == MASTER_ACK_HIGH);

reg [$clog2(CLK_DIV) -1 :0] clk_count;

wire clk_en;

assign clk_en = (clk_count == CLK_DIV -1);

assign sda = sda_oe ? 1'b0 : 1'bz;

assign scl = scl_oe ? 1'b0 : 1'bz;


localparam IDLE = 0,
           START = 1,
           ADDR = 2,
           ACK1 = 3,
           ACK1_HIGH = 4,
           DATA = 5,
           ACK2 = 6,
           STOP = 7,
           STOP_HIGH = 8,
           ACK2_HIGH = 9,
           ADDR_HIGH =10,
           DATA_HIGH = 11,
           STOP_RELEASE = 12,
           READ = 13,
           READ_HIGH =14,
           READ_SAMPLE =15,
           MASTER_NACK =16,
           ACK1_SAMPLE = 17,
           ACK2_SAMPLE = 18,
           MASTER_NACK_HIGH = 19,
           MASTER_NACK_LOW = 20,
           WAIT_TX_DATA =21,
           MASTER_ACK = 22,
           MASTER_ACK_HIGH = 23,
           MASTER_ACK_LOW = 24,
           RESTART_SETUP = 25,
           RESTART_HIGH = 26,
           RESTART_COND = 27;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        sda_meta <= 1'b1;
        sda_sync <= 1'b1;
        scl_sync <= 1'b1;
        scl_meta <= 1'b1;
    end

    else begin
        sda_meta <= sda;
        sda_sync <= sda_meta;
        scl_meta <= scl;
        scl_sync <= scl_meta;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        clk_count <= 0;
    end

    else if (state == IDLE) begin
        clk_count <= 0;
    end

    else if (clk_en) begin
        clk_count <= 0;
    end

    else begin
        clk_count <= clk_count + 1'b1;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        stretch_count <= 0;
        stretch_timeout <= 1'b0;
    end

    else if (state == IDLE) begin
        stretch_count <= 0;
        stretch_timeout <= 1'b0;
    end

else if (!scl_waiting || scl_sync) begin
        stretch_count <= 0;
        stretch_timeout <= 1'b0;
    end

    else if (clk_en) begin
        if (stretch_timeout) begin
            stretch_count <= stretch_count;
        end

        else if (stretch_count >= STRETCH_TIMEOUT -1) begin
            stretch_timeout <= 1'b1;
        end

        else begin
            stretch_count <= stretch_count + 1'b1;
        end
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state <= IDLE;
        scl_oe<= 1'b0;
        sda_oe <= 1'b0;
        busy <=1'b0;
        bit_ent <= 0;
        ack_error <= 0;
        data_ready <= 1'b0;
        data_out <= 8'b0;
        data_out_valid <= 1'b0;
        last_byte_reg <= 1'b0;
    end

    else if (clk_en || state == IDLE) begin
        
        data_out_valid <= 0;
        case (state)
            IDLE: begin
                scl_oe <= 1'b0;
                sda_oe <= 1'b0;
                busy <= 1'b0;
                data_ready <= 1'b0;
                if (start) begin
                    busy <= 1'b1;
                    ack_error <= 1'b0;
                    tx_byte <= {addr, rw};
                    data_reg <= data;
                    state <= START;
                end
            end

            START: begin
                scl_oe <= 1'b0;
                sda_oe <= 1'b1;
                state <= ADDR;
                bit_ent <= 7;
            end

            ADDR_HIGH: begin
                scl_oe <= 1'b0;
                if (scl_sync) begin
                    if (bit_ent == 0) begin
                        state <= ACK1;
                    end
                    else begin
                     bit_ent <= bit_ent -1;
                        state <= ADDR;
                    end
                    end
                    else if (stretch_timeout) begin
                        ack_error <= 1'b1;
                        state <= STOP;
                end
            end

            ADDR : begin
                scl_oe <= 1'b1;
                sda_oe <= ~tx_byte[bit_ent];
                state <= ADDR_HIGH;
            end

            READ: begin
                scl_oe <= 1'b1;
                sda_oe <= 1'b0;
                state <= READ_HIGH;
            end

            READ_HIGH: begin
                scl_oe <= 1'b0;
                if (scl_sync) begin
                    state <= READ_SAMPLE;
                end

                else if (stretch_timeout) begin
                    ack_error <= 1'b1;
                    state <= STOP;
                end
            end

            READ_SAMPLE: begin
                rx_byte[bit_ent] <= sda_sync;

                if (bit_ent == 0) begin
                    rx_data <= {rx_byte[7:1], sda_sync};
                    data_out <= {rx_byte[7:1], sda_sync};
                    data_out_valid <= 1'b1;
                    if (last_byte) begin
                        state <= MASTER_NACK;
                    end

                    else 
                        state <= MASTER_ACK;
                end
                else begin
                    bit_ent <= bit_ent -1'b1;
                    state <= READ;
                end
            end

            MASTER_ACK: begin
                scl_oe <= 1'b1;
                sda_oe <= 1'b1;
                state <= MASTER_ACK_HIGH;
            end

            MASTER_ACK_HIGH: begin
                scl_oe <= 1'b0;

                if (scl_sync) begin
                    state <= MASTER_ACK_LOW;
                end

                else if (stretch_timeout) begin
                    ack_error <= 1'b1;
                    state <= STOP;
                end
            end

            MASTER_ACK_LOW: begin
                scl_oe <= 1'b1;
                sda_oe <= 1'b0;
                bit_ent <= 7;
                state <= READ;
            end
            MASTER_NACK: begin
                scl_oe <= 1'b1;
                sda_oe <= 1'b0;
                state <= MASTER_NACK_HIGH;
            end

            MASTER_NACK_HIGH: begin
                scl_oe <= 1'b0;

                if (scl_sync) begin
                    state <= MASTER_NACK_LOW;
                end

                else if (stretch_timeout) begin
                    ack_error <= 1'b1;
                    state <= STOP;
                end
            end

            MASTER_NACK_LOW: begin
                scl_oe<= 1'b1;
                state <= STOP;
            end
            ACK1 : begin
                scl_oe <= 1'b1;
                sda_oe <= 1'b0;
                state <= ACK1_HIGH;
                bit_ent <= 7;
            end

            ACK1_HIGH: begin
                scl_oe <= 1'b0;
                if (scl_sync) begin
                    state <= ACK1_SAMPLE;
                end

                else if (stretch_timeout) begin
                    ack_error <= 1'b1;
                    state <= STOP;
                end
            end

            ACK1_SAMPLE: begin

                if (sda_sync === 1'b0)
                    if (rw == 1'b0) begin
                        state <= WAIT_TX_DATA;
                        data_ready <= 1;
                    end
                    else
                        state <= READ;    
                else begin
                    ack_error <= 1'b1;
                    state <= STOP;
                end
            end

            WAIT_TX_DATA: begin
                scl_oe <= 1'b1;
                sda_oe <= 1'b0;

                if (data_valid && data_ready) begin
                    data_reg <= data_in;
                    last_byte_reg <= last_byte;
                    data_ready <= 1'b0;
                    bit_ent <= 7;
                    state <= DATA;
                end
            end

            DATA: begin
                scl_oe <= 1'b1;
                sda_oe <= ~data_reg[bit_ent];
                state <= DATA_HIGH;
            end

            DATA_HIGH: begin
                
                scl_oe <= 1'b0;

                if (scl_sync) begin    
                if (bit_ent == 0) begin
                    state <= ACK2;
                end
                else begin
                    bit_ent <= bit_ent -1'b1;
                    state <= DATA;
                end 
                end

                else if (stretch_timeout) begin
                    ack_error <= 1'b1;
                    state <= STOP;
                end
            end
            ACK2: begin
                scl_oe<= 1'b1;
                sda_oe <= 1'b0;
                state <= ACK2_HIGH;
            end

            ACK2_HIGH: begin
                scl_oe <= 1'b0;
                if (scl_sync) begin
                    state <= ACK2_SAMPLE;
                end

                else if (stretch_timeout) begin
                    ack_error <= 1'b1;
                    state <= STOP;
                end

            end

            ACK2_SAMPLE: begin
                if (sda_sync !== 1'b0) begin
                    ack_error <= 1'b1;
                    state <= STOP;
                end
                else if (last_byte_reg) begin
                    state <= STOP;
                end
                else begin
                    data_ready <= 1'b1;
                    state <= WAIT_TX_DATA;
                end
            end

            STOP: begin
                scl_oe <= 1'b1;
                sda_oe <= 1'b1;
                state <= STOP_HIGH;
            end

            STOP_HIGH: begin
                scl_oe <= 1'b0;
                sda_oe <= 1'b1;
                state <= STOP_RELEASE;
            end


            STOP_RELEASE: begin
                sda_oe <= 1'b0;
                state <= IDLE;
                busy <= 1'b0;
            end
        endcase
    end
end
    
endmodule