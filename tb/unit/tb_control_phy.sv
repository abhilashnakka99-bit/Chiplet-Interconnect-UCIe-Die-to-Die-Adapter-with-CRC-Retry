
`timescale 1ns/1ps
module tb_control_phy;
  logic clk_i=0,rst_ni=0;
  logic start_i=0,sbinit_done_i=0,mbinit_done_i=0,mbtrain_done_i=0,linkinit_done_i=0;
  logic l1_req_i=0,l2_req_i=0,wake_req_i=0,retrain_req_i=0,phyretrain_done_i=0,train_error_i=0,recover_i=0;
  logic [3:0] state_o; logic link_active_o,training_o,error_o;
  logic pds_valid_i=0,pds_ready_o,pds_ready_i=1,stack_id_i=0; logic [7:0] next_tx_seq_i=1,byte_position_mod256_i=0;
  logic pds_valid_o; logic [15:0] pds_header_o; logic [5:0] pad_bytes; logic [2:0] zero_chunks;
  logic a_tx_valid=0,a_tx_ready,a_rx_valid,a_rx_ready=1; logic [63:0] a_tx_data=0,a_rx_data;
  logic b_tx_valid=0,b_tx_ready,b_rx_valid,b_rx_ready=1; logic [63:0] b_tx_data=0,b_rx_data;
  logic phy_tx_valid=0,phy_tx_ready,phy_rx_valid,phy_rx_ready=1; logic [543:0] phy_tx_data=0,phy_rx_data,phy_error_mask=0;
  logic phy_drop=0,phy_error_event,phy_drop_event; logic [31:0] phy_injected_count,phy_dropped_count;
  logic [127:0] lane_data_i=0; wire [127:0] lane_data_o; logic [63:0] lane_map_i=0; logic lane_map_valid;
  logic seq_alloc=0; logic [7:0] sequence_o;

  always #5 clk_i=~clk_i;
  ucie_link_fsm u_fsm(.*);
  ucie_pds_controller u_pds(.pds_valid_i,.pds_ready_o,.pds_ready_i,.stack_id_i,.next_tx_seq_i,.byte_position_mod256_i,.pds_valid_o,.pds_header_o,.pad_bytes_to_64_o(pad_bytes),.zero_64b_chunks_o(zero_chunks));
  ucie_sideband_channel #(.WIDTH(64)) u_sb(.clk_i,.rst_ni,
    .a_tx_valid_i(a_tx_valid),.a_tx_ready_o(a_tx_ready),.a_tx_data_i(a_tx_data),.a_rx_valid_o(a_rx_valid),.a_rx_ready_i(a_rx_ready),.a_rx_data_o(a_rx_data),
    .b_tx_valid_i(b_tx_valid),.b_tx_ready_o(b_tx_ready),.b_tx_data_i(b_tx_data),.b_rx_valid_o(b_rx_valid),.b_rx_ready_i(b_rx_ready),.b_rx_data_o(b_rx_data));
  ucie_behavioral_phy u_phy(.clk_i,.rst_ni,.tx_valid_i(phy_tx_valid),.tx_ready_o(phy_tx_ready),.tx_data_i(phy_tx_data),.error_mask_i(phy_error_mask),.drop_i(phy_drop),.rx_valid_o(phy_rx_valid),.rx_ready_i(phy_rx_ready),.rx_data_o(phy_rx_data),.error_injected_o(phy_error_event),.drop_event_o(phy_drop_event),.injected_count_o(phy_injected_count),.dropped_count_o(phy_dropped_count));
  ucie_lane_remap_16 u_lane(lane_data_i,lane_map_i,lane_data_o,lane_map_valid);
  ucie_seq_counter u_seq(.clk_i,.rst_ni,.allocate_i(seq_alloc),.sequence_o);
  task automatic tick; @(posedge clk_i); #1; endtask

  initial begin
    repeat(2) tick(); rst_ni=1; #1;
    start_i=1; tick(); start_i=0; if(state_o!=1 || !training_o) $fatal(1,"SBINIT transition");
    sbinit_done_i=1; tick(); sbinit_done_i=0; if(state_o!=2) $fatal(1,"MBINIT transition");
    mbinit_done_i=1; tick(); mbinit_done_i=0; if(state_o!=3) $fatal(1,"MBTRAIN transition");
    mbtrain_done_i=1; tick(); mbtrain_done_i=0; if(state_o!=4) $fatal(1,"LINKINIT transition");
    linkinit_done_i=1; tick(); linkinit_done_i=0; if(state_o!=5 || !link_active_o) $fatal(1,"ACTIVE transition");
    l1_req_i=1; tick(); l1_req_i=0; if(state_o!=6) $fatal(1,"L1 transition");
    l2_req_i=1; tick(); l2_req_i=0; if(state_o!=7) $fatal(1,"L2 transition");
    wake_req_i=1; tick(); wake_req_i=0; if(state_o!=8) $fatal(1,"PHYRETRAIN transition");
    phyretrain_done_i=1; tick(); phyretrain_done_i=0; if(state_o!=5) $fatal(1,"retrain exit");
    train_error_i=1; tick(); train_error_i=0; if(state_o!=9 || !error_o) $fatal(1,"TRAINERROR transition");
    recover_i=1; tick(); recover_i=0; if(state_o!=0) $fatal(1,"recovery transition");
    pds_valid_i=1; #1;
    if(!pds_valid_o || !pds_ready_o || pds_header_o!==16'hCF1F || pad_bytes!=62 || zero_chunks!=3) $fatal(1,"PDS helper mismatch");
    tick(); pds_valid_i=0;
    byte_position_mod256_i=64; #1;
    if(pad_bytes!=62 || zero_chunks!=2) $fatal(1,"PDS 256B padding mismatch");
    a_tx_valid=1; a_tx_data=64'h123456789ABCDEF0; tick(); a_tx_valid=0;
    if(!b_rx_valid || b_rx_data!=64'h123456789ABCDEF0) $fatal(1,"sideband A-to-B");
    b_tx_valid=1; b_tx_data=64'h0FEDCBA987654321; tick(); b_tx_valid=0;
    if(!a_rx_valid || a_rx_data!=64'h0FEDCBA987654321) $fatal(1,"sideband B-to-A");
    tick();
    phy_tx_valid=1; phy_tx_data=544'h123456789ABCDEF; phy_error_mask='0; phy_error_mask[7]=1; tick(); phy_tx_valid=0;
    if(!phy_rx_valid || !phy_error_event || phy_rx_data!==(544'h123456789ABCDEF ^ (544'b1<<7)) || phy_injected_count!=1) $fatal(1,"PHY error injection");
    phy_tx_valid=1; phy_drop=1; tick(); phy_tx_valid=0; phy_drop=0;
    if(!phy_drop_event || phy_dropped_count!=1) $fatal(1,"PHY drop injection");

    // Identity permutation.
    for(int lane=0;lane<16;lane++) begin
      lane_data_i[lane*8+:8]=8'hA0+lane;
      lane_map_i[lane*4+:4]=lane[3:0];
    end
    #1;
    $display("LANE DBG selectors=%h %h %h %h %h %h %h %h onehots=%h %h %h %h %h %h %h %h mask=%h",
      lane_map_i[3:0],lane_map_i[7:4],lane_map_i[11:8],lane_map_i[15:12],
      lane_map_i[19:16],lane_map_i[23:20],lane_map_i[27:24],lane_map_i[31:28],
      u_lane.lane_sel_oh[0],u_lane.lane_sel_oh[1],u_lane.lane_sel_oh[2],u_lane.lane_sel_oh[3],
      u_lane.lane_sel_oh[4],u_lane.lane_sel_oh[5],u_lane.lane_sel_oh[6],u_lane.lane_sel_oh[7],u_lane.coverage_mask);
    if(!lane_map_valid || lane_data_o!==lane_data_i)
      $fatal(1,"lane identity mapping: valid=%b map=%h out=%h expected=%h",lane_map_valid,lane_map_i,lane_data_o,lane_data_i);

    // Reverse permutation exercises every selector 0..15 in a nontrivial order.
    for(int lane=0;lane<16;lane++) lane_map_i[lane*4+:4]=4'(15-lane);
    #1;
    if(!lane_map_valid) $fatal(1,"reverse lane map rejected");
    for(int lane=0;lane<16;lane++)
      if(lane_data_o[lane*8+:8]!==lane_data_i[(15-lane)*8+:8])
        $fatal(1,"reverse lane %0d mismatch",lane);

    // Duplicate selector must be rejected and output suppressed.
    lane_map_i[7:4]=lane_map_i[3:0]; #1;
    if(lane_map_valid || lane_data_o!=='0) $fatal(1,"duplicate lane map accepted");

    seq_alloc=1; tick(); seq_alloc=0; if(sequence_o!=2) $fatal(1,"sequence allocator");
    $display("PASS: link states, PDS padding helper, sideband, behavioral PHY, lane permutations and sequence counter");
    $finish;
  end
endmodule
