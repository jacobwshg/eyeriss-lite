
module skidbuf
#(
	parameter DWIDTH = 16
)(
	input  logic clk,
	input  logic rst,

	// Upstream ( producer )
	input  logic i_valid,
	input  logic [ DWIDTH-1:0 ] i_data,
	output logic o_ready,

	// Downstream ( consumer )
	input  logic i_ready,
	output logic [ DWIDTH-1:0 ] o_data,
	output logic o_valid
);

	typedef enum logic [ 2:0 ]
	{
		S_EMPTY, S_HALF_FULL, S_FULL
	} fsm_state_t;

	fsm_state_t
		//fsm_state,
		fsm_state_r;

	logic [ DWIDTH-1:0 ] main_r, skid_r;
	logic valid, ready;

	assign o_data  = main_r;
	assign o_valid = valid;
	assign o_ready = ready;

	assign valid = ( fsm_state_r !== S_EMPTY );
	assign ready = ( fsm_state_r !== S_FULL );

	always_ff @ ( posedge clk )
	if ( rst )
	begin
		fsm_state_r <= S_EMPTY;
		//main_r <= 'h0;
		//skid_r <= 'h0;
	end
	else
	begin
		case ( fsm_state_r )
			S_EMPTY:
			begin
				if ( i_valid )
				begin
					main_r <= i_data;
					fsm_state_r <= S_HALF_FULL;	
				end
			end

			S_HALF_FULL:
			begin
				if ( i_valid && i_ready )
				begin
					main_r <= i_data;
				end
				else if ( i_valid && !i_ready )
				begin
					skid_r <= i_data;
					fsm_state_r <= S_FULL;
				end
				else if ( i_ready && !i_valid )
				begin
					fsm_state_r <= S_EMPTY;
				end
			end

			S_FULL:
			begin
				if ( i_ready )
				begin
					main_r <= skid_r;
					fsm_state_r <= S_HALF_FULL;
				end
			end

			default:
			begin
				fsm_state_r <= S_EMPTY;
			end
		endcase
	end

endmodule: skidbuf

