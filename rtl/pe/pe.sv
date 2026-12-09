
module pe
#(
    parameter logic [7:0] PE_ROW_ID = 3,
    parameter logic [7:0] PE_NUM_COLS = 4,
    parameter logic [7:0] PE_COL_ID = 3,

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

    parameter logic IS_TOP_PE = 1'b0,
    parameter logic IS_BOTTOM_PE = 1'b0,

    parameter int IACT_SPAD_SIZE = (1 << IACT_COL_ID_WIDTH),
    parameter int WEIGHT_SPAD_SIZE = (1 << WEIGHT_COL_ID_WIDTH),
    parameter int PSUM_SPAD_SIZE = (1 << PSUM_COL_ID_WIDTH)
)
(
    input logic clk,
    input logic rst,

    /* Configured at init */
    output logic o_cfg_ready,
    input logic i_cfg_valid,
    input logic [IACT_COL_ID_WIDTH-1:0] i_cfg_max_ifmap_col_id,
    input logic [WEIGHT_COL_ID_WIDTH-1:0] i_cfg_max_filter_col_id,
    input logic [PSUM_COL_ID_WIDTH-1:0] i_cfg_max_ofmap_col_id,
    input logic [IACT_ROW_ID_WIDTH-1:0] i_cfg_max_ifmap_initial_row_id,
    input logic [WEIGHT_ROW_ID_WIDTH-1:0] i_cfg_max_filter_row_id,

    /* To GLB bus */
    output logic o_iact_ready,

    /* From GLB bus, multicast */
    input logic i_iact_valid,
    input logic [IACT_PKT_WIDTH-1:0] i_iact_pkt,

    /* To left PE; if leftmost, to GLB */
    output logic o_weight_ready,

    /* From left PE; if leftmost, from GLB */
    input logic i_weight_valid,
    input logic [WEIGHT_PKT_WIDTH-1:0] i_weight_pkt,

    /* From right PE */
    input logic i_weight_ready,

    /* To right PE */
    output logic o_weight_valid,
    output logic [WEIGHT_PKT_WIDTH-1:0] o_weight_pkt,

    /* From GLB bus */
    input logic i_psum_ready,

    /* To GLB bus */
    output logic o_psum_valid,
    output logic [PSUM_PKT_WIDTH-1:0] o_psum_pkt
);

    // ------------------------------------------------------------
    // Internal control signals
    // ------------------------------------------------------------

    /* Weight spad */
    logic spad_weight_set_read_before_write;
    logic spad_weight_wr_ready;
    logic spad_weight_wr_valid;
    logic [WEIGHT_COL_ID_WIDTH:0] safe_spad_weight_wr_addr;
    logic [DWIDTH-1:0] spad_weight_wr_data;

    logic [WEIGHT_COL_ID_WIDTH:0] safe_spad_weight_rd_addr;
    logic spad_weight_rd_valid;
    logic [WEIGHT_COL_ID_WIDTH-1:0] spad_weight_rd_addr;
    logic [DWIDTH-1:0] spad_weight_rd_data;

    /* Iact spad */
    logic spad_iact_wr_en;
    logic [IACT_COL_ID_WIDTH-1:0] spad_iact_wr_addr;
    logic [DWIDTH-1:0] spad_iact_wr_data;

    logic spad_iact_rd_en;
    logic [IACT_COL_ID_WIDTH-1:0] spad_iact_rd_addr;
    logic [DWIDTH-1:0] spad_iact_rd_data;

    /* Psum spad */
    logic spad_psum_rd_en;
    logic [PSUM_COL_ID_WIDTH-1:0] spad_psum_rd_addr;
    logic [DWIDTH-1:0] spad_psum_rd_data;

    /* Psum read interface from core */
    logic core_psum_rd_en;
    logic [PSUM_COL_ID_WIDTH-1:0] core_psum_rd_addr;

    /* Psum write interface from core */
    logic [PSUM_COL_ID_WIDTH-1:0] core_psum_wr_addr;
    logic core_psum_wr_en;
    logic [DWIDTH-1:0] core_psum_wr_data;

    /* Compute state */
    logic compute_state;

    /* Core control */
    logic core_rst;
    logic core_en;
    logic core_valid;
    logic [PSUM_COL_ID_WIDTH-1:0] core_psum_col_id;
    logic [DWIDTH-1:0] core_weight;
    logic [DWIDTH-1:0] core_iact;
    logic core_is_initial_row;
    logic core_wnd_begin;
    logic core_wnd_end;
    logic core_row_end;
    logic core_row_done;

    // ------------------------------------------------------------
    // Psum read interface selection
    // ------------------------------------------------------------

    assign spad_psum_rd_en =
        compute_state ? core_psum_rd_en : ctrl_psum_rd_en;

    assign spad_psum_rd_addr =
        compute_state ? core_psum_rd_addr : ctrl_psum_rd_addr;

    // ------------------------------------------------------------
    // Iact scratchpad (bare RAM)
    // ------------------------------------------------------------

    ram #(
        .DWIDTH (DWIDTH),
        .SIZE   (IACT_SPAD_SIZE)
    ) spad_iact (
        .clk       (clk),

        .i_wr_en   (spad_iact_wr_en),
        .i_wr_addr (spad_iact_wr_addr),
        .i_wr_data (spad_iact_wr_data),

        .i_rd_en   (spad_iact_rd_en),
        .i_rd_addr (spad_iact_rd_addr),
        .o_rd_data (spad_iact_rd_data)
    );

    // ------------------------------------------------------------
    // Weight scratchpad
    // ------------------------------------------------------------

    spad #(
        .DWIDTH (DWIDTH),
        .SIZE   (WEIGHT_SPAD_SIZE)
    ) spad_weight (
        .clk                       (clk),
        .rst                       (rst),

        .i_set_read_before_write   (spad_weight_set_read_before_write),

        .o_wr_ready                (spad_weight_wr_ready),
        .i_wr_valid                (spad_weight_wr_valid),
        .i_safe_wr_addr            (safe_spad_weight_wr_addr),
        .i_wr_data                 (spad_weight_wr_data),

        .i_safe_rd_addr            (safe_spad_weight_rd_addr),

        .o_rd_valid                (spad_weight_rd_valid),
        .o_rd_addr                 (spad_weight_rd_addr),
        .o_rd_data                 (spad_weight_rd_data)
    );

    // ------------------------------------------------------------
    // Psum scratchpad (bare RAM)
    // ------------------------------------------------------------

    ram #(
        .DWIDTH (DWIDTH),
        .SIZE   (PSUM_SPAD_SIZE)
    ) spad_psum (
        .clk       (clk),

        .i_wr_en   (core_psum_wr_en),
        .i_wr_addr (core_psum_wr_addr),
        .i_wr_data (core_psum_wr_data),

        .i_rd_en   (spad_psum_rd_en),
        .i_rd_addr (spad_psum_rd_addr),
        .o_rd_data (spad_psum_rd_data)
    );

    // ------------------------------------------------------------
    // PE core
    // ------------------------------------------------------------

    pe_core #(
        .DWIDTH             (DWIDTH),
        .PSUM_COL_ID_WIDTH  (PSUM_COL_ID_WIDTH)
    ) core (
        .clk                (clk),

        /* From ctrl */
        .rst                (core_rst),
        .en                 (core_en),
        .i_valid            (core_valid),
        .i_psum_col_id      (core_psum_col_id),
        .i_iact             (core_iact),
        .i_weight           (core_weight),
        .i_is_initial_row   (core_is_initial_row),
        .i_wnd_begin        (core_wnd_begin),
        .i_wnd_end          (core_wnd_end),
        .i_row_end          (core_row_end),
        .o_row_done         (core_row_done),

        /* Psum read interface */
        .o_psum_rd_addr     (core_psum_rd_addr),
        .o_psum_rd_en       (core_psum_rd_en),
        .i_psum             (spad_psum_rd_data),

        /* Psum write interface */
        .o_psum_wr_addr     (core_psum_wr_addr),
        .o_psum_wr_en       (core_psum_wr_en),
        .o_psum             (core_psum_wr_data)
    );

    // ------------------------------------------------------------
    // PE controller
    // ------------------------------------------------------------

    // Controller psum read signals are kept separate from the
    // selected psum RAM read interface.
    logic ctrl_psum_rd_en;
    logic [PSUM_COL_ID_WIDTH-1:0] ctrl_psum_rd_addr;

    pe_ctrl #(
        .PE_ROW_ID              (PE_ROW_ID),
        .PE_NUM_COLS            (PE_NUM_COLS),
        .PE_COL_ID              (PE_COL_ID),

        .DWIDTH                 (DWIDTH),

        .WEIGHT_ROW_ID_WIDTH    (WEIGHT_ROW_ID_WIDTH),
        .WEIGHT_COL_ID_WIDTH    (WEIGHT_COL_ID_WIDTH),
        .WEIGHT_PKT_WIDTH       (WEIGHT_PKT_WIDTH),

        .IACT_ROW_ID_WIDTH      (IACT_ROW_ID_WIDTH),
        .IACT_COL_ID_WIDTH      (IACT_COL_ID_WIDTH),
        .IACT_PKT_WIDTH         (IACT_PKT_WIDTH),

        .PSUM_ROW_ID_WIDTH      (PSUM_ROW_ID_WIDTH),
        .PSUM_COL_ID_WIDTH      (PSUM_COL_ID_WIDTH),
        .PSUM_PKT_WIDTH         (PSUM_PKT_WIDTH),

        .IS_TOP_PE              (IS_TOP_PE),
        .IS_BOTTOM_PE           (IS_BOTTOM_PE)
    ) ctrl (
        .clk                            (clk),
        .rst                            (rst),

        /* Configuration */
        .o_cfg_ready                    (o_cfg_ready),
        .i_cfg_valid                    (i_cfg_valid),
        .i_cfg_max_ifmap_col_id         (i_cfg_max_ifmap_col_id),
        .i_cfg_max_filter_col_id        (i_cfg_max_filter_col_id),
        .i_cfg_max_ofmap_col_id         (i_cfg_max_ofmap_col_id),
        .i_cfg_max_ifmap_initial_row_id (i_cfg_max_ifmap_initial_row_id),
        .i_cfg_max_filter_row_id        (i_cfg_max_filter_row_id),

        /* GLB iact */
        .o_iact_ready                   (o_iact_ready),
        .i_iact_valid                   (i_iact_valid),
        .i_iact_pkt                     (i_iact_pkt),

        /* Left PE / GLB weight */
        .o_weight_ready                 (o_weight_ready),
        .i_weight_valid                 (i_weight_valid),
        .i_weight_pkt                   (i_weight_pkt),

        /* Right PE weight */
        .i_weight_ready                 (i_weight_ready),
        .o_weight_valid                 (o_weight_valid),
        .o_weight_pkt                   (o_weight_pkt),

        /* GLB psum */
        .i_psum_ready                   (i_psum_ready),
        .o_psum_valid                   (o_psum_valid),
        .o_psum_pkt                     (o_psum_pkt),

        /* Weight spad */
        .o_spad_weight_set_read_before_write
                                        (spad_weight_set_read_before_write),
        .i_spad_weight_wr_ready         (spad_weight_wr_ready),
        .o_spad_weight_wr_valid         (spad_weight_wr_valid),
        .o_safe_spad_weight_wr_addr     (safe_spad_weight_wr_addr),
        .o_spad_weight                  (spad_weight_wr_data),

        .o_safe_spad_weight_rd_addr     (safe_spad_weight_rd_addr),
        .i_spad_weight_rd_valid         (spad_weight_rd_valid),
        .i_spad_weight_col_id           (spad_weight_rd_addr),
        .i_spad_weight                  (spad_weight_rd_data),

        /* Iact spad */
        .o_spad_iact_wr_en              (spad_iact_wr_en),
        .o_spad_iact_wr_addr            (spad_iact_wr_addr),
        .o_spad_iact                    (spad_iact_wr_data),

        .o_spad_iact_rd_en              (spad_iact_rd_en),
        .o_spad_iact_rd_addr            (spad_iact_rd_addr),
        .i_spad_iact                    (spad_iact_rd_data),

        /* Psum spad */
        .o_spad_psum_rd_en              (ctrl_psum_rd_en),
        .o_spad_psum_rd_addr            (ctrl_psum_rd_addr),
        .i_spad_psum                    (spad_psum_rd_data),

        .o_compute_state                (compute_state),

        /* Core interface */
        .o_core_rst                     (core_rst),
        .o_core_en                      (core_en),
        .o_core_valid                   (core_valid),
        .o_core_psum_col_id             (core_psum_col_id),
        .o_core_weight                  (core_weight),
        .o_core_iact                    (core_iact),
        .o_core_is_initial_row          (core_is_initial_row),
        .o_core_wnd_begin               (core_wnd_begin),
        .o_core_wnd_end                 (core_wnd_end),
        .o_core_row_end                 (core_row_end),
        .i_core_row_done                (core_row_done)
    );

endmodule

