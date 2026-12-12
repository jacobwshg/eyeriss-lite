
module pe_core
#(
	parameter int DWIDTH = 16,

	parameter int PSUM_COL_ID_WIDTH = 4,

	// TODO support variable product scaling
	parameter int PROD_SHAMT = 0
)(
	input  logic clk,

	/* From/to PE ctrl */
	input  logic rst,
	input  logic en,
	input  logic i_valid,
	input  logic [ PSUM_COL_ID_WIDTH-1:0 ] i_psum_col_id,
	input  logic [ DWIDTH-1:0 ] i_iact,
	input  logic [ DWIDTH-1:0 ] i_weight,
	/* 
	 * Asserted only in the initial iact-weight row primitive 
	 * encountered by this PE, on the left edge of every psum window 
	 */
	input  logic i_is_initial_row,
	/* Asserted when the iact-weight pair is on the left edge 
	 * of the current psum convolution window 
 	 */
	input  logic i_wnd_begin,
	/* Asserted when the iact-weight pair is on the right edge 
 	 * of the current psum convolution window 
 	 */
	input  logic i_wnd_end,
	input  logic i_row_end,
	output logic o_row_done,

	// Rd req to psum spad
	output logic [ PSUM_COL_ID_WIDTH-1:0 ] o_psum_rd_addr,
	output logic o_psum_rd_en,
	// Rd resp from psum spad
	input  logic [ DWIDTH-1:0 ] i_psum,
	// Wr to psum spad
	output logic [ PSUM_COL_ID_WIDTH-1:0 ] o_psum_wr_addr,
	output logic o_psum_wr_en,
	output logic [ DWIDTH-1:0 ] o_psum
);

	/* Stage 1: Register operands ( read from ifmap and filter spad ) */
	logic valid_1_r;
	logic [ DWIDTH-1:0 ] iact_r;
	logic [ DWIDTH-1:0 ] weight_r;
	logic [ PSUM_COL_ID_WIDTH-1:0 ] psum_col_id_1_r;
	logic is_initial_row_1_r;
	logic wnd_begin_1_r;
	logic wnd_end_1_r;
	logic row_end_1_r;

	/* Stage 2: Run multiply and register psum reload addr in spad as needed */
	logic valid_2_r;
	logic [ DWIDTH*2-1:0 ] prod_1_r;
	// psum col ID will also clock into psum spad if non-initial row window begin
	logic [ PSUM_COL_ID_WIDTH-1:0 ] psum_col_id_2_r;
	logic is_initial_row_2_r;
	logic wnd_begin_2_r;
	logic wnd_end_2_r;
	logic row_end_2_r;

	/* Stage 3: Run multiply and register reloaded psum as needed */
	logic valid_3_r;
	logic [ DWIDTH*2-1:0 ] prod_2_r;
	logic [ DWIDTH-1:0 ] psum_rd_r;
	logic [ PSUM_COL_ID_WIDTH-1:0 ] psum_col_id_3_r;
	logic is_initial_row_3_r;
	logic wnd_begin_3_r;
	logic wnd_end_3_r;
	logic row_end_3_r;

	/* Stage 4: Accumulate product into psum */
	// Updated psum
	logic [ DWIDTH*2-1:0 ] prod_sh;
	logic [ DWIDTH-1:0 ] psum_new;
	logic valid_4_r;
	logic [ DWIDTH-1:0 ] psum_new_r;
	logic [ PSUM_COL_ID_WIDTH-1:0 ] psum_col_id_4_r;
	logic wnd_end_4_r;
	logic row_end_4_r;

	/* Outputs */
	assign o_row_done = valid_4_r && row_end_4_r;
	assign o_psum = psum_new_r;
	assign o_psum_wr_addr = psum_col_id_4_r;
	assign o_psum_wr_en = valid_4_r && wnd_end_4_r;

	// If non-initial row window begin, need to reload psum as of previous
	// row 
	assign o_psum_rd_addr = psum_col_id_1_r;
	assign o_psum_rd_en = ( wnd_begin_1_r && !is_initial_row_1_r );

	always_ff @ ( negedge clk )
	begin
		if ( i_valid )
		begin
			$strobe(
				"@%0t [ pe_core ] operands: weight = %0d ( 0x%0h ), iact = %0d ( 0x%0h )",
				$time, i_weight, i_weight, i_iact, i_iact
			);
		end
	end

	always_ff @ ( posedge clk )
	begin: proc_valid_pipe
		if ( rst )
		begin
			{ valid_1_r, valid_2_r, valid_3_r, valid_4_r } <=
			{ 4{ 1'b0 } };
		end
		else if ( en )
		begin
			{ valid_1_r, valid_2_r, valid_3_r, valid_4_r } <=
			{ i_valid,   valid_1_r, valid_2_r, valid_3_r };
		end
	end: proc_valid_pipe

	always_ff @ ( posedge clk )
	begin: proc_operands
	if ( en && i_valid )
	begin
		iact_r   <= i_iact;
		weight_r <= i_weight;
	end
	end: proc_operands

	always_ff @ ( posedge clk )
	begin: proc_mul
	if ( en && valid_1_r )
	begin
		prod_1_r <= iact_r * weight_r;
		prod_2_r <= prod_1_r; // retime
	end
	end: proc_mul

	always_ff @ ( posedge clk )
	begin: proc_sideband

	if ( en )
	begin

		{ psum_col_id_1_r, psum_col_id_2_r, psum_col_id_3_r, psum_col_id_4_r } <=
        { i_psum_col_id,   psum_col_id_1_r, psum_col_id_2_r, psum_col_id_3_r };

		{ is_initial_row_1_r, is_initial_row_2_r, is_initial_row_3_r } <=
		{ i_is_initial_row,   is_initial_row_1_r, is_initial_row_2_r };

		{ wnd_begin_1_r, wnd_begin_2_r, wnd_begin_3_r } <=
		{ i_wnd_begin,   wnd_begin_1_r, wnd_begin_2_r };

		{ wnd_end_1_r, wnd_end_2_r, wnd_end_3_r, wnd_end_4_r } <=
		{ i_wnd_end,   wnd_end_1_r, wnd_end_2_r, wnd_end_3_r };

		{ row_end_1_r, row_end_2_r, row_end_3_r, row_end_4_r } <=
		{ i_row_end,   row_end_1_r, row_end_2_r, row_end_3_r };
	end

	end: proc_sideband

	always_comb
	begin: proc_psum_comb
		// Normal case ( window middle or end ): feedback
		psum_new = psum_new_r;
		if ( is_initial_row_3_r && wnd_begin_3_r )
		begin
			// Accumulation begin: reset
			psum_new = 'h0;
		end
		else if ( wnd_begin_3_r )
		begin
			// Resume from prev row: use reloaded value from spad
			psum_new = psum_rd_r;
		end

		prod_sh = prod_2_r >> PROD_SHAMT;
		psum_new += prod_sh[ DWIDTH-1:0 ];

	end: proc_psum_comb

	always_ff @ ( posedge clk )
	begin: proc_psum_reg
	if ( en )
	begin
		if ( wnd_begin_2_r && !is_initial_row_2_r )
		begin
			// Clock psum spad output only on window begin in non-initial row 
			psum_rd_r <= i_psum;
		end

		psum_new_r <= psum_new;
	end
	end: proc_psum_reg

endmodule: pe_core

