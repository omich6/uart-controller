
# UART Controller

A UART controller implemented in Verilog with independent TX and RX
FIFOs, automatic transmission scheduling, framing error detection,
and receive overrun protection.

## Specifications

| Parameter | Value |
|---|---|
| System clock | 50 MHz |
| Baud rate | 115200 |
| Clock cycles per bit | 434 |
| Frame format | 8N1 |
| Bit order | LSB first |
| TX FIFO | 16 x 8-bit |
| RX FIFO | 16 x 8-bit |
| Reset | Synchronous, active high |

## Architecture

```mermaid
flowchart LR
    A[Host Write] --> B[TX FIFO]
    B --> C[TX Dispatcher]
    C --> D[UART TX]
    D --> E[Serial TX]

    F[Serial RX] --> G[UART RX]
    G --> H[RX FIFO]
    H --> I[Host Read]
```

### UART Transmitter

- FSM-based start, data, and stop bit generation.
- Input data latching at the start of transmission.
- Busy and transmission completion signals.
- Rejection of start requests during active transmission.

### UART Receiver

- Two-flip-flop synchronizer for asynchronous serial input.
- Midpoint sampling of incoming bits.
- False-start rejection and framing error detection.
- Recovery from invalid stop bits and stuck-low inputs.
- Parameterized bit timing.

### Synchronous FIFO

- Parameterized data width and depth.
- Independent read and write pointers.
- Occupancy-based full and empty detection.
- Simultaneous read and write support.
- Overflow and underflow protection.
- Registered read output.

### Controller

A two-state dispatcher coordinates TX FIFO reads with transmitter
start requests, accounting for the registered FIFO read latency.

Valid received bytes are automatically written to the RX FIFO.
If the FIFO is full, the incoming byte is discarded and an
overrun pulse is generated.

## Repository Structure

```text
uart-controller/
├── rtl/
│   ├── uart_tx.v
│   ├── uart_rx.v
│   ├── sync_fifo.v
│   └── uart_controller.v
├── tb/
│   ├── uart_tx_tb.v
│   ├── uart_rx_tb.v
│   ├── sync_fifo_tb.v
│   ├── uart_loopback_tb.v
│   └── uart_controller_tb.v
├── .gitignore
└── README.md
```

## Verification

All five self-checking testbenches passed using Icarus Verilog.

| Testbench | Coverage | Result |
|---|---|---|
| TX | 9 directed tests, exact bit timing, data latching, busy rejection, reset | PASS |
| RX | All 256 byte values, false starts, framing errors, ±2% baud mismatch, reset | PASS |
| FIFO | 12 tests, simultaneous operations, pointer wraparound, 1000 randomized cycles | PASS |
| Loopback | All 256 byte values, transaction counts, idle stability, reset recovery | PASS |
| Controller | 10 system-level tests, including 512 randomized byte transfers | PASS |

The FIFO testbench uses an independent reference model to verify
randomized read and write operations. The controller testbench
uses a scoreboard to verify data integrity and ordering across
randomized transmission bursts.

### System-Level Test Results

```text
TEST 1 PASSED: Reset verification
TEST 2 PASSED: Single-byte transfer
TEST 3 PASSED: Second-byte transfer
TEST 4 PASSED: Burst transmission and ordering
TEST 5 PASSED: TX overflow protection
TEST 6 PASSED: RX FIFO full detection
TEST 7 PASSED: RX overrun and recovery
TEST 8 PASSED: Framing error and recovery
TEST 9 PASSED: 512 randomized bytes
TEST 10 PASSED: Reset during communication

ALL UART CONTROLLER TESTS PASSED
10/10 tests passed
512 randomized bytes verified
```

## Running the Simulation

Requires Icarus Verilog. Run the following commands from the
repository root using PowerShell.

Create the simulation directory:

```powershell
New-Item -ItemType Directory -Force sim
```

Compile the controller and system-level testbench:

```powershell
iverilog -g2012 -Wall -s uart_controller_tb -o sim/uart_controller.vvp rtl/uart_tx.v rtl/uart_rx.v rtl/sync_fifo.v rtl/uart_controller.v tb/uart_controller_tb.v
```

Run the simulation:

```powershell
vvp sim/uart_controller.vvp
```

## Design Limitations

- FIFO depth must be a power of two and at least two entries.
- Writes to a full FIFO are rejected even during a simultaneous read.
- Reads from an empty FIFO are rejected even during a simultaneous write.
- Framing error and overrun outputs are single-clock pulses.
- An empty TX FIFO does not necessarily indicate completed transmission.
- Parity, configurable TX baud rate, and hardware flow control are not implemented.
- Verification is simulation-based. FPGA implementation, synthesis,
  and timing closure have not been performed.

## Tools

- Verilog
- Icarus Verilog
- GTKWave
- Visual Studio Code
- Git and GitHub
