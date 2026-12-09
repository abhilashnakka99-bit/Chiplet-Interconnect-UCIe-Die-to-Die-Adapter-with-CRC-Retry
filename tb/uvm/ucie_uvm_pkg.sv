package ucie_uvm_pkg;
  import uvm_pkg::*;
  \`include "uvm_macros.svh"

  class ucie_txn extends uvm_sequence_item;
    rand bit [15:0] header;
    rand bit [511:0] payload;
    rand bit [15:0] crc;
    constraint regular_header_c {
      header[7:6] inside {2'b00,2'b01};
      header[4] == 1'b0;
      header[15:14] == 2'b00;
      header[13:12] == 2'b00;
      {header[3:0],header[11:8]} != 8'h00;
    }
    \`uvm_object_utils_begin(ucie_txn)
      \`uvm_field_int(header,UVM_ALL_ON)
      \`uvm_field_int(payload,UVM_ALL_ON)
      \`uvm_field_int(crc,UVM_ALL_ON)
    \`uvm_object_utils_end
    function new(string name="ucie_txn"); super.new(name); endfunction
  endclass

  class ucie_observed_flit extends uvm_sequence_item;
    bit [543:0] flit;
    \`uvm_object_utils_begin(ucie_observed_flit)
      \`uvm_field_int(flit,UVM_ALL_ON)
    \`uvm_object_utils_end
    function new(string name="ucie_observed_flit"); super.new(name); endfunction
  endclass

  class ucie_flit_sequence extends uvm_sequence #(ucie_txn);
    \`uvm_object_utils(ucie_flit_sequence)
    function new(string name="ucie_flit_sequence"); super.new(name); endfunction
    task body();
      ucie_txn req;
      repeat (100) begin
        req=ucie_txn::type_id::create("req");
        start_item(req);
        if (!req.randomize()) \`uvm_fatal("RAND","Could not randomize transaction")
        finish_item(req);
      end
    endtask
  endclass

  class ucie_driver extends uvm_driver #(ucie_txn);
    \`uvm_component_utils(ucie_driver)
    virtual ucie_flit_if vif;
    uvm_analysis_port #(ucie_observed_flit) expected_ap;
    function new(string name,uvm_component parent);
      super.new(name,parent); expected_ap=new("expected_ap",this);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual ucie_flit_if)::get(this,"","vif",vif))
        \`uvm_fatal("NOVIF","Driver virtual interface not configured")
    endfunction
    task run_phase(uvm_phase phase);
      ucie_txn req;
      ucie_observed_flit exp;
      vif.in_valid<=0;
      wait(vif.rst_n===1'b1);
      forever begin
        seq_item_port.get_next_item(req);
        @(negedge vif.clk);
        vif.header<=req.header;
        vif.payload<=req.payload;
        vif.crc<=req.crc;
        vif.in_valid<=1;
        // Queue expected data before the DUT can present the output to monitor.
        exp=ucie_observed_flit::type_id::create("expected");
        exp.flit={req.crc,req.payload,req.header};
        expected_ap.write(exp);
        do @(posedge vif.clk); while (!vif.in_ready);
        @(negedge vif.clk);
        vif.in_valid<=0;
        seq_item_port.item_done();
      end
    endtask
  endclass

  class ucie_monitor extends uvm_component;
    \`uvm_component_utils(ucie_monitor)
    virtual ucie_flit_if vif;
    uvm_analysis_port #(ucie_observed_flit) observed_ap;
    function new(string name,uvm_component parent);
      super.new(name,parent); observed_ap=new("observed_ap",this);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual ucie_flit_if)::get(this,"","vif",vif))
        \`uvm_fatal("NOVIF","Monitor virtual interface not configured")
    endfunction
    task run_phase(uvm_phase phase);
      ucie_observed_flit item;
      forever begin
        @(posedge vif.clk);
        if (vif.out_valid && vif.out_ready) begin
          item=ucie_observed_flit::type_id::create("observed");
          item.flit=vif.flit;
          observed_ap.write(item);
        end
      end
    endtask
  endclass

  \`uvm_analysis_imp_decl(_expected)
  \`uvm_analysis_imp_decl(_observed)
  class ucie_scoreboard extends uvm_component;
    \`uvm_component_utils(ucie_scoreboard)
    uvm_analysis_imp_expected #(ucie_observed_flit,ucie_scoreboard) expected_export;
    uvm_analysis_imp_observed #(ucie_observed_flit,ucie_scoreboard) observed_export;
    ucie_observed_flit expected_q[$];
    int unsigned compared;
    function new(string name,uvm_component parent);
      super.new(name,parent);
      expected_export=new("expected_export",this);
      observed_export=new("observed_export",this);
      compared=0;
    endfunction
    function void write_expected(ucie_observed_flit item);
      ucie_observed_flit copy_item=ucie_observed_flit::type_id::create("copy_item");
      copy_item.flit=item.flit;
      expected_q.push_back(copy_item);
    endfunction
    function void write_observed(ucie_observed_flit item);
      ucie_observed_flit expected_item;
      if (expected_q.size()==0) \`uvm_fatal("SCOREBOARD","Unexpected observed flit")
      expected_item=expected_q.pop_front();
      if (item.flit !== expected_item.flit)
        \`uvm_fatal("SCOREBOARD",$sformatf("Mismatch exp=%h got=%h",expected_item.flit,item.flit))
      compared++;
    endfunction
    function void report_phase(uvm_phase phase);
      super.report_phase(phase);
      if (expected_q.size()!=0) \`uvm_error("SCOREBOARD",$sformatf("%0d expected flits not observed",expected_q.size()))
      \`uvm_info("SCOREBOARD",$sformatf("Compared %0d flits",compared),UVM_LOW)
    endfunction
  endclass

  class ucie_coverage extends uvm_subscriber #(ucie_observed_flit);
    \`uvm_component_utils(ucie_coverage)
    bit [1:0] protocol_id;
    bit stack_id;
    bit [7:0] sequence_num;
    covergroup flit_cg;
      cp_protocol: coverpoint protocol_id { bins adapter_nop={0}; bins protocol_flit={1}; }
      cp_stack: coverpoint stack_id { bins stack0={0}; bins stack1={1}; }
      cp_sequence: coverpoint sequence_num { bins low={[1:63]}; bins middle={[64:191]}; bins high={[192:255]}; }
      protocol_stack: cross cp_protocol,cp_stack;
    endgroup
    function new(string name,uvm_component parent);
      super.new(name,parent); flit_cg=new();
    endfunction
    function void write(ucie_observed_flit item);
      protocol_id=item.flit[7:6];
      stack_id=item.flit[5];
      sequence_num={item.flit[3:0],item.flit[11:8]};
      flit_cg.sample();
    endfunction
    function void report_phase(uvm_phase phase);
      super.report_phase(phase);
      \`uvm_info("COVERAGE",$sformatf("Formatter smoke coverage=%0.2f%%",flit_cg.get_coverage()),UVM_LOW)
    endfunction
  endclass

  class ucie_agent extends uvm_agent;
    \`uvm_component_utils(ucie_agent)
    uvm_sequencer #(ucie_txn) sequencer;
    ucie_driver driver;
    ucie_monitor monitor;
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      monitor=ucie_monitor::type_id::create("monitor",this);
      if (is_active==UVM_ACTIVE) begin
        sequencer=uvm_sequencer#(ucie_txn)::type_id::create("sequencer",this);
        driver=ucie_driver::type_id::create("driver",this);
      end
    endfunction
    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      if (is_active==UVM_ACTIVE) driver.seq_item_port.connect(sequencer.seq_item_export);
    endfunction
  endclass

  class ucie_env extends uvm_env;
    \`uvm_component_utils(ucie_env)
    ucie_agent agent;
    ucie_scoreboard scoreboard;
    ucie_coverage coverage;
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      agent=ucie_agent::type_id::create("agent",this);
      scoreboard=ucie_scoreboard::type_id::create("scoreboard",this);
      coverage=ucie_coverage::type_id::create("coverage",this);
    endfunction
    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      agent.driver.expected_ap.connect(scoreboard.expected_export);
      agent.monitor.observed_ap.connect(scoreboard.observed_export);
      agent.monitor.observed_ap.connect(coverage.analysis_export);
    endfunction
  endclass

  class ucie_smoke_test extends uvm_test;
    \`uvm_component_utils(ucie_smoke_test)
    ucie_env env;
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase); env=ucie_env::type_id::create("env",this);
    endfunction
    task run_phase(uvm_phase phase);
      ucie_flit_sequence seq;
      phase.raise_objection(this);
      seq=ucie_flit_sequence::type_id::create("seq");
      seq.start(env.agent.sequencer);
      repeat(3) @(posedge env.agent.monitor.vif.clk);
      phase.drop_objection(this);
    endtask
  endclass
endpackage
