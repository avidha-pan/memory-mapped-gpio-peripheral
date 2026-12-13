# Memory-Mapped GPIO Peripheral

A synthesizable, 16-bit memory-mapped GPIO peripheral for the RV16 project. The design provides LED output control, synchronized switch and push-button inputs, debounced button interrupts, and a multiplexed four-digit seven-segment display. It is verified by a self-checking Verilog testbench and has been taken through the OpenLane 2 ASIC flow using the SkyWater `sky130_fd_sc_hd` standard-cell library.

## Features

- 16-bit single-cycle request/ready bus interface (`ready = req`)
- 16-bit LED output register with independent byte enables
- Two-flip-flop synchronizers for the 16 switches and five push buttons
- Per-button debounce counters with a configurable debounce interval
- Rising-edge capture, write-one-to-clear (W1C) status, interrupt enables, and combined `irq`
- Four-digit active-low seven-segment display driver with refresh multiplexing, digit blanking, and decimal-point control
- Byte-enabled register writes and even/odd address aliasing

## Interface

| Signal | Dir. | Description |
|---|---:|---|
| `clk` | In | System clock |
| `rst` | In | Synchronous active-high reset |
| `req`, `we` | In | Bus request and write-enable |
| `addr[15:0]` | In | Byte address; bit 0 is ignored for register decode |
| `wdata[15:0]`, `be[1:0]` | In | Write data and byte enables |
| `rdata[15:0]`, `ready` | Out | Read data and transaction acknowledgement |
| `sw[15:0]`, `btn[4:0]` | In | Asynchronous external switch and button inputs |
| `led[15:0]` | Out | LED output pins |
| `seg[6:0]`, `dp`, `an[3:0]` | Out | Active-low seven-segment cathodes, decimal point, and digit anodes |
| `irq` | Out | Asserted when a captured button edge is enabled |

## Register Map

All registers are 16 bits wide. Addresses `A` and `A+1` select the same register; writes still obey `be[1:0]`.

| Address | Register | Access | Description |
|---:|---|---|---|
| `0x8000` | `LED` | R/W | LED outputs. `be[0]` updates bits `[7:0]`; `be[1]` updates `[15:8]`. |
| `0x8002` | `SW` | R | Two-flop-synchronized switch inputs. |
| `0x8004` | `BTN` | R | Debounced buttons in bits `[4:1]`; bit 0 reads as zero. |
| `0x8006` | `BTN_EDGE` | R/W1C | Latched rising-edge status. Writing `1` to a low-byte bit clears that status bit. |
| `0x8008` | `BTN_IE` | R/W | Interrupt-enable bits `[4:0]`. |
| `0x800A` | `SEG_DATA` | R/W | Four hexadecimal nibbles: digit 0 in `[3:0]` through digit 3 in `[15:12]`. |
| `0x800C` | `SEG_CTRL` | R/W | `bit 0`: global display enable; `[7:4]`: per-digit blank controls; `[11:8]`: per-digit decimal-point enables. |

The interrupt output is:

```verilog
irq = |(btn_edge & btn_ie);
```

## Design Operation

1. External switches and buttons first pass through two flip-flops to reduce metastability risk.
2. Each button must remain different from its current debounced value for `DEBOUNCE_CYCLES` clocks before its state is accepted.
3. A debounced low-to-high transition sets the corresponding `BTN_EDGE` bit. Software clears a captured event by writing `1` to that bit.
4. The display refresh counter advances `digit_sel` every `REFRESH_CYCLES` clocks. The selected nibble is hex-decoded and driven with its active-low anode, segment, and decimal-point signals.

The two timing-related parameters are declared on `gpio`:

```verilog
parameter DEBOUNCE_CYCLES = 500000,
parameter REFRESH_CYCLES  = 50000
```

The testbench overrides both to `4` to keep simulation short.

## Verification

`tb_gpio.v` is a self-checking testbench. It instantiates `bus_checker.v` and covers:

- reset state and recovery from a reset during operation;
- request/ready behavior, unmapped reads, and protection of read-only inputs;
- full-word and byte-enabled LED/display-register writes, including odd-address accesses;
- switch synchronizer latency;
- button debounce, bit-0 masking, edge detection, W1C clearing, and simultaneous clear/set behavior;
- interrupt enables and `irq` assertion/deassertion;
- display refresh, anode selection, decimal point, blanking, global enable, and all hex values `0`–`F`;
- bus-protocol checking, including a negative test.

With Icarus Verilog installed, run:

```powershell
iverilog -g2012 -o sim_gpio gpio.v bus_checker.v tb_gpio.v
vvp sim_gpio
```

The simulation writes `tb_gpio.vcd`, which can be inspected in GTKWave or Vivado.

### Verification Evidence

The self-checking Vivado simulation completes all 12 test cases with zero bus-protocol errors and reports `PASS`.

![Self-checking testbench PASS output](readme/tb_pass_ss.png)

The following waveform captures the functional bus activity, switch/button behavior, display multiplexing, interrupt response, and the final zero fail count.

![Functional simulation waveform](readme/post_synth_functional_diagram.png)

The corresponding post-synthesis timing simulation waveform confirms the same observable GPIO behavior after synthesis.

![Post-synthesis timing simulation waveform](readme/post_synth_timing_diagram.png)

## ASIC Implementation

`config.json` and `constraint.sdc` configure OpenLane 2 for the `gpio` top module:

- PDK: `sky130A`
- Standard-cell library: `sky130_fd_sc_hd`
- Clock: `clk`, 20 ns period (50 MHz)
- Input/output delay: 4 ns
- Floorplan sizing: relative; core utilization: 40%; placement target density: 45%

Run the flow from the directory containing `config.json`:

```powershell
python -m openlane --dockerized --pdk sky130A --scl sky130_fd_sc_hd config.json
```

The recorded final run is in `runs/RUN_2026-11-29_17-14-39`. Its sign-off report records 0 setup/hold violations, 0 routing DRC errors, 0 Magic/KLayout DRC errors, and 0 LVS errors. Final artifacts, including GDS, DEF, LEF, and gate-level netlists, are under that run's `final/` directory.

### Implementation Evidence

The FPGA synthesis utilization report shows 123 LUTs and 235 flip-flops, each using approximately 0.05% of the target-device resource.

![FPGA utilization report](readme/Screenshot%202026-11-30%20135150.png)

The timing summary shows that all user-specified timing constraints are met, with no failing setup or hold endpoints.

![FPGA timing summary](readme/Screenshot%202026-11-30%20135428.png)

The final GDS layout was inspected in KLayout.

![Final GPIO GDS layout in KLayout](readme/layout.png)

## Repository Layout

```text
gpio.v           RTL implementation
tb_gpio.v        Self-checking testbench
bus_checker.v    Bus protocol monitor used by the testbench
rv16_defs.vh     Shared RV16 definitions and memory-map constants
constraint.sdc   50 MHz timing constraints
config.json      OpenLane 2 configuration
readme/          Verification, timing, utilization, and layout screenshots
runs/            OpenLane run data and final physical-design artifacts
```

## Commands

For the complete simulation, OpenLane, timing-report, and layout-viewing command reference, see [RUNNING_COMMANDS.md](RUNNING_COMMANDS.md).

## Notes

- `ready` is combinational and is asserted only while `req` is high.
- The current display encoding is active-low, matching common-anode seven-segment hardware.
- The RTL uses Verilog with `default_nettype none` to catch implicit-net mistakes.
