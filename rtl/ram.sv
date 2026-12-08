
module ram
#(
	parameter int DWIDTH = 16,
	parameter int SIZE = 32,
	parameter int ADDR_WIDTH = $clog2( SIZE )
)(
	input  logic clk,

	input  logic i_wr_en,
	input  logic [ ADDR_WIDTH-1:0 ] i_wr_addr,
	input  logic [ DWIDTH-1:0 ]     i_wr_data,

	input  logic i_rd_en,
	input  logic [ ADDR_WIDTH-1:0 ] i_rd_addr,
	output logic [ DWIDTH-1:0 ]     o_rd_data
);

	logic [ DWIDTH-1:0 ] mem [ 0:SIZE-1 ];

	logic [ ADDR_WIDTH-1:0 ] rd_addr_r;

	always_ff @ ( posedge clk )
	begin
		if ( i_wr_en )
		begin
			mem[ i_wr_addr ] <= i_wr_data;
		end

		if ( i_rd_en )
		begin
			rd_addr_r <= i_rd_addr;
		end
	end

	assign o_rd_data = mem[ rd_addr_r ];

endmodule: ram

