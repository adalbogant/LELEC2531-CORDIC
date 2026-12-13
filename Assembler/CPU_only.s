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
    SUB R0, R15, R15

    @ LED 0 ON (start visual confirmation)
    STR R0, [R0, #0x500]
    ADD R1, R0, #1
    STR R1, [R0, #0x500]

    @ Get data from Raspberry via SPI
    LDR R1, [R0, #0x400] @ Config (bit 16 = mode : 0=rotation, 1=vectoring)
    LDR R2, [R0, #0x404] @ x
    LDR R3, [R0, #0x408] @ y
    LDR R4, [R0, #0x40C] @ z

    @ Initialization + get start value of cycle counter
    ADD R11, R0, #32      @ R11  = NB_ITER
    LDR R12, [R0, #0x620] @ R12 = t_start
    ADD R13, R0, #0       @ R13 = LUT pointer in the dmem
    ADD R14, R0, #0       @ R14 = iteration index

    @ Extract mode (bit 16 from R1) -> Update flag Z
    ASR R1, R1, #16
    ANDS R1, R1, #1 @ Flag Z=1 if rotation (0), Z=0 if vectoring (1)

    BNE vec_loop @ if mode == 1 -> vectoring, if not -> rotation

@ ---------- ROTATION MODE (circular) ----------
rot_loop:
    ADD R5, R2, #0     @ R5 = x (copy to shift)
    ADD R6, R3, #0     @ R6 = y (copy to shift)
    ADDS R9, R14, #0   @ R9 = k ; set Z=1 if k == 0
    BEQ rot_shift_done @ If k == 0, done
rot_shift_loop:
    ASR R5, R5, #1     @ R5 >>>= 1
    ASR R6, R6, #1     @ R6 >>>= 1
    SUBS R9, R9, #1
    BNE rot_shift_loop
rot_shift_done:
    LDR R7, [R13, #0]  @ R7 = arctan(2^-k) from dmem
    ADDS R4, R4, #0    @ Update flag N with the sign of z (R4)

    @ If z >= 0 (PL)
    SUBPL R2, R2, R6   @ x -= y>>>k
    ADDPL R3, R3, R5   @ y += x>>>k
    SUBPL R4, R4, R7   @ z -= sigma_k

    @ If z < 0 (MI)
    ADDMI R2, R2, R6   @ x += y>>>k
    SUBMI R3, R3, R5   @ y -= x>>>k
    ADDMI R4, R4, R7   @ z += sigma_k

    ADD R13, R13, #4   @ Next item in LUT (+4 bytes)
    ADD R14, R14, #1   @ k++
    SUBS R11, R11, #1  @ 1 less iteration remaining
    BNE rot_loop
    B done

@ ---------- VECTORING MODE (circular) ----------
vec_loop:
    ADD R5, R2, #0     @ R5 = x
    ADD R6, R3, #0     @ R6 = y
    ADDS R9, R14, #0   @ R9 = k ; set Z=1 if k == 0
    BEQ vec_shift_done @ If k == 0, done
vec_shift_loop:
    ASR R5, R5, #1     @ R5 >>>= 1
    ASR R6, R6, #1     @ R6 >>>= 1
    SUBS R9, R9, #1
    BNE vec_shift_loop
vec_shift_done:
    LDR R7, [R13, #0]  @ R7 = arctan(2^-k) from dmem
    ADDS R3, R3, #0    @ Update flag N with the sign of y (R3)

    @ If y >= 0 (PL)
    ADDPL R2, R2, R6   @ x += (y>>>k)
    SUBPL R3, R3, R5   @ y -= (x>>>k)
    ADDPL R4, R4, R7   @ z += sigma_k

    @ If y < 0 (MI)
    SUBMI R2, R2, R6   @ x -= (y>>>k)
    ADDMI R3, R3, R5   @ y += (x>>>k)
    SUBMI R4, R4, R7   @ z -= sigma_k

    ADD R13, R13, #4   @ Next item in LUT (+4 bytes)
    ADD R14, R14, #1   @ k++
    SUBS R11, R11, #1  @ 1 less iteration remaining
    BNE vec_loop

@ ---------- FIN & ENVOI VERS SPI ----------
done:
    LDR R11, [R0, #0x620]    @ R11 = t_end (cycle_counter)
    SUB R11, R11, R12        @ R11 = number of elapsed cycles

    @ Write results to SPI
    STR R2, [R0, #0x400]    @ x_out
    STR R3, [R0, #0x404]    @ y_out
    STR R4, [R0, #0x408]    @ z_out
    STR R11, [R0, #0x40C]   @ cycles_elapsed

    @ End : all LEDs ON
    ADD R1, R0, #0xFF
    STR R1, [R0, #0x500]

end:
    B end

.end