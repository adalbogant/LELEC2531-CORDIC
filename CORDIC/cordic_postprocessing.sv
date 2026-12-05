module cordic_postprocessing (
    input logic clk, rst,
    input logic signed [31:0] x_cordic, y_cordic, z_cordic,
    input logic done, post_proc_cfg,
    output logic signed [31:0] x_post, y_post, z_post,
    output logic done_post
);
logic signed [31:0] x_correct, y_correct;

always_comb begin
    // The cosine (x) in mode circular rotation must be inverted
    x_correct = (post_proc_cfg) ? -x_cordic : x_cordic;
    y_correct = (post_proc_cfg) ? -y_cordic : y_cordic;
end 

always_ff@(posedge clk, posedge rst)
    if (rst) begin
        x_post <= 32'b0;
        y_post <= 32'b0;
        z_post <= 32'b0;
        done_post <= 1'b0;
    end else begin
        done_post <= 1'b0;      // Ensures that done = 1 only last one cycle (as done by the cordic module)
        if (done) begin
            x_post <= x_correct;
            y_post <= y_correct;
            z_post <= z_cordic;
            done_post <= 1'b1;
        end
    end

endmodule