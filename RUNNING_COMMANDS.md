# GPIO Project — Running Commands

This reference collects the commands used to verify the RTL and run the ASIC flow for the `gpio` design. Run commands from the repository root (the directory containing `gpio.v`, `tb_gpio.v`, and `config.json`) unless a section says otherwise.

## 1. RTL Simulation

### Icarus Verilog

Compile the RTL, bus monitor, and self-checking testbench:

```powershell
iverilog -g2012 -o sim_gpio gpio.v bus_checker.v tb_gpio.v
vvp sim_gpio
```

The expected final testbench result is `PASS`. The generated waveform dump is `tb_gpio.vcd`.

### View the VCD Waveform

```powershell
gtkwave tb_gpio.vcd
```

Alternatively, add `gpio.v`, `bus_checker.v`, and `tb_gpio.v` as simulation sources in Vivado, select `tb_gpio` as the simulation top, and run **Behavioral Simulation**. The testbench prints the result in the Tcl console and generates waveform data in Vivado.

## 2. OpenLane 2 ASIC Flow

The flow targets the `gpio` top module using:

- PDK: `sky130A`
- Standard-cell library: `sky130_fd_sc_hd`
- Clock: `clk`, 20 ns period (50 MHz)
- I/O delays: 4 ns

### Run the Flow

From an environment where OpenLane 2 is already installed, open a terminal in the repository root and run:

```bash
python -m openlane --dockerized --pdk sky130A --scl sky130_fd_sc_hd config.json
```

OpenLane creates a timestamped directory under `runs/`. Do not overwrite an existing run; use the newest completed run when inspecting results.

## 3. Locate and Inspect Results

Set `RUN_DIR` to the run directory you want to inspect, then list its final artifacts:

```bash
RUN_DIR=runs/<completed-run-directory>
ls "$RUN_DIR/final"
cat "$RUN_DIR/final/metrics.json"
```

Important sign-off outputs:

```text
final/gds/gpio.gds             Final GDSII layout
final/klayout_gds/gpio.klayout.gds  KLayout-exported GDSII layout
final/mag_gds/gpio.magic.gds   Magic-exported GDSII layout
final/def/gpio.def             Final placed-and-routed DEF
final/lef/gpio.lef             Final LEF abstract
final/nl/gpio.nl.v             Gate-level netlist
final/pnl/gpio.pnl.v           Post-route netlist
final/sdc/gpio.sdc             Generated timing constraints
final/metrics.json             Consolidated sign-off metrics
```

### View the Final Layout in KLayout

Open the generated GDS directly with KLayout:

```bash
klayout "$RUN_DIR/final/gds/gpio.gds"
```

If `klayout` is not on your `PATH`, open KLayout and use **File > Open** to select the same `gpio.gds` file.

### Review Timing Reports

The post-route timing summary is in the run-stage report:

```bash
cat "$RUN_DIR/54-openroad-stapostpnr/summary.rpt"
```

For a quick metric-only check:

```bash
grep -E 'timing__(setup|hold)__(ws|wns|tns|vio)' \
  "$RUN_DIR/final/metrics.json"
```

## 4. Key Configuration Files

```text
gpio.v            Synthesizable GPIO RTL
tb_gpio.v         Self-checking functional testbench
bus_checker.v     Bus-protocol checker used only for verification
config.json       OpenLane 2 design configuration
constraint.sdc    20 ns clock and 4 ns I/O-delay constraints
```

`config.json` supplies only `gpio.v` to the ASIC flow. Do not include `tb_gpio.v` or `bus_checker.v` in `VERILOG_FILES`; those are simulation-only sources.
