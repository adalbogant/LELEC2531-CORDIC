
module sync_fifo #(
    parameter int WIDTH = 32,
    parameter int LENGTH = 8,
    parameter int ADDR_WIDTH = $clog2(LENGTH),
    parameter int COUNT_WIDTH = $clog2(LENGTH + 1)) (
        input  logic clk, reset,
        input  logic wr_en,
        input  logic [WIDTH-1:0] din,
        input  logic rd_en,
        output logic [WIDTH-1:0] dout,
        output logic full,
        output logic empty,
        output logic [COUNT_WIDTH-1:0] count
);

    logic [WIDTH-1:0] mem [0:LENGTH-1];

    logic [ADDR_WIDTH-1:0] wr_ptr;
    logic [ADDR_WIDTH-1:0] rd_ptr;

    assign full  = (count == LENGTH);
    assign empty = (count == 0);

    assign dout = mem[rd_ptr];      // Constantly output the head of the FIFO queue

    always_ff @(posedge clk) begin
        if (reset) begin
            wr_ptr <= '0;
            rd_ptr <= '0;
            count  <= '0;
        end
        else begin

            // Write new data
            if (wr_en && !full) begin
                mem[wr_ptr] <= din;
                wr_ptr <= (wr_ptr == LENGTH-1) ? '0 : wr_ptr + 1'b1;
            end

            // Modify the head if reading
            if (rd_en && !empty) begin
                rd_ptr <= (rd_ptr == LENGTH-1) ? '0 : rd_ptr + 1'b1;
            end

            // Update element count if new data has been written / old data has been read
            case ({wr_en && !full, rd_en && !empty})
                2'b10: count <= count + 1'b1;
                2'b01: count <= count - 1'b1;
                default: count <= count;
            endcase
        end
    end

endmodule
