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
    @ Base registry for accessing adresses
	SUB R0, R15, R15 	@ R0 = 0

    @ Get data from Raspberry via SPI
	LDR R1, [R0, #0x400] @ Config (byte 3 : coord_syst, byte 2 : mode) (here add the cycle counter ?)
	LDR R2, [R0, #0x404] @ x_in
	LDR R3, [R0, #0x408] @ y_in
	LDR R4, [R0, #0x40C] @ z_in
    @ This time we don't write to CORDIC, we do everything in here

