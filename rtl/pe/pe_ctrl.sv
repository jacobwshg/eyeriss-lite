
module pe_ctrl
#(
	parameter logic [ 7:0 ] PE_ID = 1, 

	parameter int DWIDTH = 16,

	parameter int WEIGHT_ROW_ID_WIDTH = 3,
	parameter int WEIGHT_COL_ID_WIDTH = 3,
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
	output logic o_cfg_ready,
	input  logic i_cfg_valid,
	input  logic [ IACT_COL_ID_WIDTH-1:0 ]   i_cfg_max_ifmap_col_id,
	input  logic [ WEIGHT_COL_ID_WIDTH-1:0 ] i_cfg_max_filter_col_id,
	input  logic [ PSUM_COL_ID_WIDTH-1:0 ]   i_cfg_max_ofmap_col_id,
	// ID of base row in 2-D conv window
	//input  logic [ IACT_ROW_ID_WIDTH-1:0 ]   i_cfg_max_ifmap_initial_row_id,
	input  logic [ WEIGHT_ROW_ID_WIDTH-1:0 ] i_cfg_max_filter_row_id,

	/* To GLB bus */
	output logic o_iact_ready,
	/* From GLB bus, multicast */
	input  logic i_iact_allready,
	input  logic i_iact_valid,
	input  logic [ IACT_PKT_WIDTH-1:0 ] i_iact_pkt,

	/* To left PE; if is leftmost PE, to GLB */
	output logic o_weight_ready,
	/* From left PE; if is leftmost PE, from GLB */
	input  logic i_weight_valid,
	input  logic [ WEIGHT_PKT_WIDTH-1:0 ] i_weight_pkt,

	/* From right PE */
	input  logic i_weight_ready,
	/* To right PE */
	output logic o_weight_valid,
	output logic [ WEIGHT_PKT_WIDTH-1:0 ] o_weight_pkt,

	/* From GLB bus */
	input  logic i_psum_ready,
	/* To GLB bus */
	output logic o_psum_valid,
	output logic [ PSUM_PKT_WIDTH-1:0 ] o_psum_pkt,

	/* To/from weight spad */
	output logic o_spad_weight_set_read_before_write,
	// Write
	input  logic i_spad_weight_wr_ready,
	output logic o_spad_weight_wr_valid,
	output logic [ WEIGHT_COL_ID_WIDTH:0 ] o_safe_spad_weight_wr_addr,
	output logic [ DWIDTH-1:0 ] o_spad_weight,
	// Read req
	output logic [ WEIGHT_COL_ID_WIDTH:0 ] o_safe_spad_weight_rd_addr,
	// Read resp
	input  logic i_spad_weight_rd_valid,
	input  logic [ WEIGHT_COL_ID_WIDTH-1:0 ] i_spad_weight_col_id,
	input  logic [ DWIDTH-1:0 ] i_spad_weight,

	/* To/from iact spad ( bare ram ) */
	// Write
	output logic o_spad_iact_wr_en,
	output logic [ IACT_COL_ID_WIDTH-1:0 ] o_spad_iact_wr_addr,
	output logic [ DWIDTH-1:0 ] o_spad_iact,
	// Read
	output logic o_spad_iact_rd_en,
	output logic [ IACT_COL_ID_WIDTH-1:0 ] o_spad_iact_rd_addr,
	input  logic [ DWIDTH-1:0 ] i_spad_iact,

	/* To/from psum spad ( bare ram ) */
	// Only read; core internally writes
	output logic o_spad_psum_rd_en,
	output logic [ PSUM_COL_ID_WIDTH-1:0 ] o_spad_psum_rd_addr,
	input  logic [ DWIDTH-1:0 ] i_spad_psum,

	/* Expose state for input selection by psum spad */
	output logic o_compute_state,

	/* To/from core */
	output logic o_core_rst,
	output logic o_core_en,
	output logic o_core_valid,
	output logic [ PSUM_COL_ID_WIDTH-1:0 ] o_core_psum_col_id,
	output logic [ DWIDTH-1:0 ] o_core_weight,
	output logic [ DWIDTH-1:0 ] o_core_iact,
	output logic o_core_is_initial_row,
	output logic o_core_wnd_begin,
	output logic o_core_wnd_end,
	output logic o_core_row_end,
	input  logic i_core_row_done

);

	typedef enum logic [ 5:0 ]
	{
		S_INIT, S_RX_IGNORE, S_FILL, S_COMPUTE_ROW, S_FLUSH
	} fsm_state_t;

	typedef struct packed
	{
		logic [ WEIGHT_ROW_ID_WIDTH-1:0 ] row_id;
		logic [ WEIGHT_COL_ID_WIDTH-1:0 ] col_id;
		logic [ DWIDTH-1:0 ] weight;
	} weight_pkt_t;

	typedef struct packed
	{
		logic [ IACT_ROW_ID_WIDTH-1:0 ] row_id;
		logic [ IACT_COL_ID_WIDTH-1:0 ] col_id;
		logic [ DWIDTH-1:0 ] iact;
	} iact_pkt_t;

	typedef struct packed
	{
		logic [ PSUM_ROW_ID_WIDTH-1:0 ] row_id;
		logic [ PSUM_COL_ID_WIDTH-1:0 ] col_id;
		logic [ DWIDTH-1:0 ] psum;
	} psum_pkt_t;

	fsm_state_t fsm_state_r, fsm_state_next;

	logic cfg_ready;
	logic [ IACT_COL_ID_WIDTH-1:0 ]   cfg_max_ifmap_col_id_r;
	logic [ WEIGHT_COL_ID_WIDTH-1:0 ] cfg_max_filter_col_id_r;
	logic [ PSUM_COL_ID_WIDTH-1:0 ]   cfg_max_ofmap_col_id_r;
	logic [ WEIGHT_ROW_ID_WIDTH-1:0 ] cfg_max_filter_row_id_r;

	logic        rx_iact_ready;
	logic        rx_iact_valid;
	iact_pkt_t   rx_iact_pkt;

	logic        rx_weight_ready;
	logic        rx_weight_valid;
	weight_pkt_t rx_weight_pkt;

	logic        tx_weight_ready;
	logic        tx_weight_valid;
	weight_pkt_t tx_weight_pkt;

	logic        tx_psum_ready;
	logic        tx_psum_valid;
	psum_pkt_t   tx_psum_pkt;

	/* Row counters */
	logic [ IACT_ROW_ID_WIDTH:0 ]   safe_iact_row_id_r;
	//logic [ WEIGHT_ROW_ID_WIDTH:0 ] safe_filter_row_id_r; // Inappropriate tx/rx overload
	logic [ WEIGHT_ROW_ID_WIDTH:0 ] safe_rx_weight_row_id_r;
	logic [ WEIGHT_ROW_ID_WIDTH:0 ] safe_tx_weight_row_id_r;

	logic is_initial_row_r;
	logic is_final_row;
	logic rx_ignore;
	logic rx_iact_initial_row_match;

	/* Col counters */
	logic [ WEIGHT_COL_ID_WIDTH:0 ] safe_spad_weight_wr_addr_tmp;
	logic [ WEIGHT_COL_ID_WIDTH:0 ] safe_spad_weight_wr_addr_r;
	logic [ IACT_COL_ID_WIDTH:0 ]   safe_spad_iact_wr_addr_tmp;
	logic [ IACT_COL_ID_WIDTH:0 ]   safe_spad_iact_wr_addr_r;

	logic [ WEIGHT_COL_ID_WIDTH:0 ] safe_spad_weight_rd_addr_r;
	logic [ WEIGHT_COL_ID_WIDTH:0 ] safe_spad_weight_rd_addr_next;
	logic [ IACT_COL_ID_WIDTH:0 ]   safe_spad_iact_rd_wnd_base_r;
	logic [ IACT_COL_ID_WIDTH:0 ]   safe_spad_iact_rd_wnd_base_next;
	logic [ IACT_COL_ID_WIDTH:0 ]   safe_spad_iact_rd_addr_next;
	logic [ IACT_COL_ID_WIDTH:0 ]   safe_spad_iact_rd_addr_r;

	logic [ PSUM_COL_ID_WIDTH:0 ]   safe_spad_psum_rd_addr_r;
	logic [ PSUM_COL_ID_WIDTH:0 ]   safe_spad_psum_rd_addr_next;

	/* Output aliases */
	// Wr weight
	logic spad_weight_set_read_before_write;
	logic spad_weight_wr_valid;
	logic [ DWIDTH-1:0 ] spad_wr_weight;
	// Rd weight: only addr, already in counters above
	// Wr iact
	logic spad_iact_wr_en;
	logic [ DWIDTH-1:0 ] spad_wr_iact;
	// Rd iact
	logic spad_iact_rd_en;
	// Rd psum
	logic spad_psum_rd_en;

	logic core_rst;
	logic core_valid;
	logic [ PSUM_COL_ID_WIDTH-1:0 ] core_psum_col_id;
	logic [ DWIDTH-1:0 ] core_weight;
	logic [ DWIDTH-1:0 ] core_iact;
	logic core_wnd_begin;
	logic core_wnd_end;
	logic core_row_end;
	//logic core_row_done_r;

	/* Read delays */
	//logic spad_iact_rd_valid_next;
	logic spad_iact_rd_valid_r;
	//logic spad_psum_rd_valid_next;
	logic spad_psum_rd_valid_r;

	/* Composite condition */
	logic spad_weight_rd_valid;

	/* Fill/flush status */
	logic rx_weight_row_done;
	logic rx_weight_row_done_r;	
	logic rx_iact_row_done;
	logic rx_iact_row_done_r;
	logic tx_weight_row_done;
	logic tx_weight_row_done_r;
	logic tx_psum_row_done;
	logic tx_psum_row_done_r;

	assign cfg_ready = ( fsm_state_r == S_INIT );
	assign o_cfg_ready = cfg_ready;

	assign o_iact_ready  = rx_iact_ready;
	assign rx_iact_valid = i_iact_valid;
	assign rx_iact_pkt   = i_iact_pkt;

	assign o_weight_ready  = rx_weight_ready;
	assign rx_weight_valid = i_weight_valid;
	assign rx_weight_pkt   = i_weight_pkt;

	assign tx_weight_ready = i_weight_ready;
	assign o_weight_valid  = tx_weight_valid;
	assign o_weight_pkt    = tx_weight_pkt;

	assign tx_psum_ready = i_psum_ready;
	assign o_psum_valid  = tx_psum_valid;
	assign o_psum_pkt    = tx_psum_pkt;

	assign o_spad_weight_set_read_before_write = spad_weight_set_read_before_write;
	// Wr weight
	assign o_spad_weight_wr_valid     = spad_weight_wr_valid;
	assign o_safe_spad_weight_wr_addr = safe_spad_weight_wr_addr_tmp;
	assign o_spad_weight              = spad_wr_weight;
	// Rd weight
	assign o_safe_spad_weight_rd_addr = safe_spad_weight_rd_addr_next;
	// Wr iact
	assign o_spad_iact_wr_en   = spad_iact_wr_en;
	assign o_spad_iact_wr_addr = safe_spad_iact_wr_addr_tmp[ IACT_COL_ID_WIDTH-1:0 ];
	assign o_spad_iact         = spad_wr_iact;
	// Rd iact
	//assign o_spad_iact_rd_en   = ( fsm_state_r === S_COMPUTE_ROW );
	assign o_spad_iact_rd_en   = spad_iact_rd_en;
	assign o_spad_iact_rd_addr = safe_spad_iact_rd_addr_next[ IACT_COL_ID_WIDTH-1:0 ];
	// Rd psum
	//assign o_spad_psum_rd_en   = ( fsm_state_r === S_FLUSH );
	assign o_spad_psum_rd_en   = spad_psum_rd_en;
	assign o_spad_psum_rd_addr = safe_spad_psum_rd_addr_next[ PSUM_COL_ID_WIDTH-1:0 ];

	assign o_compute_state = ( fsm_state_r === S_COMPUTE_ROW );

	assign o_core_rst   = core_rst;
	assign o_core_en    = ( fsm_state_r === S_COMPUTE_ROW );
	assign o_core_valid = core_valid;
	assign o_core_psum_col_id = core_psum_col_id;
	assign o_core_weight = core_weight;
	assign o_core_iact   = core_iact;
	assign o_core_is_initial_row = is_initial_row_r;
	assign o_core_wnd_begin = core_wnd_begin;
	assign o_core_wnd_end   = core_wnd_end;
	assign o_core_row_end   = core_row_end;

	assign is_final_row = (
		safe_rx_weight_row_id_r[ WEIGHT_ROW_ID_WIDTH-1:0 ] === cfg_max_filter_row_id_r
	);
	assign rx_ignore = ( fsm_state_r === S_RX_IGNORE );
	assign rx_iact_initial_row_match =
		( rx_iact_pkt.row_id === PE_ID[ IACT_ROW_ID_WIDTH-1:0 ] );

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
	begin: proc_fsm_nextstate

		fsm_state_next = fsm_state_r;
		core_rst   = rst;

		case ( fsm_state_r )
			S_INIT:
			begin
				if ( i_cfg_valid )
				begin
					if ( rx_iact_initial_row_match )
					begin
						fsm_state_next = S_FILL;
					end
					else
					begin
						fsm_state_next = S_RX_IGNORE;
					end
				end
			end

			S_RX_IGNORE:
			begin
				if ( rx_iact_initial_row_match )
				begin
					fsm_state_next = S_FILL;
				end
			end

			S_FILL:
			begin
				if (
					rx_weight_row_done_r && rx_iact_row_done_r
					&& tx_weight_row_done_r
				)
				begin
					fsm_state_next = S_COMPUTE_ROW;
					core_rst = 1'b1;
				end
			end

			S_COMPUTE_ROW:
			begin
				if ( i_core_row_done )
				begin
					if ( is_final_row )
					begin
						fsm_state_next = S_FLUSH;
					end
					else
					begin
						fsm_state_next = S_FILL;
					end;
				end
			end

			S_FLUSH:
			begin
				if ( tx_psum_row_done_r && tx_weight_row_done_r )
				begin
					// Done with current 2-D conv
					fsm_state_next = S_RX_IGNORE;
				end
			end

			default:
			begin
				fsm_state_next = S_INIT;
			end
		endcase
	end: proc_fsm_nextstate


	always_ff @ ( posedge clk )
	begin: proc_cfg_reg
		if ( ( fsm_state_r === S_INIT ) && i_cfg_valid )
		begin
			cfg_max_ifmap_col_id_r  <= i_cfg_max_ifmap_col_id;
			cfg_max_filter_col_id_r <= i_cfg_max_filter_col_id;
			cfg_max_ofmap_col_id_r  <= i_cfg_max_ofmap_col_id;
			cfg_max_filter_row_id_r        <= i_cfg_max_filter_row_id;
		end
	end: proc_cfg_reg

	always_ff @ ( posedge clk )
	begin: proc_is_initial_row
		if ( rst )
		begin
			is_initial_row_r <= 1'b1;
		end
		else
		begin
			if (
				is_initial_row_r
				&& fsm_state_r   === S_COMPUTE_ROW
				&& fsm_state_next != S_COMPUTE_ROW
			)
			begin
				is_initial_row_r <= 1'b0;
			end
		end

	end  : proc_is_initial_row

	always_ff @ ( posedge clk )
	begin: proc_counter_reg

		// Since we send `*_rd_addr_next` to spads, resetting to 0 is crucial 
		// on state transitions to prevent stale read from end of row 
		// carrying to next state

		// Update row counters based on inbound packets
		if ( fsm_state_r === S_FILL )
		begin
			if ( rx_weight_valid && rx_weight_ready )
			begin
				safe_rx_weight_row_id_r <= rx_weight_pkt.row_id;
			end

			if ( rx_iact_valid && rx_iact_ready && i_iact_allready )
			begin
				safe_iact_row_id_r <= rx_iact_pkt.row_id;
			end

			if ( fsm_state_next !== S_FILL )
			begin
				safe_tx_weight_row_id_r <= safe_rx_weight_row_id_r;
			end
		end

		// Reset col counters on any state transition
		if ( fsm_state_next !== fsm_state_r )
		begin
			safe_spad_weight_rd_addr_r <= 'h0;
			safe_spad_iact_rd_wnd_base_r <= 'h0;
			safe_spad_iact_rd_addr_r <= 'h0;
			safe_spad_psum_rd_addr_r <= 'h0;

			rx_weight_row_done_r <= 1'b0;
			rx_iact_row_done_r   <= 1'b0;
			tx_weight_row_done_r <= 1'b0;
			tx_psum_row_done_r   <= 1'b0;

			spad_iact_rd_valid_r <= 1'b0;
			spad_psum_rd_valid_r <= 1'b0;
		end
		else
		case ( fsm_state_r )
			S_FILL:
			begin
				safe_spad_weight_wr_addr_r <= safe_spad_weight_wr_addr_tmp;
				safe_spad_weight_rd_addr_r <= safe_spad_weight_rd_addr_next;
				safe_spad_iact_wr_addr_r   <= safe_spad_iact_wr_addr_tmp;
				safe_spad_iact_rd_addr_r   <= safe_spad_iact_rd_addr_next;

				rx_weight_row_done_r <= rx_weight_row_done;
				rx_iact_row_done_r   <= rx_iact_row_done;

				tx_weight_row_done_r <= tx_weight_row_done;
			end
			S_RX_IGNORE:
			begin
				// Freeze state
			end
			S_COMPUTE_ROW:
			begin
				spad_iact_rd_valid_r <= spad_iact_rd_en;

				safe_spad_weight_rd_addr_r   <= safe_spad_weight_rd_addr_next;
				safe_spad_iact_rd_wnd_base_r <= safe_spad_iact_rd_wnd_base_next;
				safe_spad_iact_rd_addr_r     <= safe_spad_iact_rd_addr_next;
			end
			S_FLUSH:
			begin
				spad_psum_rd_valid_r <= spad_psum_rd_en;

				safe_spad_psum_rd_addr_r   <= safe_spad_psum_rd_addr_next;
				safe_spad_weight_rd_addr_r <= safe_spad_weight_rd_addr_next;

				tx_weight_row_done_r <= tx_weight_row_done;
				tx_psum_row_done_r   <= tx_psum_row_done;
			end
			default:
			begin
			end
		endcase

	end: proc_counter_reg

	always_comb
	begin: proc_fill_compute_flush_comb

		rx_iact_ready = 1'b0;
		rx_weight_ready = 1'b0;
		tx_weight_valid = 1'b0;
		tx_weight_pkt   = 'h0;
		tx_psum_valid = 1'b0;
		tx_psum_pkt   = 'h0;

		spad_weight_set_read_before_write = 1'b0;

		// Wr weight spad
		spad_weight_wr_valid = 1'b0;
		safe_spad_weight_wr_addr_tmp = safe_spad_weight_wr_addr_r;
		spad_wr_weight = 'h0;
		// Rd weight spad
		safe_spad_weight_rd_addr_next = safe_spad_weight_rd_addr_r;

		// Wr iact spad
		safe_spad_iact_wr_addr_tmp = safe_spad_iact_wr_addr_r;
		spad_iact_wr_en = 1'b0;
		spad_wr_iact = 'h0;
		// Rd iact spad
		safe_spad_iact_rd_wnd_base_next = safe_spad_iact_rd_wnd_base_r;
		safe_spad_iact_rd_addr_next     = safe_spad_iact_rd_addr_r;
		spad_iact_rd_en = 1'b0;

		// Rd psum spad
		safe_spad_psum_rd_addr_next = safe_spad_psum_rd_addr_r;
		spad_psum_rd_en = 1'b0;

		// Valid and addr match
		spad_weight_rd_valid = ( 
			i_spad_weight_rd_valid && 
			( safe_spad_weight_rd_addr_r[ WEIGHT_COL_ID_WIDTH-1:0 ] === i_spad_weight_col_id )
		);

		rx_weight_row_done = rx_weight_row_done_r;
		rx_iact_row_done   = rx_iact_row_done_r;
		tx_weight_row_done = tx_weight_row_done_r;
		tx_psum_row_done   = tx_psum_row_done_r;

		core_valid = 1'b0;
		// 1-D conv window base iact ID = psum ID
		core_psum_col_id = safe_spad_iact_rd_wnd_base_r[ PSUM_COL_ID_WIDTH-1:0 ];
		// TODO improve routing if necessary
		core_weight = i_spad_weight;
		core_iact   = i_spad_iact;
		core_wnd_begin = ( safe_spad_weight_rd_addr_r === 'h0 );
		core_wnd_end = (
			safe_spad_weight_rd_addr_r[ WEIGHT_COL_ID_WIDTH-1:0 ] ===
			cfg_max_filter_col_id_r
		);
		core_row_end = (
			safe_spad_iact_rd_addr_r[ IACT_COL_ID_WIDTH-1:0 ] ===
			cfg_max_ifmap_col_id_r
		);

		case ( fsm_state_r )

		S_RX_IGNORE:
		begin
			// Pretend ready but don't write spad
			rx_iact_ready   = 1'b1;
			// When initial iact row in this PE's 2D conv window arrives,
			// avoid skipping it and leave the ready assertion to S_FILL
			if ( rx_iact_initial_row_match )
			begin
				rx_iact_ready = 1'b0;
			end
		end

		S_FILL:	
		begin
			/* Fill iact spad */
			safe_spad_iact_wr_addr_tmp = rx_iact_pkt.col_id;
			spad_wr_iact = rx_iact_pkt.iact;

			rx_iact_ready = !rx_iact_row_done_r;
			if ( rx_iact_ready && rx_iact_valid && i_iact_allready )
			begin
				spad_iact_wr_en = 1'b1;

				if ( rx_iact_pkt.col_id === cfg_max_ifmap_col_id_r )
				begin
					rx_iact_row_done = 1'b1;
				end
			end

			/* Read weight from spad and send right */
			spad_weight_set_read_before_write = 1'b1;
			if ( is_initial_row_r )
			begin
				// No packet to send right
				// Seek weight read addr past row end, enabling write
				safe_spad_weight_rd_addr_next = ( 1'h1 << WEIGHT_COL_ID_WIDTH );
				tx_weight_row_done = 1'b1;
			end
			else
			begin
				/* Not initial row, has weights to send right; see below */
			end

			/* Write weight from left into spad */
			// Spad evaluates wr_ready by comparing new wr_addr from rx pkt with its clocked
			// rd_addr, so wr_addr_tmp shouldn't be gated by current wr_ready
			safe_spad_weight_wr_addr_tmp = rx_weight_pkt.col_id;
			spad_wr_weight = rx_weight_pkt.weight;

			// Only expose ready to left if weight spad is ready
			rx_weight_ready = ( !rx_weight_row_done_r ) && i_spad_weight_wr_ready;

			if ( rx_weight_ready && rx_weight_valid )
			begin
				spad_weight_wr_valid = 1'b1;
				if ( rx_weight_pkt.col_id === cfg_max_filter_col_id_r )
				begin
					rx_weight_row_done = 1'b1;
				end
			end

		end

		S_COMPUTE_ROW:
		begin
			spad_weight_set_read_before_write = 1'b0;
			// Seek weight write addr past row end, enabling read
			safe_spad_weight_wr_addr_tmp = 1'h1 << WEIGHT_COL_ID_WIDTH ;

			// Strictly speaking, shouldn't enable read ( register rd addr )
			// when rd_addr_next is past range, else spad returns garbage.
			// See below
			spad_iact_rd_en = 1'b1;

			if ( spad_iact_rd_valid_r && spad_weight_rd_valid )
			// Spad responses valid, and match prev cycle request addrs
			begin
				core_valid = 1'b1;
				// After iact spad rd addr has gone out of range,
				// don't assert valid while we wait for core pipeline
				// to writeback remaining psums and flush row_done

				if (
					safe_spad_weight_rd_addr_r[ WEIGHT_COL_ID_WIDTH-1:0 ] ===
					cfg_max_filter_col_id_r
				) // Read to end of filter row = end of window
				begin
					// Reset for next window
					safe_spad_weight_rd_addr_next = 'h0;
					safe_spad_iact_rd_wnd_base_next = safe_spad_iact_rd_wnd_base_r + 1'h1;
					safe_spad_iact_rd_addr_next     = safe_spad_iact_rd_wnd_base_next;
				end
				else 
				begin
					safe_spad_weight_rd_addr_next = safe_spad_weight_rd_addr_r + 1'h1;
					safe_spad_iact_rd_addr_next   = safe_spad_iact_rd_addr_r + 1'h1;
				end
			end

			// Gate rd en by range-checking the rd addr to be sent to spad. 
			// spad_iact_rd_valid_r gets this result after the edge
			spad_iact_rd_en = (
				safe_spad_iact_rd_addr_next[ IACT_COL_ID_WIDTH-1:0 ] <=
				cfg_max_ifmap_col_id_r
			);

		end

		S_FLUSH:
		begin
			/* Send psums out and weights right; no weights to recv */
			spad_weight_set_read_before_write = 1'b0;
			// Seek weight wr addr past row end, enabling read
			safe_spad_weight_wr_addr_tmp = ( 1'h1 << WEIGHT_COL_ID_WIDTH );

			spad_psum_rd_en = 1'b1;

			/* Send psum out */
			if ( spad_psum_rd_valid_r )
			begin
				{ tx_psum_pkt.row_id, tx_psum_pkt.col_id, tx_psum_pkt.psum } = 
				{
					PE_ID[ PSUM_ROW_ID_WIDTH-1:0 ],
					safe_spad_psum_rd_addr_r[ PSUM_COL_ID_WIDTH-1:0 ],
					i_spad_psum
				};
				tx_psum_valid = 1'b1;

			end

			if ( tx_psum_ready && tx_psum_valid )
			begin
				safe_spad_psum_rd_addr_next = safe_spad_psum_rd_addr_r + 1'h1;		
			end

			// spad_psum_rd_valid_r gets result after edge 
			spad_psum_rd_en = (
				safe_spad_psum_rd_addr_next <= cfg_max_ofmap_col_id_r	
			);
			tx_psum_row_done = !spad_psum_rd_en;

			/* Send weight right; see below */

		end

		default:
		begin
		end

		endcase

		if (
			( ( fsm_state_r===S_FLUSH ) || ( fsm_state_r===S_FILL && !is_initial_row_r ) )
			&&
			spad_weight_rd_valid
		)
		begin
			// Assemble right-bound packet 
			{ tx_weight_pkt.row_id, tx_weight_pkt.col_id, tx_weight_pkt.weight } = 
			{
				safe_tx_weight_row_id_r[ WEIGHT_ROW_ID_WIDTH-1:0 ],
				safe_spad_weight_rd_addr_r[ WEIGHT_COL_ID_WIDTH-1:0 ],
				i_spad_weight
			};

			tx_weight_valid = !tx_weight_row_done_r;

			if ( tx_weight_valid && tx_weight_ready )
			begin
				safe_spad_weight_rd_addr_next = safe_spad_weight_rd_addr_r +  1'h1;

				if ( safe_spad_weight_rd_addr_r[ WEIGHT_COL_ID_WIDTH-1:0 ] === cfg_max_filter_col_id_r )
				begin
					tx_weight_row_done = 1'b1;
				end

			end

		end

	end: proc_fill_compute_flush_comb

	always_ff @ ( negedge clk )
	begin: proc_disp_weight_pkt
		if ( rx_weight_valid && rx_weight_ready && !rx_ignore )
		begin 
			$strobe(
				"@%0t [ pe_ctrl ] rx weight row_id=%0d, col_id=%0d, val=%0d( 0x%0h )",
				$time, rx_weight_pkt.row_id, rx_weight_pkt.col_id,
				rx_weight_pkt.weight,
				rx_weight_pkt.weight
			);
		end
		if ( tx_weight_valid && tx_weight_ready && !rx_ignore )
		begin
			$strobe(
				"@%0t [ pe_ctrl ] tx weight row_id=%0d, col_id=%0d, val=%0d( 0x%0h )",
				$time, tx_weight_pkt.row_id, tx_weight_pkt.col_id,
				tx_weight_pkt.weight,
				tx_weight_pkt.weight
			);
		end
	end: proc_disp_weight_pkt


endmodule: pe_ctrl

