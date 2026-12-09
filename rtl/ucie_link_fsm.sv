// High-level link initialization/training state model.
// Detailed MBINIT/MBTRAIN substates and electrical training are abstracted.
module ucie_link_fsm (
    input logic clk_i, input logic rst_ni,
    input logic start_i, input logic sbinit_done_i,
    input logic mbinit_done_i, input logic mbtrain_done_i,
    input logic linkinit_done_i, input logic l1_req_i,
    input logic l2_req_i, input logic wake_req_i,
    input logic retrain_req_i, input logic phyretrain_done_i,
    input logic train_error_i, input logic recover_i,
    output logic [3:0] state_o,
    output logic link_active_o, output logic training_o, output logic error_o
);
    typedef enum logic [3:0] {
        ST_RESET=4'd0, ST_SBINIT=4'd1, ST_MBINIT=4'd2,
        ST_MBTRAIN=4'd3, ST_LINKINIT=4'd4, ST_ACTIVE=4'd5,
        ST_L1=4'd6, ST_L2=4'd7, ST_PHYRETRAIN=4'd8, ST_TRAINERROR=4'd9
    } state_t;
    state_t state_q, state_d;
    assign state_o = state_q;
    assign link_active_o = (state_q == ST_ACTIVE);
    assign training_o = (state_q inside {ST_SBINIT,ST_MBINIT,ST_MBTRAIN,ST_LINKINIT,ST_PHYRETRAIN});
    assign error_o = (state_q == ST_TRAINERROR);
    always_comb begin
        state_d = state_q;
        if (train_error_i && state_q != ST_RESET) state_d = ST_TRAINERROR;
        else begin
            case (state_q)
                ST_RESET: if (start_i) state_d=ST_SBINIT;
                ST_SBINIT: if (sbinit_done_i) state_d=ST_MBINIT;
                ST_MBINIT: if (mbinit_done_i) state_d=ST_MBTRAIN;
                ST_MBTRAIN: if (mbtrain_done_i) state_d=ST_LINKINIT;
                ST_LINKINIT: if (linkinit_done_i) state_d=ST_ACTIVE;
                ST_ACTIVE: begin
                    if (retrain_req_i) state_d=ST_PHYRETRAIN;
                    else if (l1_req_i) state_d=ST_L1;
                end
                ST_L1: begin
                    if (retrain_req_i || wake_req_i) state_d=ST_PHYRETRAIN;
                    else if (l2_req_i) state_d=ST_L2;
                end
                ST_L2: if (wake_req_i || retrain_req_i) state_d=ST_PHYRETRAIN;
                ST_PHYRETRAIN: if (phyretrain_done_i) state_d=ST_ACTIVE;
                ST_TRAINERROR: if (recover_i) state_d=ST_RESET;
                default: state_d=ST_TRAINERROR;
            endcase
        end
    end
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) state_q <= ST_RESET;
        else state_q <= state_d;
    end
`ifndef SYNTHESIS
    property p_active_only_after_linkinit;
        @(posedge clk_i) disable iff (!rst_ni)
            $rose(link_active_o) |-> $past((state_q == ST_LINKINIT && linkinit_done_i) || (state_q == ST_PHYRETRAIN && phyretrain_done_i));
    endproperty
    assert property (p_active_only_after_linkinit);
`endif
endmodule
