module cordic_pipelined #(parameter NB_ITER=16) (
    input logic clk, rst, start,
    input logic post_proc_in,   // Output of the preprocessing bloc
    input logic signed [31:0] x_init, y_init, z_init,   // Idem
    input logic mode,
    input logic [1:0] coord_syst,
    output logic signed [31:0] x_out, y_out, z_out,
    output logic valid_out, post_proc_out
);

logic signed [31:0] x_init_reg, y_init_reg, z_init_reg;
logic mode_reg;
logic [1:0] coord_syst_reg;
logic post_proc_reg, valid_reg;


// Generate the NB_STAGES stages
localparam int NB_STAGES = NB_ITER + 1;                 // In hyperbolic coordinate system (11), iterations 4 and 13 are repeated and iterations begin at 1 and not 0
logic signed [31:0] x_stages [0:NB_STAGES];
logic signed [31:0] y_stages [0:NB_STAGES];
logic signed [31:0] z_stages [0:NB_STAGES];
logic post_proc_stages [0:NB_STAGES];
logic mode_stages [0:NB_STAGES];
logic [1:0] coord_syst_stages [0:NB_STAGES];
logic valid_stages [0:NB_STAGES];

genvar k;
generate
    for (k = 0; k < NB_STAGES; k = k + 1) begin : stages
        cordic_stage #(.STAGE_IDX(k), .NB_ITER(NB_ITER)) stage (
            .clk(clk), .rst(rst), .valid_in(valid_stages[k]),
            .post_proc_in(post_proc_stages[k]),
            .x_in(x_stages[k]), .y_in(y_stages[k]), .z_in(z_stages[k]),
            .mode_in(mode_stages[k]),
            .coord_syst_in(coord_syst_stages[k]),
            .x_out(x_stages[k+1]), .y_out(y_stages[k+1]), .z_out(z_stages[k+1]),
            .mode_out(mode_stages[k+1]),
            .coord_syst_out(coord_syst_stages[k+1]),
            .valid_out(valid_stages[k+1]), .post_proc_out(post_proc_stages[k+1])
        );
    end
endgenerate


always_ff@(posedge clk, posedge rst)
    if (rst) begin
        x_init_reg <= 32'sd0;
        y_init_reg <= 32'sd0;
        z_init_reg <= 32'sd0;
        mode_reg <= 1'b0;
        coord_syst_reg <= 2'b0;
        post_proc_reg <= 1'b0;
        valid_reg <= 1'b0;
    end
    else begin
        valid_reg <= start;
        if (start) begin
            x_init_reg <= x_init;
            y_init_reg <= y_init;
            z_init_reg <= z_init;
            mode_reg <= mode;
            coord_syst_reg <= coord_syst;
            post_proc_reg <= post_proc_in;
        end
    end

// Assign the first values in the arrays to the input registers 
assign x_stages[0] = x_init_reg;
assign y_stages[0] = y_init_reg;
assign z_stages[0] = z_init_reg;
assign mode_stages[0] = mode_reg;
assign coord_syst_stages[0] = coord_syst_reg;
assign post_proc_stages[0] = post_proc_reg;
assign valid_stages[0] = valid_reg;
// Connect the output to the last values in the table
assign x_out = x_stages[NB_STAGES];
assign y_out = y_stages[NB_STAGES];
assign z_out = z_stages[NB_STAGES];
assign valid_out = valid_stages[NB_STAGES];
assign post_proc_out = post_proc_stages[NB_STAGES];

endmodule