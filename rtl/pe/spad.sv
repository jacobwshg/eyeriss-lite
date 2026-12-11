
module spad
#(
	parameter int DWIDTH = 16,
	parameter int SIZE = 16,
	parameter int ADDR_WIDTH = $clog2( SIZE )
)(
	input  logic clk,
	input  logic rst,

	input  logic i_set_read_before_write,

	output logic o_wr_ready,
	input  logic i_wr_valid,
	input  logic [ ADDR_WIDTH:0 ] i_safe_wr_addr,
	input  logic [ DWIDTH-1:0 ]   i_wr_data,

	//output logic o_rd_req_ready,
	input  logic [ ADDR_WIDTH:0 ] i_safe_rd_addr,

	output logic o_rd_valid,
	output logic [ ADDR_WIDTH-1:0 ] o_rd_addr,
	output logic [ DWIDTH-1:0 ]     o_rd_data
);

	typedef enum logic [ 1:0 ]
	{
		WRITE_BEFORE_READ,
		READ_BEFORE_WRITE
	} mode_t;

	mode_t mode;

	/* 
	 * Synchronized with rd addr clocked into underlying ram.
	 * when rd_valid_next is high, mem_rd_en is also high, 
	 * and safe_i_rd_addr is clocked into both safe_rd_addr_r
	 * and mem's rd_addr_r.
	 *
	 */
	logic [ ADDR_WIDTH:0 ] safe_rd_addr_r;

	logic wr_ready;

	logic rd_valid_next; 
	logic rd_valid_r;

	logic wr_in_range;
	logic rd_in_range;

	logic mem_wr_en;
	logic [ ADDR_WIDTH-1:0 ] mem_wr_addr;
	logic [ DWIDTH-1:0 ]     mem_wr_data;
	logic mem_rd_en;
	logic [ ADDR_WIDTH-1:0 ] mem_rd_addr;
	logic [ DWIDTH-1:0 ]     mem_rd_data;

	ram #(
		.DWIDTH( DWIDTH ), .SIZE( SIZE ), .ADDR_WIDTH( ADDR_WIDTH )
	) mem (
		.clk( clk ),
		.i_wr_en( mem_wr_en ), .i_wr_addr( mem_wr_addr ), .i_wr_data( mem_wr_data ),
		.i_rd_en( mem_rd_en ), .i_rd_addr( mem_rd_addr ), .o_rd_data( mem_rd_data )
	);

	assign mode = i_set_read_before_write ? READ_BEFORE_WRITE : WRITE_BEFORE_READ;

	// Only checks that addr did not wrap. SIZE is meant to be 2**N,
	// if not all slots are used, these checks may give false positive
	assign wr_in_range = ( i_safe_wr_addr < SIZE );
	assign rd_in_range = ( i_safe_rd_addr < SIZE );

	assign mem_wr_en   = i_wr_valid && wr_in_range;
	assign mem_wr_addr = i_safe_wr_addr[ ADDR_WIDTH-1:0 ];
	assign mem_wr_data = i_wr_data;

	assign mem_rd_en   = rd_valid_next && rd_in_range;
	assign mem_rd_addr = i_safe_rd_addr[ ADDR_WIDTH-1:0 ];

	assign o_wr_ready = wr_ready;

	assign o_rd_valid = rd_valid_r;
	assign o_rd_addr = safe_rd_addr_r[ ADDR_WIDTH-1:0 ];
	assign o_rd_data = mem_rd_data;

	always_ff @ ( posedge clk )
	begin: proc_reset
		if ( rst )
		begin
			rd_valid_r <= 1'b0;
		end
		else
		begin
			// rd_valid_next = won't read garbage
			rd_valid_r <= rd_valid_next && rd_in_range;
		end
	end: proc_reset

	always_ff @ ( posedge clk )
	begin
		safe_rd_addr_r <= i_safe_rd_addr;
	end

	always_comb
	begin
		wr_ready = 1'b0;
		rd_valid_next = 1'b0;

		case ( mode )

		READ_BEFORE_WRITE:
		begin
			rd_valid_next = 1'b1;

			if ( safe_rd_addr_r > i_safe_wr_addr )
			begin
				wr_ready = 1'b1;
			end
		end

		WRITE_BEFORE_READ:
		begin
			wr_ready = 1'b1;

			if ( i_safe_wr_addr > i_safe_rd_addr )
			begin
				rd_valid_next = 1'b1;
			end
		end

		endcase		
	end

endmodule: spad

