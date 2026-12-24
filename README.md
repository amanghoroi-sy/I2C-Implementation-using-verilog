# I2C-Implementation-using-verilog

Overview

This project presents the design and implementation of an I2C (Inter-Integrated Circuit) Master and Slave using Verilog HDL. The design includes an I2C Master, an I2C Slave with internal memory, and a top-level module that integrates both components through a shared I2C communication bus. The project was developed and functionally verified using Icarus Verilog and GTKWave.

# Architecture

This project contains three main RTL modules

1. I2C Master (i2c_master.v)

   Features

   1. START and STOP condition generation.
   2. 7-bit slave addressing.
   3. Read and write transaction paths.
   4. Serial data transmission and reception.
   5. Slave ACK/NACK detection.
   6. Data-ready and data-valid handshaking.
   7. Clock stretching timeout handling.

2. I2C Slave (i2c_slave.v)


   Features

   1. START and STOP condition detection.
   2. Slave address recognition.
   3. ACK generation.
   4. Serial data reception and transmission logic.
   5. Internal 256-byte memory.
   6. Register pointer management.
   7. Memory read and write operations.

3. System Top (i2c_system_top.v)

   The top-level module integrates the Master and Slave and connects them through shared SCL and SDA signals. It provides the external control and data interfaces for        initiating transactions and transferring data.

# Verification and Simulation

  1. tb_i2c_master.v -> Master transaction and data transmission
  2. tb_i2c_slave.v -> Address recognition, ACK generation and memory write
  3. tb_i2c_system.v -> Integrated Master-Slave communication

# Tools used for the implementation

  1. Verilog HDL – RTL design
  2. Icarus Verilog – Compilation and simulation.
  3. GTKWave – Waveform inspection.
  4. Visual Studio Code – Development environment.
  5. ChatGPT - assistance for developing the testbench for the rtl

# Current Limitations

  1. Repeated START functionality is not enabled through the current top-level interface.
  2. The current verification suite focuses on write transactions.
  3. Read transaction functionality is present in the RTL but requires dedicated verification.

## Author 

  **Aman Ghoroi**

