transcript on
if {[file exists rtl_work]} {
	vdel -lib rtl_work -all
}
vlib rtl_work
vmap work rtl_work

vlog -sv -work work +incdir+C:/Users/rence/lelec2531/project_cordic/CORDIC {C:/Users/rence/lelec2531/project_cordic/CORDIC/cordic_adder.sv}
vlog -sv -work work +incdir+C:/Users/rence/lelec2531/project_cordic/CORDIC {C:/Users/rence/lelec2531/project_cordic/CORDIC/sign_computer.sv}
vlog -sv -work work +incdir+C:/Users/rence/lelec2531/project_cordic/CORDIC {C:/Users/rence/lelec2531/project_cordic/CORDIC/shifter.sv}
vlog -sv -work work +incdir+C:/Users/rence/lelec2531/project_cordic/CORDIC {C:/Users/rence/lelec2531/project_cordic/CORDIC/mux_2to1.sv}
vlog -sv -work work +incdir+C:/Users/rence/lelec2531/project_cordic/CORDIC {C:/Users/rence/lelec2531/project_cordic/CORDIC/FSM_control_unit.sv}
vlog -sv -work work +incdir+C:/Users/rence/lelec2531/project_cordic/CORDIC {C:/Users/rence/lelec2531/project_cordic/CORDIC/cordic.sv}
vlog -sv -work work +incdir+C:/Users/rence/lelec2531/project_cordic/CORDIC {C:/Users/rence/lelec2531/project_cordic/CORDIC/angle_lut.sv}
vlog -sv -work work +incdir+C:/Users/rence/lelec2531/project_cordic/Quartus-Pipelined {C:/Users/rence/lelec2531/project_cordic/Quartus-Pipelined/MyARM_Pipelined.sv}
vlog -sv -work work +incdir+C:/Users/rence/lelec2531/project_cordic/Quartus-Pipelined {C:/Users/rence/lelec2531/project_cordic/Quartus-Pipelined/MySPI.sv}
vlog -sv -work work +incdir+C:/Users/rence/lelec2531/project_cordic/Quartus-Pipelined {C:/Users/rence/lelec2531/project_cordic/Quartus-Pipelined/MyDE0_Nano.sv}

vlog -sv -work work +incdir+C:/Users/rence/lelec2531/project_cordic/Quartus-Pipelined {C:/Users/rence/lelec2531/project_cordic/Quartus-Pipelined/MyTestbench.sv}

vsim -t 1ps -L altera_ver -L lpm_ver -L sgate_ver -L altera_mf_ver -L altera_lnsim_ver -L cycloneive_ver -L rtl_work -L work -voptargs="+acc"  MyTestbench

add wave *
view structure
view signals
run -all
