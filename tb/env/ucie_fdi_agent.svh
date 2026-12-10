// =============================================================================
// ucie_fdi_agent.svh  --  agent for the protocol-layer (FDI-like) interface
// -----------------------------------------------------------------------------
// BEGINNER NOTE: an "agent" is the standard UVM bundle for one interface:
//   sequencer : queue that hands transactions from sequences to the driver
//   driver    : converts a transaction into pin wiggles (lp_valid/lp_data)
//   monitor   : watches the pins and reconstructs transactions, sending them
//               to the scoreboard/coverage through "analysis ports"
// =============================================================================

typedef uvm_sequencer #(ucie_flit_item) ucie_fdi_sequencer;

// -----------------------------------------------------------------------------
// Driver
// -----------------------------------------------------------------------------
class ucie_fdi_driver extends uvm_driver #(ucie_flit_item);
  `uvm_component_utils(ucie_fdi_driver)

  virtual ucie_fdi_if vif;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    vif.lp_valid <= 1'b0;
    vif.lp_data  <= '0;
    @(posedge vif.rst_n);
    forever begin
      seq_item_port.get_next_item(req);
      repeat (req.gap) @(posedge vif.clk);
      drive_beat(req.payload[255:0]);      // beat 0
      drive_beat(req.payload[511:256]);    // beat 1
      vif.lp_valid <= 1'b0;                // overridden if next flit is back-to-back
      seq_item_port.item_done();
    end
  endtask

  // Hold lp_valid/lp_data until the adapter says pl_trdy on a clock edge.
  task drive_beat(logic [255:0] d);
    vif.lp_valid <= 1'b1;
    vif.lp_data  <= d;
    @(posedge vif.clk);
    while (!vif.pl_trdy) @(posedge vif.clk);
  endtask
endclass

// -----------------------------------------------------------------------------
// Monitor
// -----------------------------------------------------------------------------
class ucie_fdi_monitor extends uvm_monitor;
  `uvm_component_utils(ucie_fdi_monitor)

  virtual ucie_fdi_if vif;
  int unsigned        die;

  uvm_analysis_port #(ucie_flit_item) ap_tx;   // payloads accepted from protocol
  uvm_analysis_port #(ucie_flit_item) ap_rx;   // payloads delivered to protocol

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap_tx = new("ap_tx", this);
    ap_rx = new("ap_rx", this);
  endfunction

  task run_phase(uvm_phase phase);
    logic [255:0]  tx_lo, rx_lo;
    bit            tx_half, rx_half;
    int unsigned   idle;
    tx_half = 0; rx_half = 0; idle = 0;
    forever begin
      @(posedge vif.clk);
      if (!vif.rst_n) begin
        tx_half = 0; rx_half = 0;
        continue;
      end
      // ---- TX side: a beat transfers when lp_valid && pl_trdy
      if (vif.lp_valid && vif.pl_trdy) begin
        if (!tx_half) begin
          tx_lo   = vif.lp_data;
          tx_half = 1;
        end else begin
          ucie_flit_item it = ucie_flit_item::type_id::create("tx_item");
          it.payload = {vif.lp_data, tx_lo};
          it.die     = die;
          it.gap     = idle;
          it.t_stamp = $time;
          ap_tx.write(it);
          tx_half = 0;
          idle    = 0;
        end
      end else if (!tx_half) begin
        idle++;
      end
      // ---- RX side: every pl_valid cycle is a beat (no back-pressure)
      if (vif.pl_valid) begin
        if (!rx_half) begin
          rx_lo   = vif.pl_data;
          rx_half = 1;
        end else begin
          ucie_flit_item it = ucie_flit_item::type_id::create("rx_item");
          it.payload = {vif.pl_data, rx_lo};
          it.die     = die;
          it.t_stamp = $time;
          ap_rx.write(it);
          rx_half = 0;
        end
      end
    end
  endtask
endclass

// -----------------------------------------------------------------------------
// Agent
// -----------------------------------------------------------------------------
class ucie_fdi_agent extends uvm_agent;
  `uvm_component_utils(ucie_fdi_agent)

  ucie_fdi_sequencer  seqr;
  ucie_fdi_driver     drv;
  ucie_fdi_monitor    mon;
  virtual ucie_fdi_if vif;
  int unsigned        die;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    mon = ucie_fdi_monitor::type_id::create("mon", this);
    if (get_is_active() == UVM_ACTIVE) begin
      seqr = ucie_fdi_sequencer::type_id::create("seqr", this);
      drv  = ucie_fdi_driver::type_id::create("drv", this);
    end
  endfunction

  function void connect_phase(uvm_phase phase);
    mon.vif = vif;
    mon.die = die;
    if (get_is_active() == UVM_ACTIVE) begin
      drv.vif = vif;
      drv.seq_item_port.connect(seqr.seq_item_export);
    end
  endfunction
endclass
