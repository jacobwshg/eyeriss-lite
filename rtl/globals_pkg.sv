
package globals_pkg;

	parameter int PE_ARRAY_NUM_ROWS = 4;
	parameter int PE_ARRAY_NUM_COLS = 4;

	parameter int FILTER_MAX_NUM_ROWS = 5;
	parameter int FILTER_MAX_NUM_COLS = 5;

	parameter int OFMAP_MAX_NUM_ROWS = PE_ARRAY_NUM_ROWS * PE_ARRAY_NUM_COLS;
	parameter int OFMAP_MAX_NUM_COLS = OFMAP_MAX_NUM_ROWS;

	parameter int IFMAP_MAX_NUM_ROWS = FILTER_MAX_NUM_ROWS + OFMAP_MAX_NUM_ROWS - 1;
	parameter int IFMAP_MAX_NUM_COLS = IFMAP_MAX_NUM_ROWS;

	parameter int GLB_NUM_IFMAP_ROWS_PER_BANK = PE_ARRAY_NUM_COLS;
	// the rightmost column of PEs need access to higher ifmap rows
	parameter int IFMAP_BANK_MUX_CNT = 
		(
			PE_ARRAY_NUM_COLS - 1 + // Ifmap rows not used by non-rightmost PEs
			FILTER_MAX_NUM_ROWS +   // Ifmap rows used by rightmost PE
			( GLB_NUM_IFMAP_ROWS_PER_BANK - 1 ) // round up
		) / GLB_NUM_IFMAP_ROWS_PER_BANK;

	parameter int 

endpackage: globals_pkg

