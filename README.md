# Memory-Mapped GPIO Peripheral

A synthesizable, 16-bit memory-mapped GPIO peripheral for the RV16I+M processor SoC. The design provides LED output control, synchronized switch and push-button inputs, debounced button interrupts, and a multiplexed four-digit seven-segment display.

The peripheral interfaces with external hardware components on the Digilent Basys 3 board through a system bus. It is verified using Verilog simulation and has been taken through FPGA synthesis and the OpenLane 2 ASIC implementation flow using the SkyWater `sky130_fd_sc_hd` standard-cell library.

Developed collaboratively as part of a VLSI Design course project at the Indian Institute of Technology Guwahati.

---

## Project Features

- 16-bit single-cycle request/ready bus interface (`ready = req`).
- 16-bit LED output register with independent byte enables.
- Two-flip-flop synchronizers for 16 switches and five push buttons.
- Per-button debounce counters with configurable debounce intervals.
- Rising-edge detection, write-one-to-clear (W1C) status, interrupt enables, and combined `irq` output.
- Four-digit active-low seven-segment display driver with refresh multiplexing, digit blanking, and decimal-point control.
- Byte-enabled register writes and even/odd address aliasing.
- TOHOST simulation mailbox support.

---

## My Individual Contribution – Member 1

**Role: Bus Interface, Register Map and LED Control**

This was a collaborative five-member VLSI Design course project. I was responsible for designing and implementing the bus interface and associated register logic.

My individual contributions included:

### 1. Bus Interface
- Implemented a zero-wait-state slave interface using request and ready signalling (`ready = req`).
- Developed the bus interface logic to handle read and write transactions.

### 2. Address Decoding
- Implemented address alignment to support even and odd byte-address accesses.
- Developed register decoding logic to select the appropriate peripheral registers.

### 3. Read Multiplexer
- Designed the combinational read-data multiplexer for selecting data from mapped peripheral registers.
- Implemented default zero output for unmapped addresses to avoid unintended latch inference.

### 4. Write-Strobe Generation
- Developed individual write-enable signals for peripheral registers.
- Implemented write qualification using bus request, write-enable and byte-enable signals.

### 5. LED Register
- Implemented a 16-bit LED output register.
- Supported independent updates of lower and upper bytes using byte-enable signals.

### 6. TOHOST Interface
- Implemented write acceptance for the TOHOST simulation mailbox.

**Individual contribution:** Bus interface, address decoding, read multiplexing, write-strobe generation, LED register and TOHOST functionality.

---

## Overall Project Architecture

The complete GPIO peripheral integrates the following functionalities:

- Bus interface and register decoding.
- LED output control.
- Switch synchronization.
- Push-button synchronization and debouncing.
- Button edge detection and interrupt generation.
- Multiplexed seven-segment display control.

These functionalities were divided among five team members to enable independent module development and integration.

---

## Interface

| Signal | Direction | Description |
|---|---|---|
| `clk` | Input | System clock |
| `rst` | Input | Synchronous active-high reset |
| `req`, `we` | Input | Bus request and write-enable |
| `addr[15:0]` | Input | Byte address; bit 0 is ignored for register decode |
| `wdata[15:0]`, `be[1:0]` | Input | Write data and byte enables |
| `rdata[15:0]`, `ready` | Output | Read data and transaction acknowledgement |
| `sw[15:0]`, `btn[4:0]` | Input | External switch and button inputs |
| `led[15:0]` | Output | LED output pins |
| `seg[6:0]`, `dp`, `an[3:0]` | Output | Seven-segment display signals |
| `irq` | Output | Interrupt output |

---

## Register Map

All registers are 16 bits wide. Addresses `A` and `A+1` select the same register. Writes obey `be[1:0]`.

| Address | Register | Access | Description |
|---|---|---|---|
| `0x8000` | `LED` | R/W | LED outputs with independent byte updates |
| `0x8002` | `SW` | Read | Synchronized switch inputs |
| `0x8004` | `BTN` | Read | Debounced button inputs |
| `0x8006` | `BTN_EDGE` | R/W1C | Latched rising-edge status |
| `0x8008` | `BTN_IE` | R/W | Interrupt-enable bits |
| `0x800A` | `SEG_DATA` | R/W | Four hexadecimal display nibbles |
| `0x800C` | `SEG_CTRL` | R/W | Display enable, blanking and decimal-point controls |

The interrupt output is generated using:

```verilog
irq = |(btn_edge & btn_ie);
```

---

## Design Operation

1. External switches and buttons pass through two flip-flops to reduce metastability risk.
2. Each button must remain stable for the configured `DEBOUNCE_CYCLES` before its state is accepted.
3. A debounced low-to-high transition sets the corresponding `BTN_EDGE` bit.
4. Software clears a captured event by writing `1` to the corresponding status bit.
5. The display refresh counter advances `digit_sel` every `REFRESH_CYCLES` clocks.
6. The selected hexadecimal nibble is decoded and driven through the seven-segment display interface.

### Timing Parameters

```verilog
parameter DEBOUNCE_CYCLES = 500000,
parameter REFRESH_CYCLES  = 50000
```

The testbench overrides both parameters to `4` to reduce simulation time.

---

## Verification

The integrated GPIO module was verified using a self-checking Verilog testbench.

The verification covered:

- Reset operation and recovery.
- Request/ready bus behaviour.
- Unmapped register reads.
- Read-only register protection.
- Full-word and byte-enabled register writes.
- Even and odd address accesses.
- Switch synchronizer latency.
- Button debouncing and edge detection.
- Write-one-to-clear functionality.
- Interrupt enable and disable behaviour.
- Seven-segment display refresh and multiplexing.
- Decimal-point and digit-blanking functionality.
- Bus protocol checking.

### Simulation

With Icarus Verilog installed, run:

```powershell
iverilog -g2012 -o sim_gpio gpio.v bus_checker.v tb_gpio.v
vvp sim_gpio
```

The simulation generates `tb_gpio.vcd`, which can be inspected using GTKWave or Vivado.

```markdown
### Simulation Output

![Testbench Simulation Results](tb_pass_ss.png)
```
### Verification Evidence

The project report documents successful directed simulation and lint verification.

- Directed simulation completed with zero reported errors.
- Verilator lint checking completed with zero warnings and zero errors.

---

## ASIC Implementation

The design was taken through the OpenLane 2 ASIC implementation flow.

### ASIC Layout

![ASIC Layout](layout.png)

### Implementation Specifications

| Parameter | Value |
|---|---|
| Flow | OpenLane 2 |
| PDK | sky130A |
| Standard Cell Library | sky130_fd_sc_hd |
| Target Clock Frequency | 50 MHz |
| Clock Period | 20 ns |
| Core Utilization | 40% |
| Placement Target Density | 45% |

### Physical Design Results

The project report records the following physical implementation results:

- Final core utilization: 43.37%.
- Standard cell count: 1,480.
- Total routed wirelength: 23,420 µm.
- Setup timing: +9.5778 ns.
- Hold timing: +0.4389 ns.
- No reported setup or hold violations across the evaluated corners.

### Physical Verification

| Verification | Tool | Result |
|---|---|---|
| Design Rule Check | Magic | 0 violations |
| Design Rule Check | KLayout | 0 violations |
| Layout vs. Schematic | Netgen | 0 errors |
| Antenna Check | OpenROAD | 0 violations |
| GDSII Equivalence | KLayout vs. Magic | 0 differences |

---

## FPGA Implementation Results

The project report also includes FPGA synthesis and implementation results using Xilinx Vivado.

- LUT utilization: 123 (0.05%).
- Flip-flop utilization: 235 (0.05%).
- Timing analysis completed with no failing setup or hold endpoints.
  
### Post-Synthesis Functional Diagram

![Post Synthesis Functional Diagram](post_synth_functional_diagram.png)

### Post-Synthesis Timing Diagram

![Post Synthesis Timing Diagram](post_synth_timing_diagram.png)
---

## Repository Structure

```text
memory-mapped-gpio-peripheral/
│
├── gpio.v
├── tb_gpio.v
├── bus_checker.v
├── rv16_defs.vh
├── constraint.sdc
├── config.json
├── sim_gpio
├── tb_gpio.vcd
├── RUNNING_COMMANDS.md
│
├── tb_pass_ss.png
├── post_synth_functional_diagram.png
├── post_synth_timing_diagram.png
└── layout.png
```

---

## Technologies Used

- Verilog HDL
- Xilinx Vivado
- Verilator
- Icarus Verilog
- GTKWave
- OpenLane 2
- OpenROAD
- SkyWater 130nm PDK
- RTL Design
- Digital VLSI Design

---

## Team Project

This project was developed collaboratively by a five-member team at IIT Guwahati.

The overall project responsibilities were divided as follows:

| Member | Responsibility |
|---|---|
| Member 1 – Avidha Pan | Bus Interface, Register Map and LED Control |
| Member 2 | Switch Synchronizer |
| Member 3 | Button Synchronizer and Debouncer |
| Member 4 | Button Edge Detection and Interrupt Logic |
| Member 5 | Seven-Segment Display Controller |

My individual contribution focused on the bus interface, address decoding, read/write control logic, LED register and TOHOST functionality.

---

## Notes

- `ready` is combinational and is asserted only while `req` is high.
- The display encoding is active-low, matching common-anode seven-segment hardware.
- The RTL uses Verilog with `default_nettype none`.
- The project was developed as a collaborative course project; individual contributions are documented separately.
- Original team members and project contributors should be credited when redistributing the source code.
