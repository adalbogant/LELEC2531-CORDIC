
`timescale 1ns/1ps

module cordic_top_tb;

    parameter NB_ITER = 24;
    localparam integer MAX_CYCLES = NB_ITER + 20;

    localparam real PI = 3.14159265358979323846;
    localparam real TOL = 0.0001;
    localparam real TOL_HYPERBOLIC = 0.05;

    // Coordinate systems
    localparam logic [1:0] LINEAR     = 2'b00;
    localparam logic [1:0] CIRCULAR   = 2'b01;
    localparam logic [1:0] HYPERBOLIC = 2'b11;

    // Modes
    localparam logic ROTATION = 1'b0;
    localparam logic VECTORING = 1'b1;

    // Outputs to test
    localparam logic [2:0] TEST_X   = 3'b001;
    localparam logic [2:0] TEST_Y   = 3'b010;
    localparam logic [2:0] TEST_Z   = 3'b100;
    localparam logic [2:0] TEST_ALL = 3'b111;

    // Inputs
    logic clk, rst, start;

    logic signed [31:0] x_in, y_in, z_in;
    logic mode;
    logic [1:0] coord_syst;

    // Outputs
    logic [31:0] x_out, y_out, z_out;
    logic done;

    integer passed, failed;

    // DUT
    cordic_top #(.NB_ITER(NB_ITER)) dut (
        .clk(clk), .rst(rst), .start(start),
        .x_in(x_in), .y_in(y_in), .z_in(z_in),
        .mode(mode),
        .coord_syst(coord_syst),
        .x_out(x_out), .y_out(y_out), .z_out(z_out),
        .done(done)
    );

    // ------------------------------------------------
    // Clock generation
    // ------------------------------------------------

    initial clk = 0;
    always #5 clk = ~clk;

    // ------------------------------------------------
    // Fixed-point conversion (Q7.24)
    // ------------------------------------------------

    function logic signed [31:0] to_fixed(input real value);
        to_fixed = $rtoi(value * 16_777_216.0);
    endfunction

    function real to_real(input logic signed [31:0] value);
        to_real = $itor(value) / 16_777_216.0;
    endfunction

    function real abs_real(input real value);
        abs_real = (value < 0.0) ? -value : value;
    endfunction

    // ------------------------------------------------
    // Test task
    // ------------------------------------------------

    task automatic test(
        input string test_name,

        input real test_x,
        input real test_y,
        input real test_z,

        input logic test_mode,
        input logic [1:0] test_coord_syst,

        input real expected_x,
        input real expected_y,
        input real expected_z,

        input logic [2:0] to_test,
        input real tolerance
    );

        integer cycles;
        bit test_failed;

        real actual_x, actual_y, actual_z;

        begin

            // Wait until the previous done pulse has disappeared
            wait (done === 1'b0);

            // Configure inputs
            @(negedge clk);

            x_in = to_fixed(test_x);
            y_in = to_fixed(test_y);
            z_in = to_fixed(test_z);

            mode = test_mode;
            coord_syst = test_coord_syst;

            // Start computation
            start = 1'b1;

            @(negedge clk);
            start = 1'b0;

            // Wait for completion
            for (cycles = 0;
                 cycles < MAX_CYCLES && done !== 1'b1;
                 cycles = cycles + 1)
                @(negedge clk);

            test_failed = 0;

            if (done !== 1'b1) begin

                $display("TIMEOUT: %s", test_name);
                test_failed = 1;

            end else begin
                // Allow registered outputs to settle
                #1;

                actual_x = to_real($signed(x_out));
                actual_y = to_real($signed(y_out));
                actual_z = to_real($signed(z_out));

                // Check selected outputs

                if (to_test[0]) begin
                    if (abs_real(actual_x - expected_x) >= tolerance) begin
                        $display("FAIL X | expected=%f, got=%f",
                                 expected_x, actual_x);
                        test_failed = 1;
                    end
                end

                if (to_test[1]) begin
                    if (abs_real(actual_y - expected_y) >= tolerance) begin
                        $display("FAIL Y | expected=%f, got=%f",
                                 expected_y, actual_y);
                        test_failed = 1;
                    end
                end

                if (to_test[2]) begin
                    if (abs_real(actual_z - expected_z) >= tolerance) begin
                        $display("FAIL Z | expected=%f, got=%f",
                                 expected_z, actual_z);
                        test_failed = 1;
                    end
                end

                // Display results
                $display("----------------------------------------");
                $display("Test: %s", test_name);
                $display("Inputs : x=%f, y=%f, z=%f",
                         test_x, test_y, test_z);
                $display("Outputs: x=%f, y=%f, z=%f",
                         actual_x, actual_y, actual_z);
                $display("Cycles : %0d", cycles);

            end

            if (test_failed) begin
                failed = failed + 1;
                $display("RESULT: FAILED");
            end else begin
                passed = passed + 1;
                $display("RESULT: PASSED");
            end

            $display("----------------------------------------");

        end

    endtask

        task automatic test_other_display(
        input string test_name,

        input real test_x,
        input real test_y,
        input real test_z,

        input logic test_mode,
        input logic [1:0] test_coord_syst,

        input real expected_x,
        input real expected_y,
        input real expected_z,

        input logic [2:0] to_test,
        input real tolerance
    );

        integer cycles;
        bit test_failed;

        real actual_x, actual_y, actual_z;

        begin

            // Wait until the previous done pulse has disappeared
            wait (done === 1'b0);

            // Configure inputs
            @(negedge clk);

            x_in = to_fixed(test_x);
            y_in = to_fixed(test_y);
            z_in = to_fixed(test_z);

            mode = test_mode;
            coord_syst = test_coord_syst;

            // Start computation
            start = 1'b1;

            @(negedge clk);
            start = 1'b0;

            // Wait for completion
            for (cycles = 0;
                 cycles < MAX_CYCLES && done !== 1'b1;
                 cycles = cycles + 1)
                @(negedge clk);

            test_failed = 0;

            if (done !== 1'b1) begin

                $display("FAIL (TIMEOUT) | x=%f y=%f z=%f mode=%b coord_syst=%b",
                         test_x, test_y, test_z, test_mode, test_coord_syst);
                test_failed = 1;

            end else begin
                // Allow registered outputs to settle
                #1;

                actual_x = to_real($signed(x_out));
                actual_y = to_real($signed(y_out));
                actual_z = to_real($signed(z_out));

                // Check selected outputs
                if (to_test[0] && (abs_real(actual_x - expected_x) >= tolerance))
                    test_failed = 1;
                if (to_test[1] && (abs_real(actual_y - expected_y) >= tolerance))
                    test_failed = 1;
                if (to_test[2] && (abs_real(actual_z - expected_z) >= tolerance))
                    test_failed = 1;

                // Display results in cordic_tb format
                if (!test_failed) begin
                    $display("PASS | x=%f y=%f z=%f mode=%b coord_syst=%b| x_out=%f, y_out=%f, z_out=%f",
                             test_x, test_y, test_z, test_mode, test_coord_syst,
                             actual_x, actual_y, actual_z);
                end else begin
                    case (to_test)
                        TEST_Z:
                            $display("FAIL | x=%f y=%f z=%f mode=%b coord_syst=%b| z_out=%f (expected %f)",
                                     test_x, test_y, test_z, test_mode, test_coord_syst,
                                     actual_z, expected_z);
                        TEST_Y:
                            $display("FAIL | x=%f y=%f z=%f mode=%b coord_syst=%b| y_out=%f (expected %f)",
                                     test_x, test_y, test_z, test_mode, test_coord_syst,
                                     actual_y, expected_y);
                        TEST_X:
                            $display("FAIL | x=%f y=%f z=%f mode=%b coord_syst=%b| x_out=%f (expected %f)",
                                     test_x, test_y, test_z, test_mode, test_coord_syst,
                                     actual_x, expected_x);
                        (TEST_X | TEST_Y):
                            $display("FAIL | x=%f y=%f z=%f mode=%b coord_syst=%b| x_out=%f (expected %f), y_out=%f (expected %f)",
                                     test_x, test_y, test_z, test_mode, test_coord_syst,
                                     actual_x, expected_x, actual_y, expected_y);
                        default:
                            $display("FAIL | x=%f y=%f z=%f mode=%b coord_syst=%b| x_out=%f (expected %f), y_out=%f (expected %f), z_out=%f (expected %f)",
                                     test_x, test_y, test_z, test_mode, test_coord_syst,
                                     actual_x, expected_x, actual_y, expected_y, actual_z, expected_z);
                    endcase
                end

            end

            if (test_failed)
                failed = failed + 1;
            else
                passed = passed + 1;

        end

    endtask

    // ------------------------------------------------
    // Main test sequence
    // ------------------------------------------------

    initial begin

        // Initialization
        rst = 1'b1;
        start = 1'b0;

        x_in = 0;
        y_in = 0;
        z_in = 0;

        mode = ROTATION;
        coord_syst = LINEAR;

        passed = 0;
        failed = 0;

        // Reset
        repeat (2) @(negedge clk);
        rst = 1'b0;

        @(negedge clk);


        // -----------------------------
        // ----- CIRCULAR ROTATION -----
        // -----------------------------

        $display("\n---- CIRCULAR ROTATION ----");

        // z_in = 0° = 0.0 rad
        // cos(z_in) = 1.0
        // sin(z_in) = 0.0
        test_other_display("cos/sin 0 degrees",
             0, 0, 0.0,
             ROTATION, CIRCULAR,
             1.0, 0.0, 0,
             TEST_X | TEST_Y, TOL);

        // z_in = 5° = 0.0872664626 rad
        // cos(z_in) = 0.9961946981
        // sin(z_in) = 0.0871557427
        test_other_display("cos/sin 5 degrees",
             0, 0, 0.0872664626,
             ROTATION, CIRCULAR,
             0.9961946981, 0.0871557427, 0,
             TEST_X | TEST_Y, TOL);

        // z_in = -21° = -0.3665191429 rad
        // cos(z_in) = 0.9335804265
        // sin(z_in) = -0.3583679495
        test_other_display("cos/sin -21 degrees",
             0, 0, -0.3665191429,
             ROTATION, CIRCULAR,
             0.9335804265, -0.3583679495, 0,
             TEST_X | TEST_Y, TOL);

        // z_in = 33° = 0.5759586532 rad
        // cos(z_in) = 0.8386705679
        // sin(z_in) = 0.5446390351
        test_other_display("cos/sin 33 degrees",
             0, 0, 0.5759586532,
             ROTATION, CIRCULAR,
             0.8386705679, 0.5446390351, 0,
             TEST_X | TEST_Y, TOL);

        // z_in = 45° = 0.7853981634 rad
        // cos(z_in) = 0.7071067812
        // sin(z_in) = 0.7071067812
        test_other_display("cos/sin 45 degrees",
             0, 0, 0.7853981634,
             ROTATION, CIRCULAR,
             0.7071067812, 0.7071067812, 0,
             TEST_X | TEST_Y, TOL);

        // z_in = -67° = -1.1693705988 rad
        // cos(z_in) = 0.3907311285
        // sin(z_in) = -0.9205048534
        test_other_display("cos/sin -67 degrees",
             0, 0, -1.1693705988,
             ROTATION, CIRCULAR,
             0.3907311285, -0.9205048534, 0,
             TEST_X | TEST_Y, TOL);

        // z_in = -90° = -1.5707963268 rad
        // cos(z_in) = -0.0
        // sin(z_in) = -1.0
        test_other_display("cos/sin -90 degrees",
             0, 0, -1.5707963268,
             ROTATION, CIRCULAR,
             -0.0, -1.0, 0,
             TEST_X | TEST_Y, TOL);
          
     
        // cos(150) = -0.866025 ; sin(150) = 0.5
        // Tests preprocessing and post-processing for z > pi/2
        test_other_display("NEW | cos/sin 150 degrees",
             0, 0, PI*150.0/180.0,
             ROTATION, CIRCULAR,
             -0.866025, 0.5, 0,
             TEST_X | TEST_Y, TOL);

        // cos(-150) = -0.866025 ; sin(-150) = -0.5
        // Tests preprocessing and post-processing for z < -pi/2
        test_other_display("NEW | cos/sin -150 degrees",
             0, 0, -PI*150.0/180.0,
             ROTATION, CIRCULAR,
             -0.866025, -0.5, 0,
             TEST_X | TEST_Y, TOL);


        // ------------------------------
        // ----- CIRCULAR VECTORING -----
        // ------------------------------

        $display("\n----- CIRCULAR VECTORING -----");

        // arg = 0 = 0.0 / 0.5
        // arctan(arg) = 0.0 (rad)
        test_other_display("atan(0)",
             0.5, 0.0, 0,
             VECTORING, CIRCULAR,
             0, 0, 0.0,
             TEST_Z, TOL);

        // arg = -0.5 = -0.25 / 0.5
        // arctan(arg) = -0.463647609 (rad)
        test_other_display("atan(-0.5)",
             0.5, -0.25, 0,
             VECTORING, CIRCULAR,
             0, 0, -0.463647609,
             TEST_Z, TOL);

        // arg = 1 = 0.5 / 0.5
        // arctan(arg) = 0.7853981634 (rad)
        test_other_display("atan(1)",
             0.5, 0.5, 0,
             VECTORING, CIRCULAR,
             0, 0, 0.7853981634,
             TEST_Z, TOL);

        // arg = 1.7320508076 = 0.5 / 0.2886751346
        // arctan(arg) = 1.0471975512 (rad)
        test_other_display("atan(1.7320508076)",
             0.2886751346, 0.5, 0,
             VECTORING, CIRCULAR,
             0, 0, 1.0471975512,
             TEST_Z, TOL);

        // arg = -2.5 = 0.5 / -0.2
        // arctan(arg) = -1.1902899497 (rad)
        test_other_display("atan(-2.5)",
             -0.2, 0.5, 0,
             VECTORING, CIRCULAR,
             0, 0, -1.1902899497,
             TEST_Z, TOL);

        // arg = 3 = 0.5 / 0.1666666667
        // arctan(arg) = 1.2490457724 (rad)
        test_other_display("atan(3)",
             0.1666666667, 0.5, 0,
             VECTORING, CIRCULAR,
             0, 0, 1.2490457724,
             TEST_Z, TOL);

        // arg = -6.7 = 0.5 / -0.0746268657
        // arctan(arg) = -1.4226363061 (rad)
        test_other_display("atan(-6.7)",
             -0.0746268657, 0.5, 0,
             VECTORING, CIRCULAR,
             0, 0, -1.4226363061,
             TEST_Z, TOL);


        // ---------------------------
        // ----- LINEAR ROTATION -----
        // ---------------------------

        $display("\n----- LINEAR ROTATION -----");

        // 0.6 * 0.7 = 0.42
        test_other_display("0.6 * 0.7",
             0.6, 0, 0.7,
             ROTATION, LINEAR,
             0, 0.42, 0,
             TEST_Y, TOL);

        // 0 * 0.8 = 0.0
        test_other_display("0 * 0.8",
             0, 0, 0.8,
             ROTATION, LINEAR,
             0, 0.0, 0,
             TEST_Y, TOL);

        // 0.5 * 0.5 = 0.25
        test_other_display("0.5 * 0.5",
             0.5, 0, 0.5,
             ROTATION, LINEAR,
             0, 0.25, 0,
             TEST_Y, TOL);

        // -0.8 * 0.8 = -0.64
        test_other_display("-0.8 * 0.8",
             -0.8, 0, 0.8,
             ROTATION, LINEAR,
             0, -0.64, 0,
             TEST_Y, TOL);

        // -0.5 * -0.5 = 0.25
        test_other_display("-0.5 * -0.5",
             -0.5, 0, -0.5,
             ROTATION, LINEAR,
             0, 0.25, 0,
             TEST_Y, TOL);


        // ----------------------------
        // ----- LINEAR VECTORING -----
        // ----------------------------

        $display("\n----- LINEAR VECTORING -----");

        // 0.42 / 0.7 = 0.6
        test_other_display("0.42 / 0.7",
             0.7, 0.42, 0,
             VECTORING, LINEAR,
             0, 0, 0.6,
             TEST_Z, TOL);

        // 0.06 / -0.7 = -0.0857142857
        test_other_display("0.06 / -0.7",
             -0.7, 0.06, 0,
             VECTORING, LINEAR,
             0, 0, -0.0857142857,
             TEST_Z, TOL);

        // 0.19 / 0.1 = 1.9
        test_other_display("0.19 / 0.1",
             0.1, 0.19, 0,
             VECTORING, LINEAR,
             0, 0, 1.9,
             TEST_Z, TOL);

        // -0.1 / -0.1 = 1.0
        test_other_display("-0.1 / -0.1",
             -0.1, -0.1, 0,
             VECTORING, LINEAR,
             0, 0, 1.0,
             TEST_Z, TOL);

        // 0 / 1 = 0.0
        test_other_display("0 / 1",
             1, 0, 0,
             VECTORING, LINEAR,
             0, 0, 0.0,
             TEST_Z, TOL);


        // -------------------------------
        // ----- HYPERBOLIC ROTATION -----
        // -------------------------------

        $display("\n----- HYPERBOLIC ROTATION -----");

        // z_in = 0° = 0.0 rad
        // cosh(z_in) = 1.0
        // sinh(z_in) = 0.0
        test_other_display("cosh/sinh 0.0",
             0, 0, 0.0,
             ROTATION, HYPERBOLIC,
             1.0, 0.0, 0,
             TEST_X | TEST_Y, TOL_HYPERBOLIC);

        // z_in = 11° = 0.1919862177 rad
        // cosh(z_in) = 1.0184860303
        // sinh(z_in) = 0.1931677871
        test_other_display("cosh/sinh 0.192",
             0, 0, 0.1919862177,
             ROTATION, HYPERBOLIC,
             1.0184860303, 0.1931677871, 0,
             TEST_X | TEST_Y, TOL_HYPERBOLIC);

        // z_in = -27° = -0.471238898 rad
        // cosh(z_in) = 1.1131030424
        // sinh(z_in) = -0.4888746088
        test_other_display("cosh/sinh -0.471",
             0, 0, -0.471238898,
             ROTATION, HYPERBOLIC,
             1.1131030424, -0.4888746088, 0,
             TEST_X | TEST_Y, TOL_HYPERBOLIC);

        // z_in = 40° = 0.6981317008 rad
        // cosh(z_in) = 1.2537539341
        // sinh(z_in) = 0.7562399932
        test_other_display("cosh/sinh 0.698",
             0, 0, 0.6981317008,
             ROTATION, HYPERBOLIC,
             1.2537539341, 0.7562399932, 0,
             TEST_X | TEST_Y, TOL_HYPERBOLIC);

        // z_in = 67° = 1.1693705988 rad
        // cosh(z_in) = 1.7652638493
        // sinh(z_in) = 1.4547015012
        test_other_display("cosh/sinh 1.169",
             0, 0, 1.1693705988,
             ROTATION, HYPERBOLIC,
             1.7652638493, 1.4547015012, 0,
             TEST_X | TEST_Y, TOL_HYPERBOLIC);

        // z_in = 90° = 1.5707963268 rad
        // cosh(z_in) = 2.5091784787
        // sinh(z_in) = 2.3012989023
        test_other_display("cosh/sinh 1.571",
             0, 0, 1.5707963268,
             ROTATION, HYPERBOLIC,
             2.5091784787, 2.3012989023, 0,
             TEST_X | TEST_Y, TOL_HYPERBOLIC);


        // --------------------------------
        // ----- HYPERBOLIC VECTORING -----
        // --------------------------------

        $display("\n----- HYPERBOLIC VECTORING -----");

        // arg = 0 = 0.0 / 0.5
        // arctanh(0) = 0.0 (rad)
        test_other_display("atanh(0)",
             0.5, 0.0, 0,
             VECTORING, HYPERBOLIC,
             0, 0, 0.0,
             TEST_Z, TOL_HYPERBOLIC);

        // arg = 0.13 = 0.065 / 0.5
        // arctanh(0.13) = 0.13073985 (rad)
        test_other_display("atanh(0.13)",
             0.5, 0.065, 0,
             VECTORING, HYPERBOLIC,
             0, 0, 0.13073985,
             TEST_Z, TOL_HYPERBOLIC);

        // arg = -0.42 = -0.21 / 0.5
        // arctanh(-0.42) = -0.4476920235 (rad)
        test_other_display("atanh(-0.42)",
             0.5, -0.21, 0,
             VECTORING, HYPERBOLIC,
             0, 0, -0.4476920235,
             TEST_Z, TOL_HYPERBOLIC);

        // arg = 0.67 = 0.335 / 0.5
        // arctanh(0.67) = 0.8107431255 (rad)
        test_other_display("atanh(0.67)",
             0.5, 0.335, 0,
             VECTORING, HYPERBOLIC,
             0, 0, 0.8107431255,
             TEST_Z, TOL_HYPERBOLIC);

        // arg = -0.9 = -0.45 / 0.5
        // arctanh(-0.9) = -1.4722194896 (rad)
        test_other_display("atanh(-0.9)",
             0.5, -0.45, 0,
             VECTORING, HYPERBOLIC,
             0, 0, -1.4722194896,
             TEST_Z, TOL_HYPERBOLIC);

        // --------------------------------------------
        // FINAL SUMMARY
        // --------------------------------------------

        $display("\n----------------------------------------");
        $display("          FINAL TEST SUMMARY");
        $display("----------------------------------------");
        $display("Passed : %0d", passed);
        $display("Failed : %0d", failed);
        $display("Total  : %0d", passed + failed);
        $display("----------------------------------------");

        if (failed == 0)
            $display("ALL TESTS PASSED!");
        else
            $display("SOME TESTS FAILED!");

    end

endmodule
