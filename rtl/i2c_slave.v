module i2c_slave
#(parameter SLAVE_ADDR =7'h50)
(
    input wire clk,
    input wire rst,
    input wire sck,
    inout wire sda
);

reg [7:0] mem [0:255];
reg [7:0] register_pointer ;
reg [7:0] tx_byte;
wire [7:0] rx_byte;

reg rw;
reg master_ack;
reg repeated_start;
reg slave_ack_en;
reg slave_recv_byte_en;
reg slave_send_byte_en;
reg sda_prev;
reg start_detect;
reg stop_detect;
reg [2:0] recv_sts;
reg [2:0] recv_count;
reg sck_prev_rx;
reg recv_done_reg;
reg [7:0] rx_byte_reg;
reg [2:0] ack_sts;
reg sck_prev_ack;
reg ack_sda_low;
reg ack_done_reg;
reg [2:0] send_sts;
reg [2:0] send_count;
reg sck_prev_tx;
reg tx_sda_low;
reg send_done_reg;
reg [3:0] main_sts;
reg sck_prev_main;
reg sck_meta;
reg sck_sync;
reg sda_meta;
reg sda_sync;

wire ack_done;
wire recv_done;
wire send_done;
wire ack_sda_oe;
wire tx_sda_oe;

assign sda = ((slave_ack_en && ack_sda_oe) || (slave_send_byte_en && tx_sda_oe)) ? 1'b0: 1'bz;
assign ack_sda_oe = ack_sda_low;

always @(posedge clk or negedge rst) begin
    if (!rst) begin
        sck_meta <= 1'b1;
        sck_sync <= 1'b1;
        sda_meta <= 1'b1;
        sda_sync <= 1'b1; 
    end

    else begin
        sck_meta <= sck;
        sck_sync <= sck_meta;
        sda_meta <= sda;
        sda_sync <= sda_meta;
    end
end

//start and stop block
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        sda_prev <= 1'b1;
        start_detect <= 1'b0;
        stop_detect <= 1'b0;
    end

    else begin
        start_detect <= 1'b0;
        stop_detect <= 1'b0;

        if (sda_prev && !sda_sync && sck_sync) begin
            start_detect <= 1'b1;
        end

        if (!sda_prev && sda_sync && sck_sync) begin
            stop_detect <= 1'b1;
        end

        sda_prev <= sda_sync;
    end
end


localparam RX_IDLE = 0,
           RX_WAIT_SCL_HIGH =1,
           RX_SAMPLE_BIT =2,
           RX_CHECK_BIT = 3,
           RX_DONE = 4,
           RX_WAIT_EN_LOW =5;
          
localparam ACK_IDLE = 0,
           ACK_SDA_LOW = 1,
           ACK_WAIT_SCL_H = 2,
           ACK_WAIT_SCL_L = 3,
           ACK_DONE_STATE = 4,
           ACK_WAIT_EN_LOW = 5;

localparam TX_IDLE =0,
           TX_SETUP_BIT =1,
           TX_WAIT_SCL_H = 2,
           TX_WAIT_SCL_L = 3,
           TX_CHECK_COUNT =4,
           TX_DONE_STATE = 5,
           TX_WAIT_EN_LOW = 6;

localparam MAIN_IDLE = 0,
           WAIT_ADDRESS = 1,
           CHECK_ADDRESS = 2,
           SEND_ACK1 = 3,
           RECEIVE_REGISTER = 4,
           SEND_ACK2 = 5,
           RECEIVE_DATA =6,
           WRITE_MEMORY =7,
           SEND_ACK3 = 8,
           SEND_DATA =9,
           WAIT_MASTER_ACK = 10,
           STOP_STATE = 11;

// rx stuff
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        recv_sts <= RX_IDLE;
        recv_count <= 7;
        rx_byte_reg <= 8'h00;
        recv_done_reg <= 1'b0;
        sck_prev_rx <= 1'b1;
    end

    else begin
        recv_done_reg <= 1'b0;
        sck_prev_rx<= sck_sync;

        if (!slave_recv_byte_en && recv_sts != RX_WAIT_EN_LOW) begin
            recv_sts <= RX_IDLE;
            recv_count <= 3'd7;
            rx_byte_reg <= 8'h00;
        end

        else begin
            case (recv_sts)
                RX_IDLE: begin
                    recv_count <= 3'd7;
                    if (slave_recv_byte_en) begin
                        recv_sts <=  RX_WAIT_SCL_HIGH;
                    end
                end 

                RX_WAIT_SCL_HIGH: begin
                    if (!sck_prev_rx && sck_sync) begin
                        recv_sts <= RX_SAMPLE_BIT;
                    end
                end

                RX_SAMPLE_BIT: begin
                    rx_byte_reg[recv_count] <= sda_sync;
                    recv_sts <= RX_CHECK_BIT;
                end

                RX_CHECK_BIT: begin
                    if (sck_prev_rx && !sck_sync) begin
                        if (recv_count ==0) begin
                            recv_sts <= RX_DONE;
                        end
                        else begin
                            recv_count <= recv_count -1'b1;
                            recv_sts <= RX_WAIT_SCL_HIGH;
                        end
                    end
                end

                RX_DONE: begin
                    recv_done_reg <= 1'b1;
                    recv_sts <= RX_WAIT_EN_LOW;
                end

                RX_WAIT_EN_LOW: begin
                     if (!slave_recv_byte_en) begin
                        recv_sts <= RX_IDLE;
                     end
                end
                default: recv_sts <= RX_IDLE;
            endcase
        end
    end
end

assign rx_byte = rx_byte_reg;
assign recv_done = recv_done_reg;

// acknoledgement stuff

always @(posedge clk or negedge rst) begin
    if (!rst) begin
        ack_sts <= ACK_IDLE;
        sck_prev_ack <= 1'b1;
        ack_sda_low <= 1'b0;
        ack_done_reg <= 1'b0;
    end

    else begin
        ack_done_reg <= 1'b0;
        sck_prev_ack <= sck_sync;

        if (!slave_ack_en && ack_sts != ACK_WAIT_EN_LOW) begin
            ack_sts <= ACK_IDLE;
            ack_sda_low <= 1'b0;
        end

        else begin
            case (ack_sts)
                ACK_IDLE: begin
                    ack_sda_low <= 1'b0;
                    if (slave_ack_en) begin
                        ack_sts <= ACK_SDA_LOW;
                    end
                end 

                ACK_SDA_LOW: begin
                    ack_sda_low <= 1'b1;
                    if (!sck_prev_ack && sck_sync) begin
                        ack_sts <= ACK_WAIT_SCL_H;
                    end
                end

                ACK_WAIT_SCL_H: begin
                    if (sck_prev_ack && !sck_sync) begin
                        ack_sts <= ACK_WAIT_SCL_L;
                    end
                end

                ACK_WAIT_SCL_L: begin
                    ack_sts <= ACK_DONE_STATE;
                end

                ACK_DONE_STATE: begin
                    ack_sda_low <=  1'b0;
                    ack_done_reg <= 1'b1;
                    ack_sts <= ACK_WAIT_EN_LOW;
                end     

                ACK_WAIT_EN_LOW: begin
                    if (!slave_ack_en) begin
                        ack_sts <= ACK_IDLE;
                    end
                end
                default: ack_sts <= ACK_IDLE;
            endcase
        end
    end
end

assign ack_done = ack_done_reg;

assign tx_sda_oe = tx_sda_low;
assign send_done = send_done_reg;

// transmission stuff

always @(posedge clk or negedge rst) begin
    if (!rst) begin
        send_sts <= TX_IDLE;
        send_count <= 3'd7;
        tx_sda_low <= 1'b0;
        sck_prev_tx <= 1'b1;
        send_done_reg <= 1'b0;        
    end

    else begin

        send_done_reg <= 1'b0;
        sck_prev_tx <= sck_sync;

        if (!slave_send_byte_en && send_sts != TX_WAIT_EN_LOW) begin
            send_sts <= TX_IDLE;
            send_count<= 3'd7;
            tx_sda_low <= 1'b0;
        end

        else begin
        case (send_sts)
            TX_IDLE: begin
                send_count <= 3'd7;
                tx_sda_low<= 1'b0;

                if (slave_send_byte_en) begin
                    send_sts <= TX_SETUP_BIT;
                end
            end 

            TX_SETUP_BIT: begin
                tx_sda_low <= ! tx_byte[send_count];
                send_sts <= TX_WAIT_SCL_H;
            end

            TX_WAIT_SCL_H: begin
                if (!sck_prev_tx && sck_sync) begin
                    send_sts <= TX_WAIT_SCL_L;
                end
            end

            TX_WAIT_SCL_L: begin
                if (sck_prev_tx && !sck_sync) begin
                    send_sts <= TX_CHECK_COUNT;
                end
            end

            TX_CHECK_COUNT: begin
                if (send_count == 0) begin
                    send_sts <= TX_DONE_STATE;
                end

                else begin
                    send_count <= send_count - 1'b1;
                    send_sts <= TX_SETUP_BIT;
                end
            end

            TX_DONE_STATE: begin
                tx_sda_low <= 1'b0;
                send_done_reg <= 1'b1;
                send_sts <= TX_WAIT_EN_LOW;
            end
            
            TX_WAIT_EN_LOW: begin
                if (!slave_send_byte_en) begin
                    send_sts <= TX_IDLE;
                end
            end
            default:send_sts <= TX_IDLE; 
        endcase
        end
    end
end

// main i2c slave 
always @(posedge clk or negedge rst) begin
    if (!rst) begin
        slave_ack_en <= 1'b0;
        slave_recv_byte_en <= 1'b0;
        slave_send_byte_en <= 1'b0;
        register_pointer <= 8'h00;
        tx_byte <= 8'h00;
        rw <= 1'b0;
        master_ack <= 1'b0;
        repeated_start <= 1'b0;
        sck_prev_main <= 1'b1;
        main_sts <= MAIN_IDLE;
    end

    else begin
        sck_prev_main <= sck_sync;
        if (stop_detect) begin
            main_sts <= MAIN_IDLE;
            slave_ack_en <= 1'b0;
            slave_recv_byte_en <= 1'b0;
            slave_send_byte_en <= 1'b0;
        end

        else if (start_detect && main_sts != MAIN_IDLE && main_sts != WAIT_ADDRESS) begin
            repeated_start <= 1'b1;
            slave_ack_en<= 1'b0;
            slave_recv_byte_en <= 1'b0;
            slave_send_byte_en <= 1'b0;

            main_sts <= WAIT_ADDRESS;
        end
        
        else begin
            case (main_sts)
                MAIN_IDLE: begin
                    repeated_start <= 1'b0;

                    if (start_detect) begin
                        main_sts <= WAIT_ADDRESS;
                    end
                end 

                WAIT_ADDRESS: begin
                    slave_recv_byte_en <=1'b1;
                    if (recv_done) begin
                        slave_recv_byte_en <= 1'b0;
                        main_sts <= CHECK_ADDRESS;
                    end
                end

                CHECK_ADDRESS: begin
                    rw <= rx_byte[0];
                    if (rx_byte[7:1] == SLAVE_ADDR) begin
                        main_sts <= SEND_ACK1;
                    end

                    else 
                        main_sts <= MAIN_IDLE;
                end

                SEND_ACK1: begin
                    slave_ack_en <= 1'b1;

                    if (ack_done) begin
                        slave_ack_en <= 1'b0;
                        if (!rw) begin
                            main_sts <= RECEIVE_REGISTER;
                        end else begin    
                        tx_byte <= mem[register_pointer];
                        main_sts <= SEND_DATA;
                        end
                    end
                end

                RECEIVE_REGISTER: begin
                    slave_recv_byte_en <= 1'b1;

                    if (recv_done) begin
                        slave_recv_byte_en <= 1'b0;
                        register_pointer <= rx_byte;
                        main_sts <= SEND_ACK2;
                    end
                end

                SEND_ACK2: begin
                    slave_ack_en <= 1'b1;
                    if (ack_done) begin
                        slave_ack_en <= 1'b0;
                        main_sts <= RECEIVE_DATA;
                    end
                end

                RECEIVE_DATA: begin
                    slave_recv_byte_en <= 1'b1;
                    if (recv_done) begin
                        slave_recv_byte_en <= 1'b0;
                        main_sts <= WRITE_MEMORY;
                    end
                end

                WRITE_MEMORY: begin
                    mem[register_pointer] <= rx_byte;
                    main_sts <= SEND_ACK3;
                end

                SEND_ACK3: begin
                    slave_ack_en <= 1'b1;

                    if (ack_done) begin
                        slave_ack_en <= 1'b0;
                        register_pointer <= register_pointer + 1'b1;
                        main_sts <= RECEIVE_DATA;
                    end
                end

                SEND_DATA: begin
                    slave_send_byte_en <= 1'b1;
                    if (send_done) begin
                        slave_send_byte_en <= 1'b0;
                        main_sts <= WAIT_MASTER_ACK;
                    end
                end

                WAIT_MASTER_ACK : begin

                    if (!sck_prev_main && sck_sync) begin
                        master_ack <= ~sda_sync;
                    end
                    if (sck_prev_main && !sck_sync) begin
                        if (master_ack) begin
                        register_pointer <= register_pointer + 1'b1;
                        tx_byte <= mem[register_pointer + 1'b1];
                        main_sts <= SEND_DATA;
                    end
                    else begin
                            main_sts <= STOP_STATE;
                            end
                        end
                end

                STOP_STATE: begin
                    if (stop_detect) begin
                        main_sts <= MAIN_IDLE;
                    end
                end
                default: main_sts <= MAIN_IDLE; 
            endcase
        end
        end
    end

endmodule