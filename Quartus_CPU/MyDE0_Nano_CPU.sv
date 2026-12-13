
//=======================================================
//  MyARM
//=======================================================

module MyDE0_Nano(

//////////// CLOCK //////////
input logic 		          		CLOCK_50,

//////////// LED //////////
output logic		     [7:0]		LED,

//////////// KEY //////////
input logic 		     [1:0]		KEY,

//////////// SW //////////
input logic 		     [3:0]		SW,

//////////// SDRAM //////////
output logic		    [12:0]		DRAM_ADDR,
output logic		     [1:0]		DRAM_BA,
output logic		          		DRAM_CAS_N,
output logic		          		DRAM_CKE,
output logic		          		DRAM_CLK,
output logic		          		DRAM_CS_N,
inout logic 		    [15:0]		DRAM_DQ,
output logic		     [1:0]		DRAM_DQM,
output logic		          		DRAM_RAS_N,
output logic		          		DRAM_WE_N,

//////////// EPCS //////////
output logic		          		EPCS_ASDO,
input logic 		          		EPCS_DATA0,
output logic		          		EPCS_DCLK,
output logic		          		EPCS_NCSO,

//////////// Accelerometer and EEPROM //////////
output logic		          		G_SENSOR_CS_N,
input logic 		          		G_SENSOR_INT,
output logic		          		I2C_SCLK,
inout logic 		          		I2C_SDAT,

//////////// ADC //////////
output logic		          		ADC_CS_N,
output logic		          		ADC_SADDR,
output logic		          		ADC_SCLK,
input logic 		          		ADC_SDAT,

//////////// 2x13 GPIO Header //////////
inout logic 		    [12:0]		GPIO_2,
input logic 		     [2:0]		GPIO_2_IN,

//////////// GPIO_0, GPIO_0 connect to GPIO Default //////////
inout logic 		    [33:0]		GPIO_0_PI,
input logic 		     [1:0]		GPIO_0_PI_IN,

//////////// GPIO_1, GPIO_1 connect to GPIO Default //////////
inout logic 		    [33:0]		GPIO_1,
input logic 		     [1:0]		GPIO_1_IN
);			 

//=======================================================
//  MyARM
//=======================================================

	logic 		 	clk, reset;
   logic [31:0] 	WriteDataM, DataAdrM;
	logic 		 	MemWriteM;
	logic [31:0] 	PCF, InstrF, ReadDataM, ReadData_dmem, ReadData_spi;
	
	logic  			cs_dmem, cs_led, cs_spi, cs_timer;
	logic [7:0] 	led_reg;
	logic [31:0]	spi_data;
	
	assign clk   = CLOCK_50;
	assign reset = GPIO_0_PI[1];
  
	// Instantiate processor and memories
	arm arm(clk, reset, PCF, InstrF, MemWriteM, DataAdrM, WriteDataM, ReadDataM);
	imem imem(PCF, InstrF);
	dmem dmem(clk, cs_dmem, MemWriteM, DataAdrM, WriteDataM, ReadData_dmem);

	// -------------------------------
	// Cycle counter
	// -------------------------------
	logic [31:0] cycle_counter;
	always_ff@(posedge clk, posedge reset)
		if (reset) cycle_counter <= 32'b0;
		else       cycle_counter <= cycle_counter + 1;

	// ------------------
	// Chip Select logic
	// ------------------
	
	// Address MAP : 0x0000 - 0x03FF : RAM (255 words of 32 bits)
   	//               0x0400 - 0x043F : SPI - 16 reg. of 32 bits
  	//               0x0500 :        : LED Reg
   	// 				 0x0600          : CORDIC accelerator
	
	/* MAPPING CORDIC
	‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
	 0x0600 : Configuration & Control : bit 25:24 = coord_system ; bit 16 = mode ; bit 0 = start (when reading) and done (when writing)
	 0x0604 : x_init
	 0x0608 : y_init
	 0x060C : z_init
	 0x610 	: PUSH (on the input fifo)
	 0x0614 : x_out
	 0x0618 : y_out
	 0x061C : z_out
	 0x620 	: cycle_counter
	 0x624 	: POP (the output fifo)
	 0x628	: FIFO status (bit 0 : output fifo empty)
	________________________________________________________ */


	assign cs_dmem   = ~DataAdrM[11] & ~DataAdrM[10];											// 0x-0-- to 0x-3--
	assign cs_spi    = ~DataAdrM[11] &  DataAdrM[10] & ~DataAdrM[9] & ~DataAdrM[8];	// 0x-4--
	assign cs_led    = ~DataAdrM[11] &  DataAdrM[10] & ~DataAdrM[9] &  DataAdrM[8];	// 0x-5--
	assign cs_timer = ~DataAdrM[11] &  DataAdrM[10] &  DataAdrM[9] & ~DataAdrM[8]; // 0x-6--
	
	// Read Data (from external source (DMEM, SPI, CORDIC) to ARM processor)
	always_comb
		if      (cs_dmem)  ReadDataM = ReadData_dmem;
		else if (cs_spi)   ReadDataM = spi_data;
		else if (cs_led)   ReadDataM = {24'h000000, led_reg};
		else if (cs_timer) ReadDataM = cycle_counter;
		else               ReadDataM = 32'b0;
	
	// LED logic	
	assign LED = led_reg;	
	always_ff @(posedge clk)
    	if (MemWriteM & cs_led) led_reg <= WriteDataM[7:0];

	// Testbench
	assign GPIO_1[33]    = MemWriteM;
	assign GPIO_1[15:0]  = WriteDataM[15:0];
	assign GPIO_1[31:16] = ReadDataM[15:0];
	assign GPIO_2[12:0]  = DataAdrM[12:0];

//=======================================================
//  SPI
//=======================================================

	logic 			spi_clk, spi_cs, spi_mosi, spi_miso;

	spi_slave spi_slave_instance(
		.SPI_CLK    (spi_clk),
		.SPI_CS     (spi_cs),
		.SPI_MOSI   (spi_mosi),
		.SPI_MISO   (spi_miso),
		.Data_WE    (MemWriteM & cs_spi),
		.Data_Addr  (DataAdrM),
		.Data_Write (WriteDataM),
		.Data_Read  (spi_data),
		.Clk        (clk)
	);
	
	assign spi_clk  		= GPIO_0_PI[11];	// SCLK = pin 16 = GPIO_11
	assign spi_cs   		= GPIO_0_PI[9];	// CE0  = pin 14 = GPIO_9
	assign spi_mosi     	= GPIO_0_PI[15];	// MOSI = pin 20 = GPIO_15
	
	assign GPIO_0_PI[13] = spi_cs ? 1'bz : spi_miso;  // MISO = pin 18 = GPIO_13
	
endmodule

//=======================================================
//  Memory
//=======================================================	

module dmem(input logic clk, we, cs,
				input logic [31:0] a, wd,
            output logic [31:0] rd);
				
logic [31:0] RAM[255:0];

// Fill the RAM with angle values :
initial begin
    RAM[0]  = 32'h00C90FDB; // arctan(2^-0)
    RAM[1]  = 32'h0076B19C; // arctan(2^-1)
    RAM[2]  = 32'h003EB6EC; // arctan(2^-2)
    RAM[3]  = 32'h001FD5BB; // arctan(2^-3)
    RAM[4]  = 32'h000FFAAE; // arctan(2^-4)
    RAM[5]  = 32'h0007FF55; // arctan(2^-5)
    RAM[6]  = 32'h0003FFEB; // arctan(2^-6)
    RAM[7]  = 32'h0001FFFD; // arctan(2^-7)
    RAM[8]  = 32'h00010000; // 2^-8
    RAM[9]  = 32'h00008000; // 2^-9
    RAM[10] = 32'h00004000; // 2^-10
    RAM[11] = 32'h00002000; // 2^-11
    RAM[12] = 32'h00001000; // 2^-12
    RAM[13] = 32'h00000800; // 2^-13
    RAM[14] = 32'h00000400; // 2^-14
    RAM[15] = 32'h00000200; // 2^-15
    RAM[16] = 32'h00000100; // 2^-16
    RAM[17] = 32'h00000080; // 2^-17
    RAM[18] = 32'h00000040; // 2^-18
    RAM[19] = 32'h00000020; // 2^-19
    RAM[20] = 32'h00000010; // 2^-20
    RAM[21] = 32'h00000008; // 2^-21
    RAM[22] = 32'h00000004; // 2^-22
    RAM[23] = 32'h00000002; // 2^-23
    RAM[24] = 32'h00000001; // 2^-24
    RAM[25] = 32'h00000000; // 2^-25 and so on = 0 in Q7.24
    RAM[26] = 32'h00000000;
    RAM[27] = 32'h00000000;
    RAM[28] = 32'h00000000;
    RAM[29] = 32'h00000000;
    RAM[30] = 32'h00000000;
    RAM[31] = 32'h00000000;
end

assign rd = RAM[a[31:2]]; // word aligned

always_ff @(posedge clk)
    if (cs & we) RAM[a[31:2]] <= wd;
endmodule

module imem(input  logic [31:0] a,
            output logic [31:0] rd);
				
  logic [31:0] RAM[255:0];
  
initial $readmemh("CORDIC_CPU.hex",RAM);
assign rd = RAM[a[31:2]]; // word aligned

endmodule

