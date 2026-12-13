 module jpeg_in_buf_yuv422 #(
    parameter IMG_H = 1024,
    parameter IMG_W = 8   
) (
    input                           clk         ,
    input                           rst         ,

    input [31:0]                    s_data      ,
    input                           s_data_valid,
    input                           s_data_last ,
    output                          s_data_ready,
    input                           s_data_done ,

    output [63:0]                   m_data      ,
    output                          m_data_valid,
    output                          m_data_last ,
    output [1:0]                    m_data_user , //0->Y, 1->cb, 2->cr
    output                          m_data_end  ,
    input                           m_data_req  
);

/*
Y =0.299R+0.587G+0.114B
Cb=−0.168736R−0.331264G+0.5B+128
Cr=0.5R−0.418688G−0.081312B+128

Y =19595R+38470G+7471B
Cb=-11058R-21710G+32768B+8388608
Cr=32768R-27439G-5329B+8388608
*/

genvar i;
localparam DP   = IMG_W;
localparam DP_W = $clog2(DP);

localparam IDLE    = 4'b0001;
localparam WRITE   = 4'b0010;
localparam WAIT    = 4'b0100;
localparam READ    = 4'b1000;


reg [3:0] curr_state;
reg [3:0] next_state;

reg [23:0] pipe0_1 [6:0];
reg [9:0]  pipe0_2 [1:0];
reg [24:0] pipe1_1 [2:0];
reg [9:0]  pipe1_2 [1:0];
reg [23:0] pipe1_3;
reg [25:0] pipe2   [2:0];
reg [7:0]  pipe3   [2:0];
reg [7:0]  pipe4   [2:0];
reg [7:0]  pipe5_0      ;
reg [8:0]  pipe5_1 [1:0];
reg [7:0]  pipe6   [2:0];
reg [7:0]  pipe7        ;
reg [7:0]  s_data_valid_ff;
reg [7:0]  s_data_last_ff ; 
reg s_data_odd;
reg s_data_odd_valid;
reg s_data_odd_ff;
reg s_data_odd_valid_ff;

reg  [23 : 0]       wdata;
reg  [7:0]          wen  ;
reg  [DP_W - 1 : 0] waddr;
reg                 ren  ;
reg  [DP_W - 1 : 0] raddr;
wire [23 : 0]       rdata [7:0];
reg  [2:0]          wcnt ;
reg  [DP_W - 1 : 0] wlen ;
reg  [DP_W - 1 : 0] raddr_last;

reg [1:0] ren_ff;
reg [63:0] rdata_t [7:0];

reg [5:0] rd_cnt;
reg [5:0] rd_cnt_ff [3:0];
reg [1:0] r_time;
reg       r_time_flag;//0->y0, 1->y1,cb,cr
reg       r_time_flag_ff;
reg [1:0] r_time_ff [11:0];
reg       r_row_last;
reg [1:0] r_row_last_ff;

reg m_valid;
reg m_last ;
reg [10:0] m_valid_ff;
reg [9:0]  m_last_ff ;
reg [10:0] m_end_ff  ;
reg [9:0]  m_user_ff ;

reg [63:0] m_data_r      ;
reg        m_data_valid_r;
reg        m_data_last_r ;
reg        m_data_end_r  ;

reg s_data_ready_r;


always @(posedge clk ) begin
    if(s_data_valid)begin
        pipe0_1[0] <= 16'd19595 * s_data[23:16]; //19595R
        pipe0_1[1] <= 16'd38470 * s_data[15: 8]; //38470G
        pipe0_1[2] <= 16'd7471  * s_data[ 7: 0]; //7471B
        pipe0_1[3] <= 16'd11058 * s_data[23:16]; //11058R
        pipe0_1[4] <= 16'd21710 * s_data[15: 8]; //21710G
        pipe0_1[5] <= 16'd27439 * s_data[15: 8]; //27439G
        pipe0_1[6] <= 16'd5329  * s_data[ 7: 0]; //5329B
        pipe0_2[0] <= {1'b0, s_data[23:16]} + {8'd128, 1'b0}; //32768R + 8388608
        pipe0_2[1] <= {1'b0, s_data[ 7: 0]} + {8'd128, 1'b0}; //32768B + 8388608
    end
end

always @(posedge clk ) begin
    pipe1_1[0] <= pipe0_1[0] + pipe0_1[1];//19595R+38470G
    pipe1_1[1] <= pipe0_1[3] + pipe0_1[4];//11058R+21710G
    pipe1_1[2] <= pipe0_1[5] + pipe0_1[6];//27439G+5329B
    pipe1_2[0] <= pipe0_2[0];//32768R + 8388608
    pipe1_2[1] <= pipe0_2[1];//32768B + 8388608
    pipe1_3    <= pipe0_1[2];//7471B
end

always @(posedge clk ) begin
    pipe2[0] <= pipe1_1[0] + pipe1_3;//Y =19595R+38470G+7471B
    pipe2[1] <= $signed({1'b0, pipe0_2[1], 15'd0}) - $signed({1'b0, pipe1_1[1]});//Cb=-11058R-21710G+32768B+8388608
    pipe2[2] <= $signed({1'b0, pipe0_2[0], 15'd0}) - $signed({1'b0, pipe1_1[2]});//Cr=32768R-27439G-5329B+8388608
end

always @(posedge clk ) begin
    if(pipe2[0][25:16] >= 10'd255)begin
        pipe3[0] <= 8'd255;
    end
    else begin
        pipe3[0] <= pipe2[0][23:16] + pipe2[0][15];
    end
end

always @(posedge clk ) begin
    if(pipe2[1][25])begin
        pipe3[1] <= 8'd0;
    end
    else if(pipe2[1][24:16] >= 9'd255)begin
        pipe3[1] <= 8'd255;
    end
    else begin
        pipe3[1] <= pipe2[1][23:16] + pipe2[1][15];
    end
end

always @(posedge clk ) begin
    if(pipe2[2][25])begin
        pipe3[2] <= 8'd0;
    end
    else if(pipe2[2][24:16] >= 9'd255)begin
        pipe3[2] <= 8'd255;
    end
    else begin
        pipe3[2] <= pipe2[2][23:16] + pipe2[2][15];
    end
end

always @(posedge clk ) begin
    pipe4[0] <= pipe3[0];
    pipe4[1] <= pipe3[1];
    pipe4[2] <= pipe3[2];
    pipe5_0  <= pipe4[0];
end

always @(posedge clk ) begin
    pipe5_1[0] <= pipe4[1] + pipe3[1];
    pipe5_1[1] <= pipe4[2] + pipe3[2];
end

always @(posedge clk ) begin
    pipe6[0] <= pipe5_0;
    pipe6[1] <= pipe5_1[0][8:1] + pipe5_1[0][0];
    pipe6[2] <= pipe5_1[1][8:1] + pipe5_1[1][0];
end

always @(posedge clk ) begin
    pipe7 <= pipe6[2];
end

always @(posedge clk ) begin
    if(rst)begin
        s_data_valid_ff <= 8'd0;
        s_data_last_ff  <= 8'd0;
    end
    else begin
        s_data_valid_ff <= {s_data_valid_ff[6:0], s_data_valid & s_data_ready};
        s_data_last_ff  <= {s_data_last_ff [6:0], s_data_last };
    end
end

always @(posedge clk ) begin
    if(rst)begin
        curr_state <= IDLE;
    end
    else begin
        curr_state <= next_state;
    end
end

always @(*) begin
    case (curr_state)
        IDLE: begin
            next_state = WRITE;
        end
        WRITE: begin
            if((s_data_valid_ff[7] & s_data_last_ff[7] & (wcnt == 3'd0)) | s_data_done)begin
                next_state = WAIT;
            end
            else begin
                next_state =WRITE;
            end
        end 
        WAIT: begin
            if(m_data_req)begin
                next_state = READ;
            end
            else begin
                next_state = WAIT;
            end
        end
        READ: begin
            if(r_row_last)begin
                next_state = IDLE;
            end
            else begin
                next_state = READ;
            end
        end
        default: begin
            next_state = IDLE;
        end
    endcase
end

always @(posedge clk ) begin
    if(rst)begin
        s_data_ready_r <= 1'b0;
    end
    else if(curr_state == IDLE)begin
        s_data_ready_r <= 1'b1;
    end
    else if((curr_state == WRITE) && (((s_data_valid & s_data_last) && (wcnt == 3'b111)) || s_data_done))begin
        s_data_ready_r <= 1'b0;
    end
end

assign s_data_ready = s_data_ready_r;

always @(posedge clk ) begin
    if(rst)begin
        wcnt <= 3'd0;
    end
    else begin
        if((s_data_valid_ff[6] & s_data_last_ff[6] & s_data_odd) || s_data_odd_valid)begin
            wcnt <= wcnt + 1'b1;
        end
        else if(curr_state == READ)begin
            wcnt <= 3'd0;
        end
    end
end

always @(posedge clk ) begin
    if(rst)begin
        s_data_odd <= 1'b0;
    end
    else begin
        if(s_data_valid_ff[6] == 1'b1)begin
            if(s_data_last_ff[6])begin
                s_data_odd <= 1'b0;
            end
            else begin
                s_data_odd <= ~s_data_odd;
            end           
        end
    end
end

always @(posedge clk ) begin
    if(rst)begin
        s_data_odd_valid <= 1'b0;
    end
    else begin
        s_data_odd_valid <= s_data_valid_ff[6] & s_data_last_ff[6] & (!s_data_odd);
    end
end

always @(posedge clk ) begin
    if(rst)begin
        s_data_odd_ff       <= 1'b0;
        s_data_odd_valid_ff <= 1'b0;
    end
    else begin
        s_data_odd_ff       <= s_data_odd;
        s_data_odd_valid_ff <= s_data_odd_valid;
    end
end

always @(posedge clk ) begin
    if(rst)begin
        wen <= 8'b0;
    end
    else begin
        wen[0] <= ((s_data_valid_ff[6] == 1'b1) | (s_data_odd_valid == 1'b1)) & (wcnt == 3'd0);
        wen[1] <= ((s_data_valid_ff[6] == 1'b1) | (s_data_odd_valid == 1'b1)) & (wcnt == 3'd1);
        wen[2] <= ((s_data_valid_ff[6] == 1'b1) | (s_data_odd_valid == 1'b1)) & (wcnt == 3'd2);
        wen[3] <= ((s_data_valid_ff[6] == 1'b1) | (s_data_odd_valid == 1'b1)) & (wcnt == 3'd3);
        wen[4] <= ((s_data_valid_ff[6] == 1'b1) | (s_data_odd_valid == 1'b1)) & (wcnt == 3'd4);
        wen[5] <= ((s_data_valid_ff[6] == 1'b1) | (s_data_odd_valid == 1'b1)) & (wcnt == 3'd5);
        wen[6] <= ((s_data_valid_ff[6] == 1'b1) | (s_data_odd_valid == 1'b1)) & (wcnt == 3'd6);
        wen[7] <= ((s_data_valid_ff[6] == 1'b1) | (s_data_odd_valid == 1'b1)) & (wcnt == 3'd7);
    end
end

always @(posedge clk ) begin
    if(rst)begin
        waddr <= {{DP_W}{1'b0}};
    end
    else begin
        if(|wen)begin           
            if((s_data_valid_ff[7] & s_data_last_ff[7] & s_data_odd_ff) || s_data_odd_valid_ff)begin
                waddr <= {{DP_W}{1'b0}};
            end
            else begin
                waddr <= waddr + 1'b1;
            end
        end
    end
end

always @(posedge clk ) begin
    if(rst)begin
        wlen <= {{DP_W}{1'b0}};
    end
    else if((s_data_valid_ff[7] & s_data_last_ff[7] & s_data_odd_ff) || s_data_odd_valid_ff)begin
        wlen <= {waddr[(DP_W - 1) : 3], 3'b000} + ({|waddr[2:0], 3'b000});
    end
end

always @(posedge clk ) begin
    if(s_data_odd)begin
        wdata <= {pipe7   , pipe6[0]}; //{Cr, Y}
    end
    else begin
        wdata <= {pipe6[1], pipe6[0]}; //{Cb, Y}
    end   
end

always @(posedge clk ) begin
    if(rst)begin
        rd_cnt <= 6'd0;
    end
    else begin
        if(curr_state == WRITE)begin
            rd_cnt <= 6'd0;
        end
        else if(curr_state == READ)begin
            rd_cnt <= rd_cnt + 6'd1;
        end
    end
end

always @(posedge clk ) begin
    rd_cnt_ff[0] <= rd_cnt;
    rd_cnt_ff[1] <= rd_cnt_ff[0];
    rd_cnt_ff[2] <= rd_cnt_ff[1];
    rd_cnt_ff[3] <= rd_cnt_ff[2];
end

always @(posedge clk ) begin
    if(rst)begin
        ren <= 1'b0;
    end
    else begin
        if((rd_cnt >= 6'd0) && (rd_cnt <= 6'd7) && (curr_state == READ) && (r_time != 2'b11))begin
            ren <= 1'b1;
        end
        else begin
            ren <= 1'b0;
        end
    end
end

always @(posedge clk ) begin
    if(rst)begin
        raddr <= {{DP_W}{1'b0}};
    end
    else begin
        if(ren)begin
            if(r_time == 2'b00)begin
                raddr <= raddr + 1'b1;
            end
            else begin
                raddr <= raddr + 2'd2;
            end           
        end
        else if((raddr == wlen) && (&rd_cnt))begin
            raddr <= {{DP_W}{1'b0}};
        end
        else if(m_valid)begin
            raddr <= raddr_last;
        end
    end
end

always @(posedge clk ) begin
    if(rst)begin
        raddr_last <= {{DP_W}{1'b0}};
    end
    else begin
        if(rd_cnt == 6'd9)begin
            if(r_time == 2'b00)begin
                if(r_time_flag_ff == 1'b0)begin
                    raddr_last <= raddr;
                end
                else begin
                    raddr_last <= raddr - 5'd16;
                end
            end
            else if(r_time == 2'b01)begin
                raddr_last <= raddr - 4'd15;
            end
            else begin
                raddr_last <= raddr - 4'd1;
            end           
        end
    end
end

always @(posedge clk ) begin
    if(rst)begin
        r_time <= 2'd0;
    end
    else begin
        if(curr_state == WRITE)begin
            r_time <= 2'd0;
        end
        else begin
            if(&rd_cnt)begin
                if((r_time == 2'b10) || (r_time_flag == 1'b0))begin
                    r_time <= 2'd0;
                end
                else begin
                    r_time <= r_time + 2'd1;
                end                
            end
        end
    end
end

always @(posedge clk ) begin
    if(rst)begin
        r_time_flag <= 1'b0;
    end
    else begin
        if(&rd_cnt)begin
            if(r_time == 2'b10)begin
                r_time_flag <= 1'b0;
            end
            else begin
                r_time_flag <= 1'b1;
            end                
        end
    end
end

always @(posedge clk ) begin
    if(rst)begin
        r_time_flag_ff <= 1'b0;
    end
    else begin
        r_time_flag_ff <= r_time_flag;
    end
end

always @(posedge clk ) begin
    r_time_ff[0] <= r_time;
end

generate
    for (i = 0; i < 11; i = i+1) begin : LOOP_R_TIME
        always @(posedge clk ) begin
            r_time_ff[i + 1] <= r_time_ff[i];
        end
    end
endgenerate

always @(posedge clk ) begin
    if(rst)begin
        r_row_last <= 1'd0;
    end
    else begin
        if((raddr == wlen) && (rd_cnt == 6'd62) && (r_time == 2'b10))begin
            r_row_last <= 1'd1;
        end
        else begin
            r_row_last <= 1'd0;
        end
    end
end

always @(posedge clk ) begin
    if(rst)begin
        ren_ff <= 2'b0;
        r_row_last_ff <= 2'd0;
    end
    else begin
        ren_ff <= {ren_ff[0:0], ren};
        r_row_last_ff <= {r_row_last_ff[0:0], r_row_last};
    end
end

generate
    for (i = 0; i < 8; i = i+1) begin : LOOP_RD
        always @(posedge clk ) begin
            if(ren_ff[1])begin
                case (r_time_ff[0])
                    2'b00: begin
                        rdata_t[i] <= {rdata[i][7:0], rdata_t[i][63:8]};
                    end
                    2'b01: begin
                        rdata_t[i] <= {rdata[i][15:8], rdata_t[i][63:8]};
                    end
                    2'b10: begin
                        rdata_t[i] <= {rdata[i][15:8], rdata_t[i][63:8]};
                    end
                    default: begin
                        rdata_t[i] <= {rdata[i][7:0], rdata_t[i][63:8]};
                    end
                endcase
            end
        end
    end
endgenerate

always @(posedge clk ) begin
    if(rst)begin
        m_valid <= 1'b0;
    end
    else begin
        if(ren)begin
            m_valid <= 1'b1;
        end
        else if((raddr == wlen) && (&rd_cnt) && (r_time == 2'b10))begin
            m_valid <= 1'b0;
        end
    end
end

always @(posedge clk ) begin
    if(rst)begin
        m_last <= 1'b0;
    end
    else begin
        if(&rd_cnt)begin
            m_last <= 1'b1;
        end
        else begin
            m_last <= 1'b0;
        end
    end
end

always @(posedge clk ) begin
    if(rst)begin
        m_valid_ff <= 11'd0;
        m_last_ff  <= 10'd0;
        m_end_ff   <= 11'd0;
    end
    else begin
        m_valid_ff <= {m_valid_ff[9:0], m_valid};
        m_last_ff  <= {m_last_ff[8:0],  m_last };
        m_end_ff   <= {m_end_ff[9:0],   r_row_last};
    end
end

always @(posedge clk ) begin
    case (rd_cnt_ff[3])
        6'd7:begin
            m_data_r <= rdata_t[0];
        end 
        6'd15:begin
            m_data_r <= rdata_t[1];
        end
        6'd23:begin
            m_data_r <= rdata_t[2];
        end
        6'd31:begin
            m_data_r <= rdata_t[3];
        end
        6'd39:begin
            m_data_r <= rdata_t[4];
        end
        6'd47:begin
            m_data_r <= rdata_t[5];
        end
        6'd55:begin
            m_data_r <= rdata_t[6];
        end
        6'd63:begin
            m_data_r <= rdata_t[7];
        end
        default: begin
            m_data_r <= m_data_r;
        end
    endcase
end

always @(posedge clk ) begin
    if(rst)begin
        m_data_valid_r <= 1'b0;
        m_data_last_r  <= 1'b0;
        m_data_end_r   <= 1'b0;
    end
    else begin
        m_data_valid_r <= m_valid_ff[8] | m_valid_ff[9] | m_valid_ff[10];
        m_data_last_r  <= m_last_ff [9];
        m_data_end_r   <= m_end_ff  [10];
    end
end

assign m_data       = m_data_r      ;
assign m_data_valid = m_data_valid_r;
assign m_data_last  = m_data_last_r ;
assign m_data_end   = m_data_end_r  ;
assign m_data_user  = r_time_ff[11] ;

generate
    for (i = 0; i < 8; i = i+1) begin : LOOP_MEM
        spram #(
            .DP (DP),
            .DW (16) 
        ) spram_inst (
            .clk   (clk     ),
            .wdata (wdata   ),
            .wen   (wen[i]  ),
            .waddr (waddr   ),
            .ren   (ren     ),
            .raddr (raddr   ),
            .rdata (rdata[i])
        );
    end
endgenerate


endmodule