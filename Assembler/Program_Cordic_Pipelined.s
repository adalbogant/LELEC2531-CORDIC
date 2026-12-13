/************* CODE SECTION *************/
@Name Here
.text   @ the following is executable assembly

@ Ensure code section is 4-byte aligned:
.balign 4

@ main is the entry point and must be global
.global main

B main          @ begin at main
.balign 128

/************* MAIN SECTION *************/

main:
    @ R0 = base address 0
    SUB R0, R15, R15

    @ Visual confirmation: LED 0 on
    STR R0, [R0, #0x500]
    ADD R1, R0, #1
    STR R1, [R0, #0x500]

    @ R5 = SPI input pointer (first operation at 0x400) -> Weird to avoid rotations
    ADD R5, R0, #0x80       @ 0x80 
    ADD R5, R5, R5          @ 0x100
    ADD R5, R5, R5          @ 0x200
    ADD R5, R5, R5          @ 0x400

    @ R6 = number of operations to send
    ADD R6, R0, #4

    @ R7 = PUSH command
    ADD R7, R0, #1

send_operations:
    @ Read one operation from SPI MOSI registers
    LDR R1, [R5, #0]       @ Configuration
    LDR R2, [R5, #4]       @ x_init
    LDR R3, [R5, #8]       @ y_init
    LDR R4, [R5, #12]      @ z_init

    @ Write configuration and inputs to CORDIC staging registers (cordic_x_init...)
    STR R1, [R0, #0x600]   @ Configuration
    STR R2, [R0, #0x604]   @ x_init
    STR R3, [R0, #0x608]   @ y_init
    STR R4, [R0, #0x60C]   @ z_init

    @ Push this operation into the input FIFO
    STR R7, [R0, #0x610]

    @ Advance to the next group of 4 SPI words
    ADD R5, R5, #16

    @ Read one operation from SPI MOSI registers
    LDR R1, [R5, #0]       @ Configuration
    LDR R2, [R5, #4]       @ x_init
    LDR R3, [R5, #8]       @ y_init
    LDR R4, [R5, #12]      @ z_init

    @ Write configuration and inputs to CORDIC staging registers (cordic_x_init...)
    STR R1, [R0, #0x600]   @ Configuration
    STR R2, [R0, #0x604]   @ x_init
    STR R3, [R0, #0x608]   @ y_init
    STR R4, [R0, #0x60C]   @ z_init

    @ Push this operation into the input FIFO
    STR R7, [R0, #0x610]
    
    @ Advance to the next group of 4 SPI words
    ADD R5, R5, #16

    @ Read one operation from SPI MOSI registers
    LDR R1, [R5, #0]       @ Configuration
    LDR R2, [R5, #4]       @ x_init
    LDR R3, [R5, #8]       @ y_init
    LDR R4, [R5, #12]      @ z_init

    @ Write configuration and inputs to CORDIC staging registers (cordic_x_init...)
    STR R1, [R0, #0x600]   @ Configuration
    STR R2, [R0, #0x604]   @ x_init
    STR R3, [R0, #0x608]   @ y_init
    STR R4, [R0, #0x60C]   @ z_init

    @ Push this operation into the input FIFO
    STR R7, [R0, #0x610]
    
    @ Advance to the next group of 4 SPI words
    ADD R5, R5, #16

    @ Read one operation from SPI MOSI registers
    LDR R1, [R5, #0]       @ Configuration
    LDR R2, [R5, #4]       @ x_init
    LDR R3, [R5, #8]       @ y_init
    LDR R4, [R5, #12]      @ z_init

    @ Write configuration and inputs to CORDIC staging registers (cordic_x_init...)
    STR R1, [R0, #0x600]   @ Configuration
    STR R2, [R0, #0x604]   @ x_init
    STR R3, [R0, #0x608]   @ y_init
    STR R4, [R0, #0x60C]   @ z_init

    @ Push this operation into the input FIFO
    STR R7, [R0, #0x610]


    @ All four operations have been submitted.
    @ Now retrieve the four results.

    @ R5 = SPI MISO output pointer
    ADD R5, R0, #0x80       @ 0x80
    ADD R5, R5, R5          @ 0x100
    ADD R5, R5, R5          @ 0x200
    ADD R5, R5, R5          @ 0x400

    @ R6 = number of results to retrieve
    ADD R6, R0, #4

wait_result:
    @ Check whether output FIFO is empty
    LDR R1, [R0, #0x628]
    ANDS R1, R1, #1
    BNE wait_result        @ If empty, wait


    @ Read the current FIFO head
    LDR R2, [R0, #0x614]   @ result_x
    LDR R3, [R0, #0x618]   @ result_y
    LDR R4, [R0, #0x61C]   @ result_z
    LDR R8, [R0, #0x620]   @ cycle_counter

    @ Write the result to the SPI MISO registers
    STR R2, [R5, #0]       @ result_x
    STR R3, [R5, #4]       @ result_y
    STR R4, [R5, #8]       @ result_z
    STR R8, [R5, #12]      @ cycle_counter

    @ Remove this result from the output FIFO
    ADD R9, R0, #1
    STR R9, [R0, #0x624]   @ POP

    @ Advance to the next group of 4 output registers
    ADD R5, R5, #16

    @ Decrement result counter
    SUBS R6, R6, #1
    BNE wait_result


    @ All four results have been transferred to SPI MISO.
    @ Visual confirmation: all LEDs on
    ADD R1, R0, #0xFF
    STR R1, [R0, #0x500]

end:
    B end

.end