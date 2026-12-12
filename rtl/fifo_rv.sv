
module fifo #(
	parameter int DWIDTH = 16,
	parameter int DEPTH = 16
)
(
	input  logic clk,
	input  logic rst,

	output logic o_ready,
	input  logic i_valid,
	input  logic [ DWIDTH-1:0 ] i_data,

	input  logic i_ready,
	output logic o_valid,
	output logic [ DWIDTH-1:0 ] o_data
);

	localparam int ADDR_WIDTH = $clog2( DEPTH );

	logic [ DEPTH-1:0 ] [ DWIDTH-1:0 ] mem;

	logic full_r;
	logic full_next;
	logic empty_r;
	logic empty_next;

	logic [ ADDR_WIDTH:0 ] wr_addr_r;
	logic [ ADDR_WIDTH:0 ] wr_addr_next;
	logic [ ADDR_WIDTH:0 ] rd_addr_r;
	logic [ ADDR_WIDTH:0 ] rd_addr_next;

	logic ready;
	logic valid;

	assign ready = !full_r;
	assign valid = !empty_r;

	assign rd_addr_next = rd_addr_r + ( ( valid && i_ready ) ? 1'h1 : 1'h0 );
	assign empty_next = ( rd_addr_next === wr_addr_r );

	assign wr_addr_next = wr_addr_r + ( ( ready && i_valid ) ? 1'h1 : 1'h0 );
	assign full_next = (
		wr_addr_next[ ADDR_WIDTH:0 ] ===
		{ ~rd_addr_r[ ADDR_WIDTH ], rd_addr_r[ ADDR_WIDTH-1:0 ] }
	);

	assign o_data = mem[ rd_addr_r[ ADDR_WIDTH-1:0 ] ];
	assign o_ready = ready;
	assign o_valid = valid;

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
	end:   proc_wr_ctrl

	always_ff @ ( posedge clk )
	begin: proc_write
		if ( ready && i_valid )
		begin
			mem[ wr_addr_r[ ADDR_WIDTH-1:0 ] ] <= i_data;
		end
	end:   proc_write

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
	end:   proc_rd_ctrl

endmodule: fifo

