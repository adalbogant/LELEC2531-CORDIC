module cordic_pipelined_top #(parameter NB_ITER=16) (
    input logic clk, rst, start,
    input logic signed [31:0] x_in, y_in, z_in,
    input logic mode,
    input logic [1:0] coord_syst,
    output logic [31:0] x_out, y_out, z_out,
    output logic done
);

logic signed [31:0] x_0, y_0, z_0;      // After preprocessing
logic post_proc_cfg;

logic signed [31:0] x_cordic, y_cordic, z_cordic;   // After the cordic algorithm
logic done_cordic;
logic post_proc_cordic;

cordic_preprocessing PREPROCESSING (
    x_in, y_in, z_in,
    mode,
    coord_syst,
    x_0, y_0, z_0,
    post_proc_cfg
);
cordic_pipelined #(.NB_ITER(NB_ITER)) CORDIC_ALGORITHM_PIPELINED (
    clk, rst, start,
    post_proc_cfg,
    x_0, y_0, z_0,
    mode,
    coord_syst,
    x_cordic, y_cordic, z_cordic,
    done_cordic, post_proc_cordic
);

cordic_postprocessing POSTPROCESSING (
    clk, rst,
    x_cordic, y_cordic, z_cordic,
    done_cordic, post_proc_cordic,
    x_out, y_out, z_out,
    done
);

endmodule