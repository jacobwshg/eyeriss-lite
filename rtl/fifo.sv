
module fifo #(
	parameter int DWIDTH = 16,
	parameter int DEPTH =  8
)
(
	input  logic clk,
	input  logic rst,

	input  logic i_wr_en,
	input  logic [ DWIDTH-1:0 ] i_data,
	output logic o_full,

	input  logic i_rd_en,
	output logic [ DWIDTH-1:0 ] o_data,
	output logic o_empty
);

	localparam int ADDR_WIDTH = $clog2( DEPTH );
	logic [ DEPTH-1:0 ] [ DWIDTH-1:0 ] mem;

	logic [ ADDR_WIDTH:0 ] wr_addr_r, wr_addr_next;
	logic [ ADDR_WIDTH:0 ] rd_addr_r, rd_addr_next;
	logic full_next, full_r;
	logic empty_next, empty_r;

	assign wr_addr_next = wr_addr_r + ( ( !full_r && i_wr_en ) ? 1'h1 : 1'h0 );
	assign full_next = (
		wr_addr_next[ ADDR_WIDTH:0 ] ===
		{ ~rd_addr_r[ ADDR_WIDTH ], rd_addr_r[ ADDR_WIDTH-1:0 ] }
	);
	assign rd_addr_next = rd_addr_r + ( ( !empty_r && i_rd_en ) ? 1'h1 : 1'h0 );
	assign empty_next = ( rd_addr_next === wr_addr_r );

	assign o_data = mem[ rd_addr_r[ ADDR_WIDTH-1:0 ] ];
	assign o_full = full_r;
	assign o_empty = empty_r;

	always_ff @ ( posedge clk )
	begin: proc_wr_ctrl
		if ( rst )
		begin
			wr_addr_r <= 'h0;
			full_r    <= 1'b0;
		end
		else
		begin
			wr_addr_r <= wr_addr_next;
			full_r    <= full_next;
		end
	end: proc_wr_ctrl

	always_ff @ ( posedge clk )
	begin: proc_write
		if ( !full_r && i_wr_en )
		begin
			mem[ wr_addr_r[ ADDR_WIDTH-1:0 ] ] <= i_data;
		end
	end: proc_write

	always_ff @ ( posedge clk )
	begin: proc_rd_ctrl
		if ( rst )
		begin
			rd_addr_r <= 'h0;
			empty_r   <= 1'b1;
		end
		else
		begin
			rd_addr_r <= rd_addr_next;
			empty_r   <= empty_next; 
		end
	end: proc_rd_ctrl

endmodule

