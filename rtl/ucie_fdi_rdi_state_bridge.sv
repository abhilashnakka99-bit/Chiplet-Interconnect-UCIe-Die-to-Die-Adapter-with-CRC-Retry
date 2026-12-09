// Single-stack FDI/RDI state bridge. RDI state status is authoritative:
// RDI Active/LinkError/Retrain is propagated before the FDI status changes.
module ucie_fdi_rdi_state_bridge (
    input logic clk_i, input logic rst_ni,
    input logic [3:0] fdi_lp_state_req_i, input logic fdi_lp_linkerror_i,
    input logic [3:0] rdi_pl_state_sts_i, input logic rdi_pl_inband_pres_i,
    input logic adapter_linkerror_i, input logic adapter_params_done_i,
    input logic adapter_retrain_req_i,
    output logic [3:0] rdi_lp_state_req_o, output logic rdi_lp_linkerror_o,
    output logic [3:0] fdi_pl_state_sts_o, output logic fdi_pl_inband_pres_o,
    output logic tx_enable_o, output logic rx_enable_o, output logic state_error_o
);
    localparam logic [3:0] ST_RESET=4'h0, ST_ACTIVE=4'h1, ST_ACTIVE_PMNAK=4'h3;
    localparam logic [3:0] ST_L1=4'h4, ST_L2=4'h8, ST_LINKRESET=4'h9;
    localparam logic [3:0] ST_LINKERROR=4'hA, ST_RETRAIN=4'hB, ST_DISABLED=4'hC;
    logic [3:0] rdi_req_q, fdi_status_q;
    logic fdi_req_legal, rdi_status_legal, linkerror_req;

    assign linkerror_req=fdi_lp_linkerror_i || adapter_linkerror_i;
    assign rdi_lp_state_req_o=rdi_req_q;
    assign rdi_lp_linkerror_o=linkerror_req;
    assign fdi_pl_state_sts_o=fdi_status_q;
    assign fdi_pl_inband_pres_o=rdi_pl_inband_pres_i;

    always_comb begin
        fdi_req_legal=(fdi_lp_state_req_i==ST_RESET) ||
                      (fdi_lp_state_req_i==ST_ACTIVE) || (fdi_lp_state_req_i==ST_L1) ||
                      (fdi_lp_state_req_i==ST_L2) || (fdi_lp_state_req_i==ST_LINKRESET) ||
                      (fdi_lp_state_req_i==ST_RETRAIN) || (fdi_lp_state_req_i==ST_DISABLED);
        rdi_status_legal=(rdi_pl_state_sts_i==ST_RESET) ||
                         (rdi_pl_state_sts_i==ST_ACTIVE) || (rdi_pl_state_sts_i==ST_ACTIVE_PMNAK) ||
                         (rdi_pl_state_sts_i==ST_L1) || (rdi_pl_state_sts_i==ST_L2) ||
                         (rdi_pl_state_sts_i==ST_LINKRESET) || (rdi_pl_state_sts_i==ST_LINKERROR) ||
                         (rdi_pl_state_sts_i==ST_RETRAIN) || (rdi_pl_state_sts_i==ST_DISABLED);
        tx_enable_o=(fdi_status_q==ST_ACTIVE) &&
                    (rdi_pl_state_sts_i==ST_ACTIVE) &&
                    adapter_params_done_i && !linkerror_req;
        rx_enable_o=tx_enable_o;
        state_error_o=!fdi_req_legal || !rdi_status_legal;
    end

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if(!rst_ni) begin
            rdi_req_q<=ST_RESET;
            fdi_status_q<=ST_RESET;
        end else begin
            // Propagate Physical Layer status to the Adapter LSM.
            if(rdi_pl_state_sts_i==ST_LINKERROR)
                fdi_status_q<=ST_LINKERROR;
            else if(rdi_pl_state_sts_i==ST_RESET)
                fdi_status_q<=ST_RESET;
            else if(rdi_pl_state_sts_i==ST_RETRAIN)
                fdi_status_q<=ST_RETRAIN;
            else if(rdi_pl_state_sts_i==ST_DISABLED)
                fdi_status_q<=ST_DISABLED;
            else if(rdi_pl_state_sts_i==ST_LINKRESET)
                fdi_status_q<=ST_LINKRESET;
            else if(rdi_pl_state_sts_i==ST_ACTIVE_PMNAK)
                fdi_status_q<=ST_ACTIVE_PMNAK;
            else if((fdi_lp_state_req_i==ST_ACTIVE) &&
                    (rdi_pl_state_sts_i==ST_ACTIVE) && adapter_params_done_i)
                fdi_status_q<=ST_ACTIVE;
            else if((fdi_lp_state_req_i==ST_L1) && (rdi_pl_state_sts_i==ST_L1))
                fdi_status_q<=ST_L1;
            else if((fdi_lp_state_req_i==ST_L2) && (rdi_pl_state_sts_i==ST_L2))
                fdi_status_q<=ST_L2;

            // Dedicated linkerror request has priority over encoded state.
            if(!linkerror_req) begin
                if(adapter_retrain_req_i)
                    rdi_req_q<=ST_RETRAIN;
                else if(!fdi_req_legal)
                    rdi_req_q<=ST_RESET;
                else if((fdi_lp_state_req_i==ST_L1) ||
                        (fdi_lp_state_req_i==ST_L2) ||
                        (fdi_lp_state_req_i==ST_LINKRESET) ||
                        (fdi_lp_state_req_i==ST_RETRAIN) ||
                        (fdi_lp_state_req_i==ST_DISABLED))
                    rdi_req_q<=fdi_lp_state_req_i;
                else if((fdi_lp_state_req_i==ST_ACTIVE) &&
                        (rdi_pl_state_sts_i==ST_RESET) && rdi_pl_inband_pres_i)
                    // RDI remains in NOP until inband presence and FDI Active.
                    rdi_req_q<=ST_ACTIVE;
            end
        end
    end
endmodule
