`timescale 1ns/1ps
module tb_top (
    
);
logic clk;
logic rst;

parameter MAX_IMG_H        = 1080;
parameter MAX_IMG_W        = 1920;
parameter YUV              = "YUV444"; //YUV444, YUV422
parameter QUANT_LUM_PATH   = "E:/jpeg/jpeg_ku5p/user/src/jpeg/common/quantLumMatrix.mem";
parameter DIV_LUM_PATH     = "E:/jpeg/jpeg_ku5p/user/src/jpeg/common/divLumMatrix.mem"  ;
parameter QUANT_CHROM_PATH = "E:/jpeg/jpeg_ku5p/user/src/jpeg/common/quantChromMatrix.mem";
parameter DIV_CHROM_PATH   = "E:/jpeg/jpeg_ku5p/user/src/jpeg/common/divChromMatrix.mem"  ;

logic [15:0]   cfg_img_h    = 1080  ;
logic [15:0]   cfg_img_w    = 1920 ;
logic [6:0]    cfg_quality  = 10   ;
logic          jpeg_start   = 0    ;
logic [31:0]   s_data         ;
logic          s_data_valid   ;
logic          s_data_last    ;
logic          s_data_ready   ;
logic  [63:0]  m_data         ;
logic  [ 7:0]  m_data_keep    ;
logic          m_data_valid   ;
logic          m_data_last    ;

initial begin
    clk = 1'b0;
    forever begin
        clk = #5 !clk;
    end
end

initial begin
    rst = 1'b1;
    #500
    rst = 1'b0;
end
integer fp_read;
string jpeg_path_pre = "E:/python_image_sim/pythonProject/jpeg/img/butterfly";
string jpeg_path;
integer quality_i;
 initial begin
     load_img("E:/python_image_sim/pythonProject/jpeg/img/butterfly.bmp");
     for (quality_i = 5; quality_i <= 100; quality_i = quality_i + 5) begin
         do_sim(quality_i);
     end
     $fclose(fp_read);
     $finish;
 end

//initial begin
//    load_img("E:/python_image_sim/pythonProject/jpeg/img/dut_img.bmp");
//    do_sim(50);
//    $finish;
//end

jpeg_top #(
    .MAX_IMG_H        (MAX_IMG_H       ),
    .MAX_IMG_W        (MAX_IMG_W       ),
    .YUV              (YUV             ),
    .QUANT_LUM_PATH   (QUANT_LUM_PATH  ),
    .DIV_LUM_PATH     (DIV_LUM_PATH    ),
    .QUANT_CHROM_PATH (QUANT_CHROM_PATH),
    .DIV_CHROM_PATH   (DIV_CHROM_PATH  )
) jpeg_top_inst (
    .clk              (clk              ),
    .rst              (rst              ),

    .cfg_img_h        (cfg_img_h        ),
    .cfg_img_w        (cfg_img_w        ),
    .cfg_quality      (cfg_quality      ), 
    .jpeg_start       (jpeg_start       ),

    .s_data           (s_data           ),
    .s_data_valid     (s_data_valid     ),
    .s_data_last      (s_data_last      ),
    .s_data_ready     (s_data_ready     ),

    .m_data           (m_data           ),
    .m_data_keep      (m_data_keep      ),
    .m_data_valid     (m_data_valid     ),
    .m_data_last      (m_data_last      )
);


bit [7:0] mem [0:MAX_IMG_W * 4- 1];
bit [7:0] file_header [53:0];
integer head_len;
integer file_len;
integer row_cnt = 0;
logic [31:0] row_num;
logic [31:0] col_num;
integer col_cnt = 0;
logic [31:0] row_size;
integer pix_index = 0;

task automatic load_img;
    input string img_path;  
    fp_read = $fopen(img_path, "rb");
    if(fp_read == 0)begin
        $display("Filed to open %s", img_path);
        $finish;
    end
    repeat(20) @(posedge clk);
    head_len = $fread(file_header, fp_read);
    // file_len = $fread(mem, fp_read);
    // $display("file len %d", file_len);
    repeat(20) @(posedge clk);
    
    repeat(20) @(posedge clk);
    row_num <= {file_header[25], file_header[24], file_header[23], file_header[22]};
    col_num <= {file_header[21], file_header[20], file_header[19], file_header[18]};
    @(posedge clk);
    row_size <= (col_num * 2'd3 + 2'd3) / 3'd4 * 3'd4;
    col_cnt  <= 0;
    row_cnt  <= 0;
    @(posedge clk);
    file_len <= row_size * row_num;
    @(posedge clk);
endtask
integer mem_index;
task automatic read_bmp_rgb;
    
    s_data_valid <= 1'b0;   
    s_data_last  <= 1'b0;
    @(posedge clk);
    
    for (row_cnt = 0; row_cnt < row_num; row_cnt++) begin
        s_data_valid <= 1'b0;
        s_data_last  <= 1'b0;
        pix_index = file_len - row_size * (row_cnt + 32'd1);
        $fseek(fp_read, pix_index + head_len, 0);
        $fread(mem, fp_read, 0, row_size);
        mem_index <= 0;
        @(posedge clk);
        for (col_cnt = 0; col_cnt < col_num; col_cnt++) begin 
            s_data_valid <= 1'b1;
            if(col_cnt == col_num - 1)
                s_data_last <= 1'b1;
            mem_index <= mem_index + 3;
            s_data <= {8'd0, mem[mem_index + 2], mem[mem_index + 1], mem[mem_index]}; //{0, r g b};
            do @(posedge clk); while (!s_data_ready);
        end
    end
    s_data_valid = 1'b0;   
    s_data_last  = 1'b0;
endtask

function automatic void write_8_bytes(integer fp, logic [63:0] data);
    for (int i = 0; i < 8; i++)
        $fwrite(fp, "%c", data[i*8 +: 8]);
endfunction

task automatic save_jpeg;
    input string img_path;
    integer fp;
    fp = $fopen(img_path,"wb");
    if(fp == 0)begin
        $display("error : cannot open %s", img_path);
        $stop;
    end
    while (m_data_last !== 1'b1) begin
        if(m_data_valid)begin
            write_8_bytes(fp, m_data);
        end
        @(posedge clk );
    end
    if(m_data_valid)begin
        write_8_bytes(fp, m_data);
    end
    @(posedge clk );
    $fclose(fp);
endtask

task automatic do_sim;
    input [6:0] quality;
    jpeg_start   = 1'b0   ;
    cfg_quality  = quality;
    jpeg_path = $sformatf("%s_%0d.jpeg", jpeg_path_pre, quality);
    #700
    jpeg_start   = 1'b1 ;
    #10
    jpeg_start   = 1'b0 ;
    fork
        read_bmp_rgb();
        save_jpeg(jpeg_path);
    join 
endtask

endmodule