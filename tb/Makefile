# Choose simulator (questa/dsim/iverilog)
SIM 							?= questa

# Default testbench file
TB_FILE      			?= z_core_control_u_tb.sv

# Self-contained testbenches. z_core_counter_tb, z_core_memstress_tb, the DOOM
# replay and z_core_riscof_tb need a program image, so they are not listed.
CACHE_TBS := axi_burst_tb.sv z_core_instr_cache_tb.sv z_core_data_cache_tb.sv \
             z_core_iprefetch_tb.sv z_core_geometry_tb.sv z_core_mshr_tb.sv \
             z_core_write_buffer_tb.sv z_core_write_buffer_scoreboard_tb.sv \
             z_core_wb_arbitration_tb.sv z_core_wb_fetch_order_tb.sv \
             z_core_wb_forward_tb.sv z_core_wb_nonblocking_tb.sv \
             z_core_wb_store_order_tb.sv z_core_control_u_tb.sv
RVC_TBS   := z_core_decompressor_tb.sv z_core_fetch_buffer_tb.sv \
             z_core_compressed_tb.sv z_core_branch_pred_tb.sv z_core_ras_tb.sv \
             z_core_control_u_tb.sv z_core_trap_tb.sv \
             z_core_instr_cache_tb.sv z_core_write_buffer_tb.sv
TB_FILES_ALL := $(sort $(CACHE_TBS) $(RVC_TBS) axil_gpio_tb.v axil_timer_tb.sv \
                tb_mult_unit.v z_core_alu_ctrl_tb.v z_core_alu_tb.v \
                z_core_decoder_tb.v z_core_div_unit_tb.v z_core_reg_file_tb.v)

# Goals
.PHONY: help compile run all regression-rvc regression-cache clean-all clean-questa clean-dsim clean-iverilog clean-waves clean-logs lint
.DEFAULT_GOAL 		:= help

###############################################################################
# Variables: Verilog
###############################################################################

# DFLAGS       			:= +define+USE_TREE_MULTIPLIER

# RTL source files for iverilog (needs to be expanded immediately)
RTL_FILES 				:= $(addprefix ../rtl/, $(shell cat ../rtl/flist.vc))

TB_TOP            := $(basename $(TB_FILE))
TB_TOP_OPT	   		:= $(TB_TOP)_opt

COMPILE_LOG_DIR 	:= logs/compile.$(SIM)/$(TB_TOP)
RUN_LOG_DIR     	:= logs/tests.$(SIM)/$(TB_TOP)

################################################################################
# Default target: help
################################################################################
help:
	@echo
	@echo "Usage: make -f ../tb/Makefile target [options]"
	@echo
	@echo "targets:"
	@echo "	help              : Shows this help information"
	@echo "	compile           : Compile the testbench"
	@echo "	run               : Run simulation for a given test"
	@echo "	all               : Compile and execute all available tests"
	@echo "	regression-rvc    : Run compressed ISA and affected core/cache regressions"
	@echo "	regression-cache  : Run the cache, bus, write-buffer and MSHR regressions"
	@echo "	clean-all         : Clean all generated files (logs, waves, work dirs)"
	@echo
	@echo "Options:"
	@echo "	TB_FILE=<tb-file>	: Test-bench to run, e.g.: TB_FILE=z_core_alu_tb.v"
	@echo "					Supported tests: ${TB_FILES_ALL}"
	@echo "					Default: z_core_control_u_tb.sv"
	@echo "	SIM=<simulator>		: Choose simulator (questa, dsim or iverilog) for compiling the testbench and running the tests"
	@echo "					Default: questa"
	@echo "	debug=1			: Enable debug mode (waveform generation and GUI mode)"
	@echo

###############################################################################
# Siemens Questasim compilation & run commands
###############################################################################

ifeq ($(SIM),questa)
  ifdef debug
    DEBUG_VOPT := -debugdb +acc
    RUN_OPTS := -debugdb +acc -gui -do "source ../tb/questa/sim.tcl"
  else
    RUN_OPTS := -batch -do "$(FSDB_RUN) run -a; quit -f"
  endif

COMPILE_OPTS := -lint=full $(DFLAGS) +incdir+../tb -timescale 1ns/1ns

COMPILE_CMD := vlog \
               $(COMPILE_OPTS) \
               -F ../rtl/flist.vc \
               -l $(COMPILE_LOG_DIR)/questa_compile.log;
COMPILE_CMD += vlog \
               $(COMPILE_OPTS) \
               ../tb/$(TB_FILE) \
               -l $(COMPILE_LOG_DIR)/questa_compile_tb.log;
COMPILE_CMD += vopt \
               $(DEBUG_VOPT) \
               $(TB_TOP) \
               -o $(TB_TOP_OPT) \
               -l $(COMPILE_LOG_DIR)/questa_opt.log;
RUN_CMD := vsim \
           $(RUN_OPTS) \
           $(DEBUG_VSIM) \
           $(TB_TOP_OPT) \
           -l $(RUN_LOG_DIR)/questa_sim.log;
endif

###############################################################################
# Altair DSim compilation & run commands
###############################################################################

ifeq ($(SIM),dsim)
  ifdef debug
    DEBUG_OPT := +acc
    DEBUG_RUN_OPTS := +acc -waves $(TB_TOP).vcd
  endif

COMPILE_OPTS := -timescale 1ns/1ns $(DFLAGS) +incdir+../tb -genimage image

COMPILE_CMD := dsim \
               $(DEBUG_OPT) \
               $(COMPILE_OPTS) \
               -F ../rtl/flist.vc \
               ../tb/$(TB_FILE) \
               -l $(COMPILE_LOG_DIR)/dsim_compile.log;

RUN_CMD := dsim \
           -image image \
           $(DEBUG_OPT) \
           $(DEBUG_RUN_OPTS) \
           -l $(RUN_LOG_DIR)/dsim_sim.log;
endif

###############################################################################
# Icarus Verilog compilation & run commands
###############################################################################

ifeq ($(SIM),iverilog)
COMPILE_CMD := iverilog \
								-g2012 \
								-I../rtl \
								-I../tb \
								-s $(TB_TOP) \
								$(subst +define+,-D,$(DFLAGS)) \
								-o $(TB_TOP).vvp \
								$(RTL_FILES) \
								../tb/$(TB_FILE) \
								> $(COMPILE_LOG_DIR)/iverilog_compile.log 2>&1;

RUN_CMD := vvp -n \
						-l $(RUN_LOG_DIR)/iverilog_sim.log \
						$(TB_TOP).vvp;
endif

###############################################################################
# Compilation rule
###############################################################################

compile:
	@echo "** Clearing previous logs **"
	@rm -rf $(COMPILE_LOG_DIR)
	@mkdir -p $(COMPILE_LOG_DIR)
	@echo
	@echo "** Compiling testbench **"
	$(COMPILE_CMD)

###############################################################################
# Run rule
###############################################################################

run: compile
	@mkdir -p $(RUN_LOG_DIR)
	@echo
	@echo "** Running $(TB_TOP) **"
	$(RUN_CMD)

###############################################################################
# Regressions. Benches are independent: with SIM=iverilog, add -j to run them
# in parallel. A bench fails on a non-zero exit or a failure marker in its log.
###############################################################################
all: $(addprefix bench-,$(TB_FILES_ALL))
regression-rvc: $(addprefix bench-,$(RVC_TBS))
regression-cache: $(addprefix bench-,$(CACHE_TBS))

bench-%:
	@mkdir -p logs/regression
	@if $(MAKE) --no-print-directory -f ../tb/Makefile run SIM=$(SIM) TB_FILE=$* > logs/regression/$*.log 2>&1 \
	    && ! grep -qE '\[FAIL\]|FATAL|\*\*\* FAIL|FAIL:' logs/regression/$*.log; \
	then echo "PASS $*"; \
	else echo "FAIL $* (see logs/regression/$*.log)"; exit 1; fi

###############################################################################
# Lint rule
###############################################################################

lint:
	slang --top z_core_top -Weverything -F ../rtl/flist.vc

###############################################################################
# Clean rule
###############################################################################

clean-all: clean-dsim clean-questa clean-iverilog

clean-questa: clean-waves clean-logs
	rm -rf ./work vsim*

clean-dsim: clean-waves clean-logs
	rm -rf dsim_work dsim.env metrics.db

clean-iverilog: clean-logs
	rm -rf *.vvp

clean-waves:
	rm -rf *.vcd

clean-logs:
	rm -rf logs
