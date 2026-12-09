// Eight-bit UCIe retry sequence allocator. Sequence zero is reserved.
module ucie_seq_counter #(
    parameter logic [7:0] INITIAL_SEQUENCE=8'h01
) (
    input logic clk_i, input logic rst_ni, input logic allocate_i,
    output logic [7:0] sequence_o
);
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if(!rst_ni)
            sequence_o<=((INITIAL_SEQUENCE==8'h00) ? 8'h01 : INITIAL_SEQUENCE);
        else if(allocate_i)
            sequence_o<=(sequence_o==8'hFF) ? 8'h01 : sequence_o+8'd1;
    end
endmodule
