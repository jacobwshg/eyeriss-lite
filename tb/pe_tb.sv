
`timescale 1 ns / 1 ns

module pe_tb
#(
	parameter int PERIOD = 10,
	parameter int TIMEOUT = 20000,

	parameter logic BUBBLE = 1'b1,
	parameter int IACT_DLY   = 65,
	parameter int WEIGHT_DLY = 130,

	parameter int PE_ID = 3,

	parameter int DWIDTH = 16,

	parameter int IFMAP_HEIGHT = 6,
	parameter int IFMAP_WIDTH  = 6,
	parameter int IACT_ROW_ID_WIDTH = $clog2( IFMAP_HEIGHT ) + 1,
	parameter int IACT_COL_ID_WIDTH = $clog2( IFMAP_WIDTH  ) + 1,
	parameter int IACT_PKT_WIDTH = IACT_ROW_ID_WIDTH + IACT_COL_ID_WIDTH + DWIDTH,

	parameter int FILTER_HEIGHT = 3,
	parameter int FILTER_WIDTH  = 3,
	parameter int WEIGHT_ROW_ID_WIDTH = $clog2( FILTER_HEIGHT ) + 1,
	parameter int WEIGHT_COL_ID_WIDTH = $clog2( FILTER_WIDTH  ) + 1,
	parameter int WEIGHT_PKT_WIDTH = WEIGHT_ROW_ID_WIDTH + WEIGHT_COL_ID_WIDTH + DWIDTH,

	parameter int OFMAP_HEIGHT = IFMAP_HEIGHT - FILTER_HEIGHT + 1,
	parameter int OFMAP_WIDTH  = IFMAP_WIDTH  - FILTER_WIDTH  + 1,
	parameter int PSUM_ROW_ID_WIDTH = $clog2( OFMAP_HEIGHT ) + 1,
	parameter int PSUM_COL_ID_WIDTH = $clog2( OFMAP_WIDTH  ) + 1,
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
	logic iact_valid = 1'b0;
	logic [ IACT_PKT_WIDTH-1:0 ] iact_pkt = 'h0;

	logic dut_weight_ready;
	logic weight_valid = 1'b0;
	logic [ WEIGHT_PKT_WIDTH-1:0 ] weight_pkt = 'h0;

	logic weight_ready = 1'b0;
	logic dut_weight_valid;
	logic [ WEIGHT_PKT_WIDTH-1:0 ] dut_weight_pkt;
	logic [ WEIGHT_ROW_ID_WIDTH-1:0 ] dut_weight_row_id;
	logic [ WEIGHT_COL_ID_WIDTH-1:0 ] dut_weight_col_id;
	logic [ DWIDTH-1:0 ] dut_weight;

	logic psum_ready = 1'b0;
	logic dut_psum_valid;
	logic [ PSUM_PKT_WIDTH-1:0 ] dut_psum_pkt;
	logic [ PSUM_ROW_ID_WIDTH-1:0 ] dut_psum_row_id;
	logic [ PSUM_COL_ID_WIDTH-1:0 ] dut_psum_col_id;
	logic [ DWIDTH-1:0 ] dut_psum;

	logic [ IFMAP_HEIGHT -1:0 ] [ IFMAP_WIDTH -1:0 ] [ DWIDTH-1:0 ] ifmap ;
	logic [ FILTER_HEIGHT-1:0 ] [ FILTER_WIDTH-1:0 ] [ DWIDTH-1:0 ] filter;
	logic [ OFMAP_HEIGHT -1:0 ] [ OFMAP_WIDTH -1:0 ] [ DWIDTH-1:0 ] ofmap ;

	logic [ IACT_ROW_ID_WIDTH:0 ]   safe_iact_row_id = 'h0;
	logic [ IACT_COL_ID_WIDTH:0 ]   safe_iact_col_id = 'h0;
	logic [ WEIGHT_ROW_ID_WIDTH:0 ] safe_weight_row_id = 'h0;
	logic [ WEIGHT_COL_ID_WIDTH:0 ] safe_weight_col_id = 'h0;

	logic [ IACT_ROW_ID_WIDTH-1:0 ]   iact_row_id;
	logic [ IACT_COL_ID_WIDTH-1:0 ]   iact_col_id;
	logic [ WEIGHT_ROW_ID_WIDTH-1:0 ] weight_row_id;
	logic [ WEIGHT_COL_ID_WIDTH-1:0 ] weight_col_id;

	logic [ PSUM_ROW_ID_WIDTH-1:0 ]   psum_row_id;
	logic [ PSUM_COL_ID_WIDTH-1:0 ]   psum_col_id;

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
		.PSUM_SPAD_SIZE			( PSUM_SPAD_SIZE )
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
		.i_iact_allready		( iact_allready ),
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

	assign cfg_max_ifmap_col_id  = IFMAP_WIDTH   - 1;
	assign cfg_max_filter_col_id = FILTER_WIDTH  - 1;
	assign cfg_max_ofmap_col_id  = OFMAP_WIDTH   - 1;
	assign cfg_max_filter_row_id = FILTER_HEIGHT - 1;

	//assign iact_row_id   = safe_iact_row_id  [ IACT_ROW_ID_WIDTH-1:0 ];   
	//assign iact_col_id   = safe_iact_col_id  [ IACT_COL_ID_WIDTH-1:0 ];   
	//assign weight_row_id = safe_weight_row_id[ WEIGHT_ROW_ID_WIDTH-1:0 ]; 
	//assign weight_col_id = safe_weight_col_id[ WEIGHT_COL_ID_WIDTH-1:0 ];

	// Only a single PE
	assign iact_allready = dut_iact_ready;

	assign { dut_weight_row_id, dut_weight_col_id, dut_weight } = dut_weight_pkt;
	assign { dut_psum_row_id, dut_psum_col_id, dut_psum } = dut_psum_pkt;

	initial
	begin
		$display( "===================" );
		$display( "PE test ( %s )", BUBBLE ? "BUBBLE" : "NO_BUBBLE" );
		$display( "===================" );
	end

	initial
	begin: proc_clk
		#0;
		clk = 1'b0;
		while ( 1'b1 )
		begin
			#( PERIOD/2 );
			clk = ~clk;
		end
	end: proc_clk

	initial
	begin: proc_rst
		#0;
		rst = 1'b0;

		@( negedge clk );
		rst = 1'b1;

		#( PERIOD * 10 );
		@( negedge clk );
		rst = 1'b0;

	end: proc_rst

	initial
	begin: proc_cfg

		cfg_valid = 1'b0;

		@( posedge rst );
		@( negedge rst );

		wait ( dut_cfg_ready );
		@( negedge clk );
		cfg_valid = 1'b1;
		#( PERIOD * 5 );
		@( negedge clk );
		cfg_valid = 1'b0;

	end: proc_cfg

	initial
	begin: proc_init_ifmap

		for (
			//safe_iact_row_id = 'h0;
			//safe_iact_row_id < IFMAP_HEIGHT;
			//++safe_iact_row_id
			int y = 0; y < IFMAP_HEIGHT; ++y
		)
		begin
			for (
				//safe_iact_col_id = 'h0;
				//safe_iact_col_id < IFMAP_WIDTH;
				//++safe_iact_col_id
				int x = 0; x < IFMAP_WIDTH; ++x
			)
			begin
				//ifmap[ iact_row_id ][ iact_col_id ] = 4'h3;
				ifmap[ y ][ x ] = $urandom_range( 4'hf );
				$display(
					"[ pe_tb ] ifmap[ %0d ][ %0d ] = %0d ( 0x%0h )",
					y, x, ifmap[ y ][ x ], ifmap[ y ][ x ]
				);
			end
			$display();
		end
		$display();
		safe_iact_row_id = 'h0;
		safe_iact_col_id = 'h0;

	end: proc_init_ifmap

	initial
	begin: proc_init_filter
		for (
			//safe_weight_row_id = 'h0;
			//safe_weight_row_id < FILTER_HEIGHT;
			//++safe_weight_row_id
			int y = 0; y < FILTER_HEIGHT; ++y
		)
		begin
			for (
				//safe_weight_col_id = 'h0;
				//safe_weight_col_id <= FILTER_WIDTH;
				//++safe_weight_col_id
				int x = 0; x < FILTER_WIDTH; ++x
			)
			begin
				filter[ y ][ x ] = $urandom_range( 4'hf );
				$display(
					"[ pe_tb ] filter[ %0d ][ %0d ] = %0d ( 0x%0h )",
					y, x, filter[ y ][ x ], filter[ y ][ x ]
				);
			end
			$display();
		end
		$display();
		safe_weight_row_id = 'h0;
		safe_weight_col_id = 'h0;

	end: proc_init_filter

	initial
	begin: proc_tx_iact

		iact_pkt = 'h0;
		iact_valid = 1'b0;

		iact_row_id = 'h0;
		iact_col_id = 'h0;

		for ( int y = 'h0; y < IFMAP_HEIGHT; ++y )
		begin
			iact_row_id = y[ IACT_ROW_ID_WIDTH-1:0 ];
			for ( int x = 'h0; x < IFMAP_WIDTH; )
			begin
				iact_valid = 1'b0;
				iact_col_id = x[ IACT_COL_ID_WIDTH-1:0 ];
				iact_pkt = { iact_row_id, iact_col_id, ifmap[ iact_row_id ][ iact_col_id ] };

				@( negedge clk );
				iact_valid = 1'b1;

				if ( iact_allready )
				begin
					@( posedge clk );
					++x;
				end

				if ( BUBBLE )
				begin
					@ ( negedge clk );
					iact_valid = 1'b0;
					#IACT_DLY;
				end
			end

		end

		safe_iact_col_id = 'h0;
		iact_valid = 1'b0;

	end: proc_tx_iact

	initial
	begin: proc_tx_weight

		weight_pkt = 'h0;
		weight_valid = 1'b0;

		weight_row_id = 'h0;
		weight_col_id = 'h0;

		for ( int y = 'h0; y < FILTER_HEIGHT; ++y )
		begin
			weight_row_id = y[ WEIGHT_ROW_ID_WIDTH-1:0 ];
			for ( int x = 'h0; x < FILTER_WIDTH; )
			begin
				weight_valid = 1'b0;
				weight_col_id = x[ WEIGHT_COL_ID_WIDTH-1:0 ];
				weight_pkt =
					{ weight_row_id, weight_col_id, filter[ weight_row_id ][ weight_col_id ] };

				@( negedge clk );
				weight_valid = 1'b1;

				if ( dut_weight_ready )
				begin
					@( posedge clk );
					++x;
				end

				if ( BUBBLE )
				begin
					@( negedge clk );
					weight_valid = 1'b0;
					#WEIGHT_DLY;
				end

			end
		end
		safe_weight_col_id = 'h0;
		weight_valid = 1'b0;

	end: proc_tx_weight

	initial
	begin: proc_rx_psum

		psum_ready = 1'b1;
		psum_row_id = 'h0;
		psum_col_id = 'h0;

		for (
			psum_col_id = 'h0;
			psum_col_id < OFMAP_WIDTH;
		)
		begin
			psum_ready = 1'b1;
			@ ( negedge clk );
			if ( dut_psum_valid )
			begin
				$display(
					"@%0t [ pe_tb ] psum [ %0d ][ %0d ] = %0d ( 0x%0h )",
					$time, dut_psum_row_id, dut_psum_col_id, dut_psum, dut_psum
				);
				@ ( posedge clk );
				psum_col_id = dut_psum_col_id;
			end

			//if ( BUBBLE )
			//begin
			//	@( negedge clk );
			//	psum_ready = 1'b0;
			//end

		end

		//$stop;

	end: proc_rx_psum

	initial
	begin: proc_rx_weight

		// TODO
		weight_ready = 1'b1;

		for ( int y = 'h0; y < FILTER_HEIGHT; ++y )
		begin
			for ( int x = 'h0; x < FILTER_WIDTH; )
			begin

				@( negedge clk );
				if ( !dut_weight_valid )
				begin
					continue;
				end

				$display(
					"@%0t [ pe_tb ] DUT shifted out filter[ %0d ][ %0d ] = %0d",
					$time, dut_weight_row_id, dut_weight_col_id, dut_weight
				);

				@( posedge clk );
				++x;
			end

		end

		//$stop;

	end: proc_rx_weight

	initial
	begin: proc_timeout

		#TIMEOUT;
		$display( "@%0t [ pe_tb ] TIMEOUT", $time );
		$stop;

	end: proc_timeout

endmodule: pe_tb

