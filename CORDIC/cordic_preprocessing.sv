module cordic_preprocessing (
    input logic signed [31:0]   x_input, y_input, z_input,
    input logic                 mode,
    input logic [1:0]           coord_syst,
    output logic signed [31:0]  x_0, y_0, z_0,
    output logic                post_proc_cfg
)
// post_proc_cfg is 1 when the output is -cos(z) (so it has to be taken into account) ; maybe some correction flags will be added in that signal
// TODO : maybe correction when negating inputs?
// Constants in Q7.24 fixed point
localparam logic signed [31:0] K_CIRCULAR = 32'b00000000100110110111010011101110;
localparam logic signed [31:0] K_HYPERBOLIC = 32'b00000001001101001000001111010001;
localparam logic signed [31:0] PI = 32'b00000011001001000011111101101011;
localparam logic signed [31:0] PI_OVER_2 = 32'b00000001100100100001111110110101;

always_comb begin
    if (mode == 0) begin // Rotation mode
        // Circular
        if (coord_syst == 2'b01) begin
            y_0 = 32'b0;        // Implicit
            x_0 = K_CIRCULAR;   // Implicit
            // z_input is considered between -pi and pi
            if (z_input > PI_OVER_2) begin
                z_0 = z_input - PI_OVER_2;
                post_proc_cfg = 1'b1;
            end else if (z_input < -PI_OVER_2) begin
                z_0 = z_input + PI_OVER_2;
                post_proc_cfg = 1'b1;
            end else begin
                z_0 = z_input
                post_proc_cfg = 1'b0;
            end
        end
        // Hyperbolic
        else if (coord_syst == 2'b11) begin
            y_0 = 32'b0;            // Implicit
            x_0 = K_HYPERBOLIC;     // Implicit
            z_0 = z_input;
            post_proc_cfg = 1'b0;
        end
        // Linear (& default)
        else begin
            y_0 = 32'b0;    // Implicit
            x_0 = x_input;
            z_0 = z_input;
            post_proc_cfg = 1'b0;
        end

    end else begin
        z_0 = 32'b0;
        x_0 = (x_input >= 0) ? x_input : -x_input
        y_0 = (x_input >= 0) ? y_input : -y_input
        post_proc_cfg = 1'b0;
    end
end

endmodule