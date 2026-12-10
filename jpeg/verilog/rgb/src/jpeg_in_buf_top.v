module jpeg_in_buf_top #(
    parameter IMG_H = 1024,
    parameter IMG_W = 8   ,
    parameter YUV   = "YUV444"  
) (
    input                           clk              ,
    input                           rst              ,

    input [$clog2(IMG_H) - 1 : 0]   cfg_img_h        ,
    input [$clog2(IMG_W) - 1 : 0]   cfg_img_w        ,
    input                           jpeg_start       ,

    input [31:0]                    s_data           ,
    input                           s_data_valid     ,
    input                           s_data_last      ,
    output                          s_data_ready     ,

    output [63:0]                   m_data           ,
    output                          m_data_valid     ,
    output                          m_data_last      ,
    output [1:0]                    m_data_user      
);

wire [31:0]                   ping_s_data      ;
wire                          ping_s_data_valid;
wire                          ping_s_data_last ;
wire                          ping_s_data_ready;
wire                          ping_s_data_done ;
 
wire [31:0]                   pang_s_data      ;
wire                          pang_s_data_valid;
wire                          pang_s_data_last ;
wire                          pang_s_data_ready;
wire                          pang_s_data_done ;
 
wire [63:0]                   ping_m_data      ;
wire                          ping_m_data_valid;
wire                          ping_m_data_last ;
wire [1:0]                    ping_m_data_user ;
wire                          ping_m_data_end  ;
wire                          ping_m_data_req  ;

wire [63:0]                   pang_m_data      ;
wire                          pang_m_data_valid;
wire                          pang_m_data_last ;
wire [1:0]                    pang_m_data_user ;
wire                          pang_m_data_end  ;
wire                          pang_m_data_req  ;

jpeg_in_buf_ctrl #(
    .IMG_H (IMG_H),
    .IMG_W (IMG_W)
) jpeg_in_buf_ctrl_inst (
    .clk               (clk              ),
    .rst               (rst              ),

    .cfg_img_h         (cfg_img_h        ),
    .cfg_img_w         (cfg_img_w        ),
    .jpeg_start        (jpeg_start       ),

    .s_data            (s_data           ),
    .s_data_valid      (s_data_valid     ),
    .s_data_last       (s_data_last      ),
    .s_data_ready      (s_data_ready     ),

    .m_data            (m_data           ),
    .m_data_valid      (m_data_valid     ),
    .m_data_last       (m_data_last      ),
    .m_data_user       (m_data_user      ),

    .ping_s_data       (ping_s_data      ),
    .ping_s_data_valid (ping_s_data_valid),
    .ping_s_data_last  (ping_s_data_last ),
    .ping_s_data_ready (ping_s_data_ready),
    .ping_s_data_done  (ping_s_data_done ),

    .pang_s_data       (pang_s_data      ),
    .pang_s_data_valid (pang_s_data_valid),
    .pang_s_data_last  (pang_s_data_last ),
    .pang_s_data_ready (pang_s_data_ready),
    .pang_s_data_done  (pang_s_data_done ),

    .ping_m_data       (ping_m_data      ),
    .ping_m_data_valid (ping_m_data_valid),
    .ping_m_data_last  (ping_m_data_last ),
    .ping_m_data_user  (ping_m_data_user ),
    .ping_m_data_end   (ping_m_data_end  ),
    .ping_m_data_req   (ping_m_data_req  ),

    .pang_m_data       (pang_m_data      ),
    .pang_m_data_valid (pang_m_data_valid),
    .pang_m_data_last  (pang_m_data_last ),
    .pang_m_data_user  (pang_m_data_user ),
    .pang_m_data_end   (pang_m_data_end  ),
    .pang_m_data_req   (pang_m_data_req  )
);

generate
    if(YUV == "YUV422")begin : LABEL_YUV422
        jpeg_in_buf_yuv422 #(
            .IMG_H (IMG_H),
            .IMG_W (IMG_W)
        ) jpeg_in_buf_ping (
            .clk          (clk              ),
            .rst          (rst              ),
        
            .s_data       (ping_s_data      ),
            .s_data_valid (ping_s_data_valid),
            .s_data_last  (ping_s_data_last ),
            .s_data_ready (ping_s_data_ready),
            .s_data_done  (ping_s_data_done ),
        
            .m_data       (ping_m_data      ),
            .m_data_valid (ping_m_data_valid),
            .m_data_last  (ping_m_data_last ),
            .m_data_user  (ping_m_data_user ),
            .m_data_end   (ping_m_data_end  ),
            .m_data_req   (ping_m_data_req  )
        );
        
        jpeg_in_buf_yuv422 #(
            .IMG_H (IMG_H),
            .IMG_W (IMG_W)
        ) jpeg_in_buf_pang (
            .clk          (clk              ),
            .rst          (rst              ),
        
            .s_data       (pang_s_data      ),
            .s_data_valid (pang_s_data_valid),
            .s_data_last  (pang_s_data_last ),
            .s_data_ready (pang_s_data_ready),
            .s_data_done  (pang_s_data_done ),
        
            .m_data       (pang_m_data      ),
            .m_data_valid (pang_m_data_valid),
            .m_data_last  (pang_m_data_last ),
            .m_data_user  (pang_m_data_user ),
            .m_data_end   (pang_m_data_end  ),
            .m_data_req   (pang_m_data_req  )
        );
    end
    else begin : LABEL_YUV444
        jpeg_in_buf_yuv444 #(
            .IMG_H (IMG_H),
            .IMG_W (IMG_W)
        ) jpeg_in_buf_ping (
            .clk          (clk              ),
            .rst          (rst              ),
        
            .s_data       (ping_s_data      ),
            .s_data_valid (ping_s_data_valid),
            .s_data_last  (ping_s_data_last ),
            .s_data_ready (ping_s_data_ready),
            .s_data_done  (ping_s_data_done ),
        
            .m_data       (ping_m_data      ),
            .m_data_valid (ping_m_data_valid),
            .m_data_last  (ping_m_data_last ),
            .m_data_user  (ping_m_data_user ),
            .m_data_end   (ping_m_data_end  ),
            .m_data_req   (ping_m_data_req  )
        );
        
        jpeg_in_buf_yuv444 #(
            .IMG_H (IMG_H),
            .IMG_W (IMG_W)
        ) jpeg_in_buf_pang (
            .clk          (clk              ),
            .rst          (rst              ),
        
            .s_data       (pang_s_data      ),
            .s_data_valid (pang_s_data_valid),
            .s_data_last  (pang_s_data_last ),
            .s_data_ready (pang_s_data_ready),
            .s_data_done  (pang_s_data_done ),
        
            .m_data       (pang_m_data      ),
            .m_data_valid (pang_m_data_valid),
            .m_data_last  (pang_m_data_last ),
            .m_data_user  (pang_m_data_user ),
            .m_data_end   (pang_m_data_end  ),
            .m_data_req   (pang_m_data_req  )
        );
    end
endgenerate
    
endmodule