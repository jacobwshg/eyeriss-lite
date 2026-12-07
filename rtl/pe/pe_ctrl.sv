
module pe_ctrl
#(
	parameter int DWIDTH = 16,

	parameter int WEIGHT_ROW_ID_WIDTH = 4,
	parameter int WEIGHT_COL_ID_WIDTH = 4,
	parameter int WEIGHT_PKT_WIDTH = WEIGHT_ROW_ID_WIDTH + WEIGHT_COL_ID_WIDTH + DWIDTH,

	parameter int IACT_ROW_ID_WIDTH = 5,
	parameter int IACT_COL_ID_WIDTH = 5,
	parameter int IACT_PKT_WIDTH = IACT_ROW_ID_WIDTH + IACT_COL_ID_WIDTH + DWIDTH,

	parameter int PSUM_ROW_ID_WIDTH = 4,
	parameter int PSUM_COL_ID_WIDTH = 4,
	parameter int PSUM_PKT_WIDTH = PSUM_ROW_ID_WIDTH + PSUM_COL_ID_WIDTH + DWIDTH,

	// If current PE is one of top PEs, doesn't need to wait for done from PE above
	// to flush current PE psums
	parameter logic IS_TOP_PE = 1'b0,
	// If current PE is one of bottom PEs, doesn't need to pass weights to PE
	// below
	parameter logic IS_BOTTOM_PE = 1'b0

)
(
	input  logic clk,
	input  logic rst,

	/* Configured at init */
	input  logic i_cfg_valid,
	output logic o_cfg_ready,
	input  logic [ WEIGHT_ROW_ID_WIDTH-1:0 ] i_max_weight_row_id,
	input  logic [ PSUM_ROW_ID_WIDTH-1:0 ]   i_max_psum_row_id,

	/* To left PE; if is leftmost PE, to GLB */
	output logic o_weight_ready,
	/* From left PE; if is leftmost PE, from GLB */
	input  logic [ WEIGHT_PKT_WIDTH-1:0 ] i_weight_pkt,
	input  logic i_weight_valid,

	/* To GLB bus */
	output logic o_iact_ready,
	/* From GLB bus, multicast */
	input  logic [ IACT_PKT_WIDTH-1:0 ] i_iact_pkt,
	input  logic i_iact_valid,

	/* From GLB bus; asserted after all rows done */
	input  logic i_finish_valid,
	/* To GLB bus */
	output logic i_finish_ready,

	/* From GLB bus */
	input  logic i_psum_ready,
	/* To GLB bus */
	output logic [ PSUM_WIDTH-1:0 ] o_psum_pkt,
	output logic o_psum_valid,

	/* To/from weight spad */
	output logic o_spad_weight_rd_en,
	output logic [ WEIGHT_COL_ID_WIDTH-1:0 ] o_spad_weight_rd_addr,
	input  logic [ WEIGHT_COL_ID_WIDTH-1:0 ] i_spad_weight_col_id,
	input  logic [ DWIDTH-1:0 ] i_spad_weight,
	input  logic i_spad_weight_valid,

	/* To/from iact spad */
	output logic o_spad_iact_rd_en,
	output logic [ IACT_COL_ID_WIDTH-1:0 ] o_spad_iact_rd_addr,
	input  logic [ IACT_COL_ID_WIDTH-1:0 ] i_spad_iact_col_id,
	input  logic [ DWIDTH-1:0 ] i_spad_iact,
	input  logic i_spad_iact_valid

	/* To/from core */
	output logic o_core_valid,
	input  logic [ PSUM_COL_ID_WIDTH-1:0 ] o_core_psum_col_id,
	output logic [ DWIDTH-1:0 ] o_core_iact,
	output logic [ DWIDTH-1:0 ] o_core_weight,
	output logic o_core_psum_acc_begin,
	output logic o_core_wnd_begin,
	output logic o_core_wnd_end

);

	typedef enum logic [ 4:0 ]
	{
		S_INIT, S_FINISH_CFG, S_FILL, S_COMPUTE, S_FLUSH
	} fsm_state_t;

	fsm_state_t fsm_state_r, fsm_state_next;

	logic cfg_ready;
	logic [ WEIGHT_ROW_ID_WIDTH-1:0 ] max_weight_row_id_r;
	logic [ IACT_ROW_ID_WIDTH-1:0 ]   max_iact_row_id_r;
	logic [ PSUM_ROW_ID_WIDTH-1:0 ]   max_psum_row_id_r;

	logic [ WEIGHT_ROW_ID_WIDTH-1:0 ] weight_row_id_r;
	logic [ IACT_ROW_ID_WIDTH-1:0 ]   iact_row_id_r;
	logic [ PSUM_ROW_ID_WIDTH-1:0 ]   psum_row_id_r;

	assign cfg_ready = ( fsm_state_r == S_INIT );
	assign o_cfg_ready = cfg_ready;

	always_ff @ ( posedge clk )
	begin: proc_fsm_reg
		if ( rst )
		begin
			fsm_state_r <= S_INIT;
		end
		else
		begin
			fsm_state_r <= fsm_state_next;
		end
	end: proc_fsm_reg

	always_comb
	begin: proc_fsm_comb
		fsm_state_next = fsm_state_r;
		case ( fsm_state_r )
			S_INIT:
			begin
				if ( i_cfg_valid );
				begin
					fsm_state_next = S_FINISH_CFG;
				end
			end

			S_FINISH_CFG:
			begin
				fsm_state_next = S_FILL;
			end
			
			default:
			begin
				fsm_state_next = S_INIT;
			end
		endcase
	end

	always_ff @ ( posedge clk )
	begin: proc_cfg
		case ( fsm_state_r )
			S_INIT:
			begin
				if ( i_cfg_valid )
				begin
					max_weight_row_id_r <= i_max_weight_row_id;
					max_psum_row_id_r <= i_max_psum_row_id;	
				end
			end
			S_FINISH_CFG:
			begin
				// Derive ifmap dim from filter and ofmap dims
				max_iact_row_id_r <=
					( IACT_ROW_ID_WIDTH )'( i_max_psum_row_id )
					- ( IACT_ROW_ID_WIDTH )'( 1'h1 )
					+ ( IACT_ROW_ID_WIDTH )'( i_max_weight_row_id );
			end
		endcase

	end: proc_cfg



endmodule: pe_ctrl

