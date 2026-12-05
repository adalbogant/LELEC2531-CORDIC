
`timescale 1ns/1ps

module cordic_pipelined_top_tb;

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
    cordic_pipelined_top #(.NB_ITER(NB_ITER)) dut (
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

        // ----------------------------------------
        // 1. CIRCULAR ROTATION : cosine and sine
        // ----------------------------------------

        $display("\n---- CIRCULAR ROTATION ----");

        // cos(30) = 0.866025 ; sin(30) = 0.5
        test("cos/sin 30 degrees",
             0, 0, PI*30.0/180.0,
             ROTATION, CIRCULAR,
             0.866025, 0.5, 0,
             TEST_X | TEST_Y, TOL);

        // cos(150) = -0.866025 ; sin(150) = 0.5
        // Tests preprocessing and post-processing for z > pi/2
        test("cos/sin 150 degrees",
             0, 0, PI*150.0/180.0,
             ROTATION, CIRCULAR,
             -0.866025, 0.5, 0,
             TEST_X | TEST_Y, TOL);

        // cos(-150) = -0.866025 ; sin(-150) = -0.5
        // Tests preprocessing and post-processing for z < -pi/2
        test("cos/sin -150 degrees",
             0, 0, -PI*150.0/180.0,
             ROTATION, CIRCULAR,
             -0.866025, -0.5, 0,
             TEST_X | TEST_Y, TOL);

        // cos(0) = 1 ; sin(0) = 0
        test("cos/sin 0 degrees",
             0, 0, 0,
             ROTATION, CIRCULAR,
             1, 0, 0,
             TEST_X | TEST_Y, TOL);


        // --------------------------------------------
        // 2. CIRCULAR VECTORING : arctangent
        // --------------------------------------------

        $display("\n----- CIRCULAR VECTORING -----");

        // atan(1/1) = 45 degrees
        test("atan(1)",
             1, 1, 0,
             VECTORING, CIRCULAR,
             0, 0, PI/4.0,
             TEST_Z, TOL);

        // atan(2/1) = 63.434948 degrees
        test("atan(2)",
             1, 2, 0,
             VECTORING, CIRCULAR,
             0, 0, 1.107148718,
             TEST_Z, TOL);

        // atan(-1/1) = -45 degrees
        test("atan(-1)",
             1, -1, 0,
             VECTORING, CIRCULAR,
             0, 0, -PI/4.0,
             TEST_Z, TOL);

        // atan(1/-1) = -45 degrees
        test("atan(1/-1)",
            -1, 1, 0,
            VECTORING, CIRCULAR,
            0, 0, -PI/4.0,
            TEST_Z, TOL);


        // --------------------------------------------
        // 3. LINEAR ROTATION : multiplication
        // --------------------------------------------

        $display("\n----- LINEAR ROTATION -----");

        // 0.5 * 0.5 = 0.25
        test("0.5 * 0.5",
             0.5, 0, 0.5,
             ROTATION, LINEAR,
             0, 0.25, 0,
             TEST_Y, TOL);

        // 0 * 1 = 0
        test("0 * 1",
             0, 0, 1,
             ROTATION, LINEAR,
             0, 0, 0,
             TEST_Y, TOL);

        // -1 * 0.5 = -0.5
        test("-1 * 0.5",
             -1, 0, 0.5,
             ROTATION, LINEAR,
             0, -0.5, 0,
             TEST_Y, TOL);

        // -0.6 * -0.7 = 0.42
        test("-0.6 * -0.7",
             -0.6, 0, -0.7,
             ROTATION, LINEAR,
             0, 0.42, 0,
             TEST_Y, TOL);

        // 12 * 0.75 = 9
        // Tests a larger input value
        test("12 * 0.75",
             12, 0, 0.75,
             ROTATION, LINEAR,
             0, 9, 0,
             TEST_Y, TOL);


        // --------------------------------------------
        // 4. LINEAR VECTORING : division
        // --------------------------------------------

        $display("\n----- LINEAR VECTORING -----");

        // 0.5 / 1.5 = 0.333333
        test("0.5 / 1.5",
             1.5, 0.5, 0,
             VECTORING, LINEAR,
             0, 0, 0.333333,
             TEST_Z, TOL);

        // -0.5 / -0.25 = 2
        // At the convergence boundary
        test("-0.5 / -0.25",
             -0.25, -0.5, 0,
             VECTORING, LINEAR,
             0, 0, 2,
             TEST_Z, TOL);

        // 0.3 / -1 = -0.3
        test("0.3 / -1",
             -1, 0.3, 0,
             VECTORING, LINEAR,
             0, 0, -0.3,
             TEST_Z, TOL);


        // --------------------------------------------
        // 5. HYPERBOLIC ROTATION : cosh and sinh
        // --------------------------------------------

        $display("\n----- HYPERBOLIC ROTATION -----");

        // cosh(0) = 1 ; sinh(0) = 0
        test("cosh/sinh 0",
             0, 0, 0,
             ROTATION, HYPERBOLIC,
             1, 0, 0,
             TEST_X | TEST_Y, TOL_HYPERBOLIC);

        // cosh(0.5) = 1.127626 ; sinh(0.5) = 0.521095
        test("cosh/sinh 0.5",
             0, 0, 0.5,
             ROTATION, HYPERBOLIC,
             1.127626, 0.521095, 0,
             TEST_X | TEST_Y, TOL_HYPERBOLIC);

        // cosh(-0.5) = 1.127626 ; sinh(-0.5) = -0.521095
        test("cosh/sinh -0.5",
             0, 0, -0.5,
             ROTATION, HYPERBOLIC,
             1.127626, -0.521095, 0,
             TEST_X | TEST_Y, TOL_HYPERBOLIC);


        // --------------------------------------------
        // 6. HYPERBOLIC VECTORING : arctanh
        // --------------------------------------------

        $display("\n----- HYPERBOLIC VECTORING -----");

        // atanh(-0.21 / 0.5) = -0.447692
        test("atanh(-0.42)",
             0.5, -0.21, 0,
             VECTORING, HYPERBOLIC,
             0, 0, -0.447692,
             TEST_Z, TOL_HYPERBOLIC);

        // atanh(0 / 0.5) = 0
        test("atanh(0)",
             0.5, 0, 0,
             VECTORING, HYPERBOLIC,
             0, 0, 0,
             TEST_Z, TOL_HYPERBOLIC);

        // atanh(-0.6) = -0.693147
        test("atanh(-0.6)",
             -1, 0.6, 0,
             VECTORING, HYPERBOLIC,
             0, 0, -0.693147,
             TEST_Z, TOL_HYPERBOLIC);

        // atanh(0.7) = 0.867301
        test("atanh(0.7)",
             1, 0.7, 0,
             VECTORING, HYPERBOLIC,
             0, 0, 0.867301,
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
