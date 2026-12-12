transcript on
if {[file exists gate_work]} {
	vdel -lib gate_work -all
}
vlib gate_work
vmap work gate_work

vlog -vlog01compat -work work +incdir+. {MyDE0_Nano.vo}

vlog -sv -work work +incdir+C:/Users/rence/lelec2531/project_cordic/Quartus-Pipelined {C:/Users/rence/lelec2531/project_cordic/Quartus-Pipelined/MyTestbench.sv}

vsim -t 1ps +transport_int_delays +transport_path_delays -L altera_ver -L cycloneive_ver -L gate_work -L work -voptargs="+acc"  MyTestbench

add wave *
view structure
view signals
run -all
