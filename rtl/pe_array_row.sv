
module pe_array_row
#(
	parameter int ID = 1,

	parameter int ROW_PE_CNT = 4,
	parameter int LOG_ROW_PE_CNT = $clog2( ROW_PE_CNT ),

	parameter int DWIDTH = 16,

	parameter int WEIGHT_ROW_ID_WIDTH = 3,
	parameter int WEIGHT_COL_ID_WIDTH = 3,
	parameter int WEIGHT_PKT_WIDTH =
		WEIGHT_ROW_ID_WIDTH + WEIGHT_COL_ID_WIDTH + DWIDTH,

	parameter int IACT_ROW_ID_WIDTH = 5,
	parameter int IACT_COL_ID_WIDTH = 5,
	parameter int IACT_PKT_WIDTH =
		IACT_ROW_ID_WIDTH + IACT_COL_ID_WIDTH + DWIDTH,

	parameter int PSUM_ROW_ID_WIDTH = 4,
	parameter int PSUM_COL_ID_WIDTH = 4,
	parameter int PSUM_PKT_WIDTH =
		PSUM_ROW_ID_WIDTH + PSUM_COL_ID_WIDTH + DWIDTH,

	parameter int IACT_SPAD_SIZE = ( 1 << IACT_COL_ID_WIDTH ),
	parameter int WEIGHT_SPAD_SIZE = ( 1 << WEIGHT_COL_ID_WIDTH ),
	parameter int PSUM_SPAD_SIZE = ( 1 << PSUM_COL_ID_WIDTH )

)(
	input  logic clk,
	input  logic rst,

	input  logic i_psum_rd_en,

	input  logic i_cfg_valid,
	input  logic [ IACT_COL_ID_WIDTH-1:0 ]   i_cfg_max_ifmap_col_id,
	input  logic [ WEIGHT_COL_ID_WIDTH-1:0 ] i_cfg_max_filter_col_id,
	input  logic [ PSUM_COL_ID_WIDTH-1:0 ]   i_cfg_max_ofmap_col_id,
	input  logic [ WEIGHT_ROW_ID_WIDTH-1:0 ] i_cfg_max_filter_row_id,	

	input  logic i_iact_valid,
	input  logic [ IACT_PKT_WIDTH-1:0 ] i_iact_pkt,
	output logic o_iact_ready,

	input  logic i_weight_valid,
	input  logic [ WEIGHT_PKT_WIDTH-1:0 ] i_weight_pkt,
	output logic o_weight_read,

	// Req
	input  logic [ PSUM_ROW_ID_WIDTH-1:0 ] i_psum_row_id,
	input  logic [ PSUM_COL_ID_WIDTH-1:0 ] i_psum_col_id,
	// Resp
	input  logic i_psum_ready,
	output logic o_psum_valid,
	output logic [ PSUM_PKT_WIDTH-1:0] o_psum_pkt

);

	logic [ ROW_PE_CNT-1:0 ] pe_iact_ready;
	logic iact_allready;
	logic iact_valid;
	logic [ IACT_PKT_WIDTH-1:0 ] iact_pkt;

	logic psum_rd_en_r;
	logic [ PSUM_ROW_ID_WIDTH-1:0 ] psum_row_id_r;
	logic [ LOG_ROW_PE_CNT-1:0 ]    psum_local_pe_id_r;
	logic [ PSUM_COL_ID_WIDTH-1:0 ] psum_col_id_r;

	logic psum_ready;
	logic [ ROW_PE_CNT-1:0 ] pe_psum_valid;
	logic psum_valid;
	logic [ ROW_PE_CNT-1:0 ] [ PSUM_PKT_WIDTH-1:0 ] pe_psum_pkt;
	logic psum_pkt;

	logic cfg_valid_r;
	logic [ IACT_COL_ID_WIDTH-1:0 ]   cfg_max_ifmap_col_id_r;
	logic [ WEIGHT_COL_ID_WIDTH-1:0 ] cfg_max_filter_col_id_r;
	logic [ PSUM_COL_ID_WIDTH-1:0 ]   cfg_max_ofmap_col_id_r;
	logic [ WEIGHT_ROW_ID_WIDTH-1:0 ] cfg_max_filter_row_id_r;

	logic [ ROW_PE_CNT-1:0 ] pe_cfg_ready;

	logic [ ROW_PE_CNT-1:0 ] weight_skid_i_valid;
	logic [ ROW_PE_CNT-1:0 ] [ WEIGHT_PKT_WIDTH-1:0 ] weight_skid_i_data;
	logic [ ROW_PE_CNT-1:0 ] weight_skid_o_ready;
	logic [ ROW_PE_CNT-1:0 ] weight_skid_i_ready;
	logic [ ROW_PE_CNT-1:0 ] [ WEIGHT_PKT_WIDTH-1:0 ] weight_skid_o_data;
	logic [ ROW_PE_CNT-1:0 ] weight_skid_o_valid;

	logic [ ROW_PE_CNT-1:0 ] pe_rx_weight_ready;
	logic [ ROW_PE_CNT-1:0 ] pe_rx_weight_valid;
	logic [ ROW_PE_CNT-1:0 ] [ WEIGHT_PKT_WIDTH-1:0 ] pe_rx_weight_pkt;
	logic [ ROW_PE_CNT-1:0 ] pe_tx_weight_ready;
	logic [ ROW_PE_CNT-1:0 ] pe_tx_weight_valid;
	logic [ ROW_PE_CNT-1:0 ] [ WEIGHT_PKT_WIDTH-1:0 ] pe_tx_weight_pkt;

	assign iact_allready =  &pe_iact_ready;
	assign psum_valid = psum_rd_en_r ? pe_psum_valid[ psum_local_pe_id_r ] : 1'b0;
	assign psum_pkt   = pe_psum_pkt[ psum_local_pe_id_r ];

	always_ff @ ( posedge clk )
	begin: proc_cfg_reg
		if ( rst )
		begin
			cfg_valid_r <= 1'b0;
		end
		else
		begin
			cfg_valid_r <= i_cfg_valid;
		end

		if ( i_cfg_valid )
		begin
			cfg_max_ifmap_col_id_r  <= i_cfg_max_ifmap_col_id;
			cfg_max_filter_col_id_r <= i_cfg_max_filter_col_id;
			cfg_max_ofmap_col_id_r  <= i_cfg_max_ofmap_col_id;
			cfg_max_filter_row_id_r <= i_cfg_max_filter_row_id;
		end
	end: proc_cfg_reg

	always_ff @ ( posedge clk )
	begin: proc_rd_psum_reg
		if ( rst )
		begin
			psum_rd_en_r <= 1'b0;
		end
		else
		begin
			psum_rd_en_r <= i_psum_rd_en;
		end

		if ( i_psum_rd_en )
		begin
			psum_row_id_r <= i_psum_row_id;
			psum_col_id_r <= i_psum_col_id;
			psum_local_pe_id_r <= i_psum_row_id / ROW_PE_CNT;
		end
		
	end: proc_rd_psum_reg

	skidbuf #(
		.DWIDTH ( DWIDTH ) 
	) u_rx_iact_skid (
		.i_valid( i_iact_valid ),
		.i_data ( i_iact_pkt ),
		.o_ready( o_iact_ready ),
		.i_ready( iact_allready ),
		.o_data ( iact_pkt ),
		.o_valid( iact_valid )
	);

	skidbuf #(
		.DWIDTH ( DWIDTH ) 
	) u_tx_psum_skid (
		.i_valid( psum_valid ),
		.i_data ( psum_pkt ),
		.o_ready( psum_ready ),
		.i_ready( i_psum_ready ),
		.o_data ( o_psum_pkt ),
		.o_valid( o_psum_valid )
	);

	generate
	for ( genvar gi=0; gi<ROW_PE_CNT; ++gi )
	begin: genblk_pe

		skidbuf #(
			.DWIDTH ( DWIDTH ) 
		) u_pe_rx_weight_skid (
			.i_valid( weight_skid_i_valid[ gi ] ),
			.i_data ( weight_skid_i_data [ gi ] ),
			.o_ready( weight_skid_o_ready[ gi ] ),
			.i_ready( weight_skid_i_ready[ gi ] ),
			.o_data ( weight_skid_o_data [ gi ] ),
			.o_valid( weight_skid_o_valid[ gi ] )
		);

		pe #(
			.PE_ID( ID * ROW_PE_CNT + gi ),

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

			.IACT_SPAD_SIZE			( IACT_SPAD_SIZE ),
			.WEIGHT_SPAD_SIZE		( WEIGHT_SPAD_SIZE ),
			.PSUM_SPAD_SIZE			( PSUM_SPAD_SIZE )

		) u_pe (
			.clk( clk ),
			.rst( rst ),

			.o_cfg_ready( pe_cfg_ready[ gi ] ),
			.i_cfg_valid( cfg_valid_r ),

			.i_cfg_max_ifmap_col_id ( cfg_max_ifmap_col_id_r ),
			.i_cfg_max_filter_col_id( cfg_max_filter_col_id_r ),
			.i_cfg_max_ofmap_col_id ( cfg_max_ofmap_col_id_r ),
			.i_cfg_max_filter_row_id( cfg_max_filter_row_id_r ),

			.o_iact_ready   ( pe_iact_ready[ gi ] ),
			.i_iact_allready( iact_allready ),
			.i_iact_valid   ( iact_valid ),
			.i_iact_pkt     ( iact_pkt ),

			.o_weight_ready( pe_rx_weight_ready[ gi ] ),
			.i_weight_valid( pe_rx_weight_valid[ gi ] ),
			.i_weight_pkt  ( pe_rx_weight_pkt  [ gi ] ),

			.i_weight_ready( pe_tx_weight_ready[ gi ] ),
			.o_weight_valid( pe_tx_weight_valid[ gi ] ),
			.o_weight_pkt  ( pe_tx_weight_pkt  [ gi ] ),

			.i_psum_ready( psum_ready ),
			.o_psum_valid( pe_psum_valid[ gi ] ),
			.o_psum_pkt  ( pe_psum_pkt[ gi ] )

		);

		// skid <-> PE
		assign weight_skid_i_ready[ gi ] = pe_rx_weight_ready[ gi ]; 
		assign pe_rx_weight_valid [ gi ] = weight_skid_o_valid[ gi ];
		assign pe_rx_weight_pkt   [ gi ] = weight_skid_o_data [ gi ];

		// upstream <-> skid
		if ( gi === 0 )
		begin
			assign o_weight_ready            = weight_skid_o_ready[ gi ];
			assign weight_skid_i_valid[ gi ] = i_weight_valid;
			assign weight_skid_i_data [ gi ] = i_weight_pkt;
		end
		else
		begin
			assign pe_tx_weight_ready [ gi-1 ] = weight_skid_o_ready[ gi ]; 
			assign weight_skid_i_valid[ gi ]   = pe_tx_weight_valid [ gi-1 ];
			assign weight_skid_i_data [ gi ]   = pe_tx_weight_pkt   [ gi-1 ];
		end

		// End of row ( don't block weight flush )
		if ( gi + 1 === ROW_PE_CNT )
		begin
			assign pe_tx_weight_ready[ ROW_PE_CNT-1 ] = 1'b1;
		end

	end: genblk_pe
	endgenerate

endmodule: pe_array_row

