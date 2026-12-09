package ucie_uvm_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  class ucie_mainband_item extends uvm_sequence_item;
    rand bit [511:0] payload;
    rand bit stack_id;
    bit [7:0] seq_num;
    bit pds_after;
    `uvm_object_utils_begin(ucie_mainband_item)
      `uvm_field_int(payload,UVM_ALL_ON)
      `uvm_field_int(stack_id,UVM_ALL_ON)
      `uvm_field_int(seq_num,UVM_ALL_ON)
      `uvm_field_int(pds_after,UVM_ALL_ON)
    `uvm_object_utils_end
    function new(string name="ucie_mainband_item"); super.new(name); endfunction
  endclass

  class ucie_sideband_item extends uvm_sequence_item;
    rand bit [4:0] opcode;
    rand bit [56:0] header_rest;
    rand bit [63:0] data;
    bit [61:0] header;
    bit has_data, data32;
    constraint legal_opcode_c {
      opcode inside {5'b00000,5'b00001,5'b00100,5'b00101,5'b01000,
                     5'b01001,5'b01100,5'b01101,5'b10000,5'b10001,
                     5'b10010,5'b11001,5'b11011};
    }
    `uvm_object_utils_begin(ucie_sideband_item)
      `uvm_field_int(opcode,UVM_ALL_ON)
      `uvm_field_int(header_rest,UVM_ALL_ON)
      `uvm_field_int(data,UVM_ALL_ON)
      `uvm_field_int(header,UVM_ALL_ON)
      `uvm_field_int(has_data,UVM_ALL_ON)
      `uvm_field_int(data32,UVM_ALL_ON)
    `uvm_object_utils_end
    function new(string name="ucie_sideband_item"); super.new(name); endfunction
    function void post_randomize();
      header={header_rest,opcode};
      has_data=1'b0; data32=1'b0;
      case(opcode)
        5'b00001,5'b00101,5'b10001: begin has_data=1'b1; data32=1'b1; end
        5'b01001,5'b01101,5'b11001,5'b11011: has_data=1'b1;
        default: begin end
      endcase
    endfunction
  endclass

  class ucie_mainband_sequence extends uvm_sequence #(ucie_mainband_item);
    `uvm_object_utils(ucie_mainband_sequence)
    function new(string name="ucie_mainband_sequence"); super.new(name); endfunction
    task body();
      ucie_mainband_item req;
      for(int i=0;i<260;i++) begin
        req=ucie_mainband_item::type_id::create("req");
        start_item(req);
        if(!req.randomize()) `uvm_fatal("RAND","Mainband randomization failed")
        req.pds_after=((i%16)==15);
        finish_item(req);
      end
    endtask
  endclass

  class ucie_sideband_sequence extends uvm_sequence #(ucie_sideband_item);
    `uvm_object_utils(ucie_sideband_sequence)
    function new(string name="ucie_sideband_sequence"); super.new(name); endfunction
    task body();
      ucie_sideband_item req;
      repeat(64) begin
        req=ucie_sideband_item::type_id::create("req");
        start_item(req);
        if(!req.randomize()) `uvm_fatal("RAND","Sideband randomization failed")
        finish_item(req);
      end
    endtask
  endclass

  class ucie_mainband_driver extends uvm_driver #(ucie_mainband_item);
    `uvm_component_utils(ucie_mainband_driver)
    virtual ucie_flit_if vif;
    uvm_analysis_port #(ucie_mainband_item) expected_ap;
    function new(string name,uvm_component parent);
      super.new(name,parent); expected_ap=new("expected_ap",this);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if(!uvm_config_db#(virtual ucie_flit_if)::get(this,"","vif",vif))
        `uvm_fatal("NOVIF","Mainband driver interface missing")
    endfunction
    task run_phase(uvm_phase phase);
      ucie_mainband_item req, expected;
      bit [7:0] sent_seq, next_seq;
      vif.fdi_tx_valid<=0; vif.pds_req<=0; vif.retry_header_valid<=0;
      wait(vif.rst_n===1'b1);
      forever begin
        seq_item_port.get_next_item(req);
        @(negedge vif.clk);
        // Capture the sequence allocated to this request before the
        // acceptance edge increments the allocator.
        sent_seq=vif.tx_sequence_debug;
        vif.fdi_tx_payload<=req.payload;
        vif.fdi_tx_stack<=req.stack_id;
        vif.fdi_tx_mode<=2'b00;
        vif.fdi_tx_valid<=1;
        do @(posedge vif.clk); while(!vif.fdi_tx_ready);
        req.seq_num=sent_seq;
        @(negedge vif.clk); vif.fdi_tx_valid<=0;

        expected=ucie_mainband_item::type_id::create("expected");
        expected.copy(req);
        expected_ap.write(expected);

        do @(posedge vif.clk); while(!vif.fdi_rx_valid);
        if(vif.rx_crc_error || vif.framing_error || vif.format_error ||
           vif.tx_replay_overflow)
          `uvm_error("ADAPTER","Error flag observed in mainband loopback")

        // Positive ACK for the exact internal sequence assigned by adapter.
        @(negedge vif.clk);
        vif.retry_header={
          (8'h10 | {4'b0000,sent_seq[3:0]}),
          {4'b0000,sent_seq[7:4]}
        };
        vif.retry_header_valid<=1;
        do @(posedge vif.clk); while(!vif.retry_header_ready);
        @(negedge vif.clk); vif.retry_header_valid<=0;

        if(req.pds_after) begin
          next_seq=(sent_seq==8'hFF) ? 8'h01 : sent_seq+8'd1;
          vif.next_rx_seq<=next_seq;
          vif.pds_req<=1;
          do @(posedge vif.clk); while(vif.pds_ready);
          @(negedge vif.clk); vif.pds_req<=0;
          wait(vif.pds_ready);
          wait(vif.rdi_tx_stream_pos==8'h00);
        end
        seq_item_port.item_done();
      end
    endtask
  endclass

  class ucie_sideband_driver extends uvm_driver #(ucie_sideband_item);
    `uvm_component_utils(ucie_sideband_driver)
    virtual ucie_flit_if vif;
    uvm_analysis_port #(ucie_sideband_item) expected_ap;
    function new(string name,uvm_component parent);
      super.new(name,parent); expected_ap=new("expected_ap",this);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if(!uvm_config_db#(virtual ucie_flit_if)::get(this,"","vif",vif))
        `uvm_fatal("NOVIF","Sideband driver interface missing")
    endfunction
    task run_phase(uvm_phase phase);
      ucie_sideband_item req, expected;
      vif.sb_request_valid<=0; wait(vif.rst_n===1'b1);
      forever begin
        seq_item_port.get_next_item(req);
        @(negedge vif.clk);
        vif.sb_request_header<={2'b00,req.header};
        vif.sb_request_data<=req.data;
        vif.sb_data_present<=req.has_data;
        vif.sb_data_32bit<=req.data32;
        vif.sb_request_valid<=1;
        do @(posedge vif.clk); while(!vif.sb_request_ready);
        @(negedge vif.clk); vif.sb_request_valid<=0;

        expected=ucie_sideband_item::type_id::create("expected");
        expected.copy(req);
        expected_ap.write(expected);
        do @(posedge vif.clk); while(!vif.sb_rx_packet_valid);
        seq_item_port.item_done();
      end
    endtask
  endclass

  class ucie_mainband_monitor extends uvm_monitor;
    `uvm_component_utils(ucie_mainband_monitor)
    virtual ucie_flit_if vif;
    uvm_analysis_port #(ucie_mainband_item) observed_ap;
    function new(string name,uvm_component parent);
      super.new(name,parent); observed_ap=new("observed_ap",this);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if(!uvm_config_db#(virtual ucie_flit_if)::get(this,"","vif",vif))
        `uvm_fatal("NOVIF","Mainband monitor interface missing")
    endfunction
    task run_phase(uvm_phase phase);
      ucie_mainband_item item;
      forever begin
        @(posedge vif.clk);
        if(vif.fdi_rx_valid && vif.fdi_rx_ready) begin
          item=ucie_mainband_item::type_id::create("observed");
          item.payload=vif.fdi_rx_payload;
          observed_ap.write(item);
        end
      end
    endtask
  endclass

  class ucie_sideband_monitor extends uvm_monitor;
    `uvm_component_utils(ucie_sideband_monitor)
    virtual ucie_flit_if vif;
    uvm_analysis_port #(ucie_sideband_item) observed_ap;
    function new(string name,uvm_component parent);
      super.new(name,parent); observed_ap=new("observed_ap",this);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if(!uvm_config_db#(virtual ucie_flit_if)::get(this,"","vif",vif))
        `uvm_fatal("NOVIF","Sideband monitor interface missing")
    endfunction
    task run_phase(uvm_phase phase);
      ucie_sideband_item item;
      forever begin
        @(posedge vif.clk);
        if(vif.sb_rx_packet_valid && vif.sb_rx_packet_ready) begin
          item=ucie_sideband_item::type_id::create("observed");
          item.header=vif.sb_rx_header[61:0];
          item.data=vif.sb_rx_data;
          item.has_data=vif.sb_rx_has_data;
          item.data32=vif.sb_rx_data32;
          observed_ap.write(item);
          if(vif.sb_rx_parity_error || vif.sb_rx_opcode_error)
            `uvm_error("SIDEBAND","Sideband parity/opcode error")
        end
      end
    endtask
  endclass

  `uvm_analysis_imp_decl(_mb_exp)
  `uvm_analysis_imp_decl(_mb_obs)
  `uvm_analysis_imp_decl(_sb_exp)
  `uvm_analysis_imp_decl(_sb_obs)
  class ucie_adapter_scoreboard extends uvm_component;
    `uvm_component_utils(ucie_adapter_scoreboard)
    uvm_analysis_imp_mb_exp #(ucie_mainband_item,ucie_adapter_scoreboard) mb_expected_export;
    uvm_analysis_imp_mb_obs #(ucie_mainband_item,ucie_adapter_scoreboard) mb_observed_export;
    uvm_analysis_imp_sb_exp #(ucie_sideband_item,ucie_adapter_scoreboard) sb_expected_export;
    uvm_analysis_imp_sb_obs #(ucie_sideband_item,ucie_adapter_scoreboard) sb_observed_export;
    ucie_mainband_item mb_expected_q[$];
    ucie_sideband_item sb_expected_q[$];
    int unsigned mb_compared, sb_compared;
    function new(string name,uvm_component parent);
      super.new(name,parent);
      mb_expected_export=new("mb_expected_export",this);
      mb_observed_export=new("mb_observed_export",this);
      sb_expected_export=new("sb_expected_export",this);
      sb_observed_export=new("sb_observed_export",this);
      mb_compared=0; sb_compared=0;
    endfunction
    function void write_mb_exp(ucie_mainband_item item);
      ucie_mainband_item c=ucie_mainband_item::type_id::create("mb_copy");
      c.copy(item); mb_expected_q.push_back(c);
    endfunction
    function void write_mb_obs(ucie_mainband_item item);
      ucie_mainband_item exp_item;
      if(mb_expected_q.size()==0) `uvm_fatal("MB_SB","Unexpected FDI payload")
      exp_item=mb_expected_q.pop_front();
      if(item.payload!==exp_item.payload)
        `uvm_error("MB_SB","FDI payload mismatch after RDI loopback")
      else mb_compared++;
    endfunction
    function void write_sb_exp(ucie_sideband_item item);
      ucie_sideband_item c=ucie_sideband_item::type_id::create("sb_copy");
      c.copy(item); sb_expected_q.push_back(c);
    endfunction
    function void write_sb_obs(ucie_sideband_item item);
      ucie_sideband_item exp_item;
      bit [63:0] normalized_data;
      if(sb_expected_q.size()==0) `uvm_fatal("SB_SB","Unexpected sideband packet")
      exp_item=sb_expected_q.pop_front();
      normalized_data=exp_item.data32 ? {32'b0,exp_item.data[31:0]} : exp_item.data;
      if(item.header!==exp_item.header || item.has_data!==exp_item.has_data ||
         item.data32!==exp_item.data32 ||
         (item.has_data && item.data!==normalized_data))
        `uvm_error("SB_SB","Sideband header/data mismatch")
      else sb_compared++;
    endfunction
    function void report_phase(uvm_phase phase);
      super.report_phase(phase);
      if(mb_expected_q.size()!=0) `uvm_error("MB_SB",$sformatf("%0d mainband transactions remain",mb_expected_q.size()))
      if(sb_expected_q.size()!=0) `uvm_error("SB_SB",$sformatf("%0d sideband transactions remain",sb_expected_q.size()))
      if(mb_compared!=260) `uvm_error("MB_COUNT",$sformatf("Expected 260 mainband payloads, compared %0d",mb_compared))
      if(sb_compared!=64) `uvm_error("SB_COUNT",$sformatf("Expected 64 sideband packets, compared %0d",sb_compared))
      `uvm_info("SCOREBOARD",$sformatf("Mainband payloads=%0d; sideband packets=%0d",mb_compared,sb_compared),UVM_LOW)
    endfunction
  endclass

  class ucie_functional_coverage extends uvm_component;
    `uvm_component_utils(ucie_functional_coverage)
    virtual ucie_flit_if vif;
    bit [7:0] seq_sample;
    bit stack_sample, pds_sample, sb_has_data_sample, sb_data32_sample;
    bit [4:0] sb_opcode_sample;
    bit [5:0] offset_sample, credit_sample;
    bit [3:0] state_sample;
    covergroup mainband_cg;
      cp_seq: coverpoint seq_sample {
        bins low={[1:63]}; bins middle={[64:191]}; bins high={[192:255]};
      }
      cp_stack: coverpoint stack_sample { bins stack0={0}; bins stack1={1}; }
      cp_pds: coverpoint pds_sample { bins regular={0}; bins pds_marker={1}; }
      cp_offset: coverpoint offset_sample {
        bins aligned={0}; bins four_byte_phase={4}; bins eight_byte_phase={8}; bins other=default;
      }
      cp_state: coverpoint state_sample {
        bins active={4'h1}; bins pmnak={4'h3}; bins l1={4'h4}; bins l2={4'h8};
        bins retrain={4'hB}; bins reset={4'h0}; bins link_error={4'hA};
      }
      seq_stack_cross: cross cp_seq,cp_stack;
      seq_pds_cross: cross cp_seq,cp_pds;
    endgroup
    covergroup sideband_cg;
      cp_opcode: coverpoint sb_opcode_sample {
        bins mem_read32={5'b00000}; bins mem_write32={5'b00001};
        bins cfg_read32={5'b00100}; bins cfg_write32={5'b00101};
        bins mem_read64={5'b01000}; bins mem_write64={5'b01001};
        bins cfg_read64={5'b01100}; bins cfg_write64={5'b01101};
        bins completion_no_data={5'b10000};
        bins completion_data32={5'b10001};
        bins message_no_data={5'b10010};
        bins completion_data64={5'b11001};
        bins message_data64={5'b11011};
      }
      cp_has_data: coverpoint sb_has_data_sample { bins no_data={0}; bins with_data={1}; }
      cp_width: coverpoint sb_data32_sample { bins data32={1}; bins data64_or_none={0}; }
      cp_credit: coverpoint credit_sample {
        bins zero={0}; bins low={[1:3]}; bins middle={[4:15]}; bins high={[16:32]};
      }
      type_width_cross: cross cp_has_data,cp_width;
    endgroup
    function new(string name,uvm_component parent);
      super.new(name,parent); mainband_cg=new(); sideband_cg=new();
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if(!uvm_config_db#(virtual ucie_flit_if)::get(this,"","vif",vif))
        `uvm_fatal("NOVIF","Coverage interface missing")
    endfunction
    task run_phase(uvm_phase phase);
      forever begin
        @(posedge vif.clk);
        if(vif.fdi_tx_valid && vif.fdi_tx_ready) begin
          seq_sample=vif.tx_sequence_debug;
          stack_sample=vif.fdi_tx_stack;
          offset_sample=vif.rdi_tx_stream_pos[5:0];
          state_sample=vif.fdi_pl_state_sts;
          pds_sample=1'b0;
          mainband_cg.sample();
        end
        if(vif.pds_seen) begin
          offset_sample=vif.rdi_tx_stream_pos[5:0];
          state_sample=vif.fdi_pl_state_sts;
          pds_sample=1'b1;
          mainband_cg.sample();
        end
        if(vif.sb_rx_packet_valid && vif.sb_rx_packet_ready) begin
          sb_opcode_sample=vif.sb_rx_header[4:0];
          sb_has_data_sample=vif.sb_rx_has_data;
          sb_data32_sample=vif.sb_rx_data32;
          credit_sample=vif.sb_credits;
          sideband_cg.sample();
        end
      end
    endtask
    function void report_phase(uvm_phase phase);
      super.report_phase(phase);
      `uvm_info("COVERAGE",$sformatf("Mainband=%0.2f%% Sideband=%0.2f%%",
        mainband_cg.get_coverage(),sideband_cg.get_coverage()),UVM_LOW)
    endfunction
  endclass

  class ucie_mainband_agent extends uvm_agent;
    `uvm_component_utils(ucie_mainband_agent)
    uvm_sequencer #(ucie_mainband_item) sequencer;
    ucie_mainband_driver driver;
    ucie_mainband_monitor monitor;
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      monitor=ucie_mainband_monitor::type_id::create("monitor",this);
      if(is_active==UVM_ACTIVE) begin
        sequencer=uvm_sequencer#(ucie_mainband_item)::type_id::create("sequencer",this);
        driver=ucie_mainband_driver::type_id::create("driver",this);
      end
    endfunction
    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      if(is_active==UVM_ACTIVE) driver.seq_item_port.connect(sequencer.seq_item_export);
    endfunction
  endclass

  class ucie_sideband_agent extends uvm_agent;
    `uvm_component_utils(ucie_sideband_agent)
    uvm_sequencer #(ucie_sideband_item) sequencer;
    ucie_sideband_driver driver;
    ucie_sideband_monitor monitor;
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      monitor=ucie_sideband_monitor::type_id::create("monitor",this);
      if(is_active==UVM_ACTIVE) begin
        sequencer=uvm_sequencer#(ucie_sideband_item)::type_id::create("sequencer",this);
        driver=ucie_sideband_driver::type_id::create("driver",this);
      end
    endfunction
    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      if(is_active==UVM_ACTIVE) driver.seq_item_port.connect(sequencer.seq_item_export);
    endfunction
  endclass

  class ucie_adapter_env extends uvm_env;
    `uvm_component_utils(ucie_adapter_env)
    ucie_mainband_agent mainband;
    ucie_sideband_agent sideband;
    ucie_adapter_scoreboard scoreboard;
    ucie_functional_coverage coverage;
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      mainband=ucie_mainband_agent::type_id::create("mainband",this);
      sideband=ucie_sideband_agent::type_id::create("sideband",this);
      scoreboard=ucie_adapter_scoreboard::type_id::create("scoreboard",this);
      coverage=ucie_functional_coverage::type_id::create("coverage",this);
    endfunction
    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      mainband.driver.expected_ap.connect(scoreboard.mb_expected_export);
      mainband.monitor.observed_ap.connect(scoreboard.mb_observed_export);
      sideband.driver.expected_ap.connect(scoreboard.sb_expected_export);
      sideband.monitor.observed_ap.connect(scoreboard.sb_observed_export);
    endfunction
  endclass

  class ucie_adapter_test extends uvm_test;
    `uvm_component_utils(ucie_adapter_test)
    ucie_adapter_env env;
    function new(string name,uvm_component parent); super.new(name,parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase); env=ucie_adapter_env::type_id::create("env",this);
    endfunction
    task run_phase(uvm_phase phase);
      ucie_mainband_sequence mb_seq;
      ucie_sideband_sequence sb_seq;
      phase.raise_objection(this);
      mb_seq=ucie_mainband_sequence::type_id::create("mb_seq");
      sb_seq=ucie_sideband_sequence::type_id::create("sb_seq");
      fork
        mb_seq.start(env.mainband.sequencer);
        sb_seq.start(env.sideband.sequencer);
      join
      repeat(10) @(posedge env.mainband.monitor.vif.clk);
      phase.drop_objection(this);
    endtask
  endclass
endpackage
