module cordic_stage #(parameter STAGE_IDX=0, parameter NB_ITER=16) (
    input logic clk, rst, valid_in,
    input logic post_proc_in,
    input logic signed [31:0] x_in, y_in, z_in,     // Outputs of the output registers of the previous stage (or input reg)
    input logic mode_in,   // Output of the output registers of the previous stage (or input reg)
    input logic [1:0] coord_syst_in,   // Output of the output registers of the previous stage (or input reg)
    output logic signed [31:0] x_out, y_out, z_out,
    output logic mode_out,
    output logic [1:0] coord_syst_out,
    output logic valid_out, post_proc_out
);
// Inspired by Qi, Zhenyu & Cabe, Adam & Jones, Robert & Stan, Mircea. (2010). CORDIC implementation with parameterizable ASIC/SoC flow. Conference Proceedings - IEEE SOUTHEASTCON. 13 - 16. 10.1109/SECON.2010.5453930.
logic signed [31:0] shifted_x, shifted_y;
logic sign_x, sign_y, sign_z;
logic signed [31:0] second_input_adder_x;
logic [31:0] result_angle_LUT;
logic signed [31:0] x_k, y_k, z_k;      // Adders' outputs (before going into the registers)

logic signed [31:0] x_reg, y_reg, z_reg;
logic mode_reg;
logic [1:0] coord_syst_reg;
logic valid_reg;
logic post_proc_reg;

logic [4:0] iter_idx;
always_comb begin
    iter_idx = STAGE_IDX;

    if (coord_syst_in == 2'b11) begin
        if (STAGE_IDX < 4) iter_idx = STAGE_IDX + 1;
        else if (STAGE_IDX >= 14) iter_idx = STAGE_IDX - 1;
    end
end

angle_lut PIPELINED_ANGLE_LUT(
    .iter_idx(iter_idx),
    .coord_syst(coord_syst_in),
    .result(result_angle_LUT)
);

mux_2to1 PIPELINED_MUX_ADDER_X(
    .select0(32'sd0),
    .select1(shifted_y),
    .select(coord_syst_in[0]),
    .result(second_input_adder_x)
);

shifter PIPELINED_SHIFT_Y(.in(y_in), .shift_amt(iter_idx), .result(shifted_y));
shifter PIPELINED_SHIFT_X(.in(x_in), .shift_amt(iter_idx), .result(shifted_x));

sign_computer PIPELINED_SIGN_COMP(
    .y(y_in), .z(z_in), .mode(mode_in), 
    .coord_syst(coord_syst_in),
    .sign_x(sign_x), .sign_y(sign_y), .sign_z(sign_z)
);

cordic_adder PIPELINED_ADDER_X(
    .a(x_in),
    .b(second_input_adder_x),
    .sign(sign_x),
    .result(x_k)
);
cordic_adder PIPELINED_ADDER_Y(
    .a(y_in),
    .b(shifted_x),
    .sign(sign_y),
    .result(y_k)
);
cordic_adder PIPELINED_ADDER_Z(
    .a(z_in),
    .b(result_angle_LUT),
    .sign(sign_z),
    .result(z_k)
);

always_ff@(posedge clk, posedge rst)
    if (rst) begin
        coord_syst_reg <= 2'b00;
        mode_reg <= 1'b0;
        post_proc_reg <= 1'b0;
        x_reg <= 32'sd0;
        y_reg <= 32'sd0;
        z_reg <= 32'sd0;
        valid_reg <= 0;
    end
    else begin
        valid_reg <= valid_in;
        if (valid_in) begin
            if ((coord_syst_in != 2'b11) && (STAGE_IDX >= NB_ITER)) begin
                coord_syst_reg <= coord_syst_in;
                mode_reg <= mode_in;
                post_proc_reg <= post_proc_in;
                x_reg <= x_in;
                y_reg <= y_in;
                z_reg <= z_in;
            end else begin  
                coord_syst_reg <= coord_syst_in;
                mode_reg <= mode_in;
                post_proc_reg <= post_proc_in;
                x_reg <= x_k;
                y_reg <= y_k;
                z_reg <= z_k;
            end
        end
    end

assign x_out = x_reg;
assign y_out = y_reg;
assign z_out = z_reg;
assign mode_out = mode_reg;
assign coord_syst_out = coord_syst_reg;
assign valid_out = valid_reg;
assign post_proc_out = post_proc_reg;

endmodule