
module pe_tb
#(
	parameter int PERIOD = 10;

	parameter int PE_ID = 0,

	parameter int DWIDTH = 16,

	parameter int IFMAP_HEIGHT = 1,
	parameter int IFMAP_WIDTH  = 3,
	parameter int IACT_ROW_ID_WIDTH = $clog2( IFMAP_HEIGHT ),
	parameter int IACT_COL_ID_WIDTH = $clog2( IFMAP_WIDTH  ),
	parameter int IACT_PKT_WIDTH = IACT_ROW_ID_WIDTH + IACT_COL_ID_WIDTH + DWIDTH,

	parameter int FILTER_HEIGHT = 1,
	parameter int FILTER_WIDTH  = 2,
	parameter int WEIGHT_ROW_ID_WIDTH = $clog2( FILTER_HEIGHT ),
	parameter int WEIGHT_COL_ID_WIDTH = $clog2( FILTER_WIDTH  ),
	parameter int WEIGHT_PKT_WIDTH = WEIGHT_ROW_ID_WIDTH + WEIGHT_COL_ID_WIDTH + DWIDTH,

	parameter int OFMAP_HEIGHT = 1,
	parameter int OFMAP_WIDTH  = 2,
	parameter int PSUM_ROW_ID_WIDTH = $clog2( OFMAP_HEIGHT ),
	parameter int PSUM_COL_ID_WIDTH = $clog2( OFMAP_WIDTH  ),
	parameter int PSUM_PKT_WIDTH = PSUM_ROW_ID_WIDTH + PSUM_COL_ID_WIDTH + DWIDTH,

	parameter logic IS_TOP_PE = 1'b0,
	parameter logic IS_BOTTOM_PE = 1'b0,

	parameter int IACT_SPAD_SIZE   = ( 1 << IACT_COL_ID_WIDTH ),
	parameter int WEIGHT_SPAD_SIZE = ( 1 << WEIGHT_COL_ID_WIDTH ),
	parameter int PSUM_SPAD_SIZE   = ( 1 << PSUM_COL_ID_WIDTH )

)
();

	logic clk;
	logic rst;

	/* Configured at init */
	logic dut_cfg_ready;
	logic cfg_valid;
	logic [ IACT_COL_ID_WIDTH  -1:0 ] cfg_max_ifmap_col_id;
	logic [ WEIGHT_COL_ID_WIDTH-1:0 ] cfg_max_filter_col_id;
	logic [ PSUM_COL_ID_WIDTH  -1:0 ] cfg_max_ofmap_col_id;
	logic [ WEIGHT_ROW_ID_WIDTH-1:0 ] cfg_max_filter_row_id;

	logic dut_iact_ready;
	logic iact_valid;
	logic [ IACT_PKT_WIDTH-1:0 ] iact_pkt;

	logic dut_weight_ready;
	logic weight_valid;
	logic [ WEIGHT_PKT_WIDTH-1:0 ] weight_pkt;

	logic weight_ready;
	logic dut_weight_valid;
	logic [ WEIGHT_PKT_WIDTH-1:0 ] dut_weight_pkt;

	logic psum_ready;
	logic dut_psum_valid;
	logic [ PSUM_PKT_WIDTH-1:0 ] dut_psum_pkt;

	pe #(
		.PE_ID					( PE_ID ),
		.DWIDTH					( DWIDTH ),
		.WEIGHT_ROW_ID_WIDTH	( WEIGHT_ROW_ID_WIDTH ),
		.WEIGHT_COL_ID_WIDTH	( WEIGHT_COL_ID_WIDTH ),	
		.WEIGHT_PKT_WIDTH		( WEIGHT_PKT_WIDTH ),
		.IACT_ROW_ID_WIDTH		( IACT_ROW_ID_WIDTH ),
		.IACT_COL_ID_WIDTH		( IACT_COL_ID_WIDTH ),	
		.IACT_PKT_WIDTH			( IACT_PKT_WIDTH ),
		.PSUM_ROW_ID_WIDTH		( PSUM_ROW_ID_WIDTH ),
		.PSUM_COL_ID_WIDTH		( PSUM_COL_ID_WIDTH ),	
		.PSUM_PKT_WIDTH			( PSUM_PKT_WIDTH ),
		.IS_TOP_PE				( IS_TOP_PE ),
		.IS_BOTTOM_PE			( IS_BOTTOM_PE ),
		.IACT_SPAD_SIZE			( IACT_SPAD_SIZE ),
		.WEIGHT_SPAD_SIZE		( WEIGHT_SPAD_SIZE ),
		.PSUM_SPAD_SIZE			( PSUM_SPAD_SIZE ),
	) dut (
		.clk					( clk ),
		.rst					( rst ),

		.o_cfg_ready			( dut_cfg_ready ),
		.i_cfg_valid			( cfg_valid ),
		.i_cfg_max_ifmap_col_id	( cfg_max_ifmap_col_id ),
		.i_cfg_max_filter_col_id( cfg_max_filter_col_id ),
		.i_cfg_max_ofmap_col_id	( cfg_max_ofmap_col_id ),
		.i_cfg_max_filter_row_id( cfg_max_filter_row_id ),

		.o_iact_ready			( dut_iact_ready ),
		.i_iact_valid			( iact_valid ),
		.i_iact_pkt				( iact_pkt ),

		.o_weight_ready			( dut_weight_ready ),
		.i_weight_valid			( weight_valid ),
		.i_weight_pkt  			( weight_pkt ),

		.i_weight_ready			( weight_ready ),
		.o_weight_valid			( dut_weight_valid ),
		.o_weight_pkt			( dut_weight_pkt ),

		.i_psum_ready			( psum_ready ),
		.o_psum_valid			( dut_psum_valid ),
		.o_psum_pkt				( dut_psum_pkt )
	);

	initial
	begin
		#0;
		clk = 1'b0;
	end

	always
	begin
		#( PERIOD/2 );
		clk = ~clk;
	end

	initial
	begin
		
	end

endmodule: pe_tb

