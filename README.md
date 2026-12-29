
# UART Controller

A UART controller written in Verilog with independent transmit and
receive FIFOs. The controller handles serial communication, buffers
incoming and outgoing data, and detects framing errors and RX overruns.

## Specifications

| Parameter | Value |
|---|---|
| System clock | 50 MHz |
| Baud rate | 115200 |
| Clocks per bit | 434 |
| Frame format | 8N1 |
| Bit order | LSB first |
| TX/RX FIFO depth | 16 bytes each |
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

## Implementation

- **UART TX:** FSM-based transmitter that latches an 8-bit input
  and generates the start, data, and stop bits.
- **UART RX:** Two-flip-flop input synchronizer, midpoint sampling,
  false-start rejection, and framing error detection.
- **FIFO:** Parameterized synchronous FIFO with registered read
  output, independent read/write pointers, and occupancy tracking.
- **Controller:** Integrates both UART modules and FIFOs. A two-state
  dispatcher accounts for the registered TX FIFO read latency before
  starting transmission.

Received bytes are automatically written to the RX FIFO.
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

Each module has a self-checking testbench. Integration is tested
through serial loopback and independently generated UART frames.

| Testbench | Coverage |
|---|---|
| TX | Bit timing, data latching, busy rejection, reset |
| RX | All 256 byte values, false starts, framing errors, baud mismatch |
| FIFO | Ordering, overflow, underflow, pointer wraparound, simultaneous reads/writes, 1000 randomized cycles |
| Loopback | End-to-end transfer of all 256 byte values, reset recovery |
| Controller | Burst transfers, FIFO saturation, overrun, framing errors, 512 randomized byte transfers, reset recovery |

The controller testbench contains 10 test scenarios.
Randomized FIFO operations are checked against an independent
reference model.

## Simulation

Requires Icarus Verilog. Run the following from the repository root:

```powershell
New-Item -ItemType Directory -Force sim
```

```powershell
iverilog -g2012 -Wall -s uart_controller_tb -o sim/uart_controller.vvp rtl/uart_tx.v rtl/uart_rx.v rtl/sync_fifo.v rtl/uart_controller.v tb/uart_controller_tb.v
```

```powershell
vvp sim/uart_controller.vvp
```

## Limitations

- FIFO depth must be a power of two and at least two entries.
- Writes to a full FIFO are rejected, even during a simultaneous read.
- Framing error and overrun outputs are single-clock pulses.
- An empty TX FIFO does not necessarily indicate completed transmission.
- Parity and hardware flow control are not implemented.
- The design has been developed for functional simulation and has not
  been validated on physical hardware.

## Tools

Verilog, Icarus Verilog, GTKWave, VS Code, Git.
