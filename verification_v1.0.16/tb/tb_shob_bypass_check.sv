`timescale 1ns / 1ps

// =====================================================================
// tb_shob_bypass_check (v1.0.15): SHOB VIP'inin BYPASS veri mesajinin testi (0000E001 durum=0, alma=960, LEN=56)
//
// Her SHOB VIP bir bypass HUZPAR'i alir; ~5 us sonra ID=00000003, LEN = 1048 + 3840*N mesaji beklenir:
//   baslik 56 B (durum 0, alma 960, darbe, ornek, GAC maskeleri, HI kullanim), 480 kanal x N ornek int32 (ornek-ana: n -> kanal -> I,Q),
//   kod = ((global_kanal+1)<<14) | n, I = +kod, Q = -kod; SHOB-1 global kanal 0..479, SHOB-2 480..959; kuyruk 992 B sifir.
// =====================================================================
module byp_checker #(
    parameter BASE = 0,
    parameter [31:0] HID = 32'h0000B001, parameter [31:0] DARBE = 1, parameter [31:0] ORNEK = 4
)(
    input wire clk, input wire valid, input wire [191:0] data, input wire [23:0] keep, input wire last
);
    reg [7:0] rb [0:262143];
    integer n = 0, beats = 0, nmsg = 0, errors = 0, i, j, p;
    reg [31:0] r32, nn, ch, code, val, en, elen;
    reg [15:0] r16;
    integer total, expbeats;
    task bad(input [8*80-1:0] msg);
        begin errors = errors + 1; $display("[BYPCHK base=%0d] HATA: %0s", BASE, msg); end
    endtask
    always @(posedge clk) begin
        if (valid) begin
            if (!last && keep !== 24'hFFFFFF) bad("son olmayan beat'te tkeep tam degil");
            for (j = 0; j < 24; j = j + 1)
                if (keep[j]) begin rb[n] = data[8*j +: 8]; n = n + 1; end
            beats = beats + 1;
            if (last) begin
                en = DARBE * ORNEK;
                elen = 1048 + 3840 * en;
                total = 8 + elen;
                expbeats = (total + 23) / 24;
                if (n != total) bad("toplam bayt beklenenden farkli");
                if (beats != expbeats) bad("beat sayisi beklenenden farkli");
                r32 = {rb[3], rb[2], rb[1], rb[0]};     if (r32 !== 32'h00000003) bad("ID != 00000003");
                r32 = {rb[7], rb[6], rb[5], rb[4]};     if (r32 !== elen) bad("LEN beklenenden farkli");
                r32 = {rb[11], rb[10], rb[9], rb[8]};   if (r32 !== HID) bad("huzme_id");
                r16 = {rb[13], rb[12]};                 if (r16 !== 16'd0) bad("durum (Bypass=0)");
                r16 = {rb[15], rb[14]};                 if (r16 !== 16'd960) bad("baslik alma=960");
                r32 = {rb[19], rb[18], rb[17], rb[16]}; if (r32 !== DARBE) bad("baslik darbe");
                r32 = {rb[23], rb[22], rb[21], rb[20]}; if (r32 !== ORNEK) bad("baslik ornek");
                for (i = 32; i < 48; i = i + 4) begin
                    r32 = {rb[i+3], rb[i+2], rb[i+1], rb[i]};
                    if (r32 !== 32'h3FFFFFFF) bad("baslik GAC kullanim durumu 3FFFFFFF degil");
                end
                for (i = 0; i < 480 * en; i = i + 1) begin
                    nn = i / 480; ch = BASE + (i - nn * 480);
                    code = ((ch + 1) << 14) | nn;
                    p = 64 + i * 8;
                    r32 = {rb[p+3], rb[p+2], rb[p+1], rb[p]};
                    if (r32 !== code) begin bad("I ornegi desene uymuyor"); i = 480 * en; end
                    else begin
                        r32 = {rb[p+7], rb[p+6], rb[p+5], rb[p+4]};
                        val = 32'd0 - code;
                        if (r32 !== val) begin bad("Q ornegi desene uymuyor"); i = 480 * en; end
                    end
                end
                for (i = 64 + 480 * en * 8; i < total; i = i + 1)
                    if (rb[i] !== 8'h00) bad("kuyruk baytlari sifir degil");
                $display("[BYPCHK base=%0d] mesaj %0d: N=%0d bayt=%0d beat=%0d -> %0s", BASE, nmsg, en, n, beats, (errors == 0) ? "OK" : "HATALI");
                nmsg = nmsg + 1; n = 0; beats = 0;
            end
        end
    end
endmodule

module tb_shob_bypass_check;
    reg  [191:0] tx_tdata = 192'd0;
    reg  [23:0]  tx_tkeep = 24'd0;
    reg          tx_tlast = 1'b0, tx_tvalid = 1'b0;
    wire         tx_tready1, tx_tready2;
    reg          refclk = 1'b0;
    reg          hb = 1'b0;        // shob_1'in huzme_basi girisi (shob_2'ye BAGLANMAZ)
    always #2 refclk = ~refclk;

    wire         uclk1, uclk2, cu1, cu2;
    wire [191:0] rx_d1, rx_d2;
    wire [23:0]  rx_k1, rx_k2;
    wire         rx_l1, rx_l2, rx_v1, rx_v2;

    // UFC portlari bos
    wire [191:0] ufc_rx_d1, ufc_rx_d2;
    wire [23:0]  ufc_rx_k1, ufc_rx_k2;
    wire         ufc_rx_l1, ufc_rx_l2, ufc_rx_v1, ufc_rx_v2;
    wire         ufc_t1, ufc_t2;

    `define SHOB_PORTS(sfx, utx_ready, udata, ukeep, ulast, uvalid) \
        .s_axi_tx_tdata(tx_tdata), .s_axi_tx_tlast(tx_tlast), .s_axi_tx_tkeep(tx_tkeep), \
        .s_axi_tx_tvalid(tx_tvalid), .s_axi_tx_tready(utx_ready), \
        .m_axi_rx_tdata(udata), .m_axi_rx_tlast(ulast), .m_axi_rx_tkeep(ukeep), .m_axi_rx_tvalid(uvalid), \
        .ufc_tx_req(1'b0), .ufc_tx_ms(8'd3), .s_axi_ufc_tx_tdata(192'd0), .s_axi_ufc_tx_tvalid(1'b0), \
        .s_axi_ufc_tx_tready(), \
        .rxp(3'b000), .rxn(3'b111), .txp(), .txn(), \
        .gt_refclk1_p(refclk), .gt_refclk1_n(~refclk), .gt_refclk1_out(), \
        .hard_err(), .soft_err(), .crc_pass_fail_n(), .crc_valid(), \
        .mmcm_not_locked_out(), .sync_clk_out(), \
        .reset_pb(1'b0), .gt_rxcdrovrden_in(1'b0), .power_down(1'b0), .loopback(3'b000), \
        .pma_init(1'b0), .gt_pll_lock(), .init_clk(refclk), .link_reset_out(), .gt_powergood(), \
        .sys_reset_out(), .gt_reset_out(), .tx_out_clk()

    aurora_64b66b_vip #(.UNIT_NAME("shob_1"), .DATA_TRIGGER(2)) dut1 (
        `SHOB_PORTS(1, tx_tready1, rx_d1, rx_k1, rx_l1, rx_v1),
        .huzme_basi(hb),
        .m_axi_ufc_rx_tdata(ufc_rx_d1), .m_axi_ufc_rx_tkeep(ufc_rx_k1), .m_axi_ufc_rx_tlast(ufc_rx_l1),
        .m_axi_ufc_rx_tvalid(ufc_rx_v1), .ufc_in_progress(),
        .channel_up(cu1), .lane_up(), .user_clk_out(uclk1)
    );
    aurora_64b66b_vip #(.UNIT_NAME("shob_2"), .DATA_TRIGGER(2)) dut2 (
        `SHOB_PORTS(2, tx_tready2, rx_d2, rx_k2, rx_l2, rx_v2),
        .m_axi_ufc_rx_tdata(ufc_rx_d2), .m_axi_ufc_rx_tkeep(ufc_rx_k2), .m_axi_ufc_rx_tlast(ufc_rx_l2),
        .m_axi_ufc_rx_tvalid(ufc_rx_v2), .ufc_in_progress(),
        .channel_up(cu2), .lane_up(), .user_clk_out(uclk2)
    );

    byp_checker #(.BASE(0))   chk1 (.clk(uclk1), .valid(rx_v1), .data(rx_d1), .keep(rx_k1), .last(rx_l1));
    byp_checker #(.BASE(480)) chk2 (.clk(uclk2), .valid(rx_v2), .data(rx_d2), .keep(rx_k2), .last(rx_l2));

    // ---- HUZPAR mesaji ureticisi (16 baytlik beat'ler) ----
    reg [7:0] tb_m [0:16383];
    integer   tb_n = 0;
    task put8(input [7:0] v);   begin tb_m[tb_n] = v; tb_n = tb_n + 1; end endtask
    task put16(input [15:0] v); begin put8(v[7:0]); put8(v[15:8]); end endtask
    task put32(input [31:0] v); begin put16(v[15:0]); put16(v[31:16]); end endtask
    task send_msg16;
        integer i, j, rem;
        reg [127:0] d;
        reg [23:0]  kp;
        begin
            for (i = 0; i < tb_n; i = i + 16) begin
                rem = tb_n - i;
                d = 128'd0; kp = 24'd0;
                for (j = 0; j < 16; j = j + 1)
                    if (j < rem) begin d[8*j +: 8] = tb_m[i + j]; kp[j] = 1'b1; end
                @(negedge uclk1);
                tx_tdata <= {64'd0, d}; tx_tkeep <= kp; tx_tlast <= (rem <= 16); tx_tvalid <= 1'b1;
            end
            @(negedge uclk1);
            tx_tvalid <= 1'b0; tx_tlast <= 1'b0; tx_tkeep <= 24'd0;
            repeat (3) @(negedge uclk1);
            tb_n = 0;
        end
    endtask
    task put_bypass(input [31:0] hid, input [31:0] darbe, input [31:0] ornek, input [7:0] kart);
        integer r;
        begin
            put32(32'h0000E001); put32(32'd56);
            put32(hid); put16(16'd0); put16(16'd960); put32(darbe); put32(ornek);
            put32(32'h3FFFFFFF); put32(32'h3FFFFFFF); put32(32'h3FFFFFFF); put32(32'h3FFFFFFF);
            put8(kart); put8(8'h00);
            for (r = 0; r < 22; r = r + 1) put8(8'h00);
        end
    endtask

    integer errors = 0;
    task chk(input cond, input [8*72-1:0] msg);
        begin
            if (!cond) begin $display("[TB] HATA: %0s", msg); errors = errors + 1; end
            else       $display("[TB] tamam: %0s", msg);
        end
    endtask

    function integer count_in(input string fname, input string pat);
        integer fd, code, cnt;
        string  line, sp;
        begin
            cnt = 0;
            fd = $fopen(fname, "r");
            sp = pat;
            while (fd != 0 && !$feof(fd)) begin
                line = "";
                code = $fgets(line, fd);
                if (code == 0) break;
                if (line.len() >= sp.len())
                    for (code = 0; code <= line.len() - sp.len(); code = code + 1)
                        if (line.substr(code, code + sp.len() - 1) == sp) begin cnt = cnt + 1; code = line.len(); end
            end
            if (fd != 0) $fclose(fd);
            count_in = cnt;
        end
    endfunction


    initial begin
        wait (cu1 && cu2);
        repeat (20) @(negedge uclk1);
        put_bypass(32'h0000B001, 32'd1, 32'd4, 8'h01);      // N=4: 8 + 1048 + 15360 = 16416 bayt
        send_msg16;
        repeat (3000) @(negedge uclk1);
        chk(chk1.nmsg == 1 && chk2.nmsg == 1, "Y1 iki SHOB'tan birer bypass mesaji geldi");
        chk(chk1.errors == 0, "Y2 shob_1 bypass mesaji dogru (kanal 0..479)");
        chk(chk2.errors == 0, "Y3 shob_2 bypass mesaji dogru (kanal 480..959)");
        chk(count_in("aurora_huzme_shob_1.txt", "HUZME_VERI_BASLADI huzme_id=0000b001 M=960") == 1 && count_in("aurora_huzme_shob_1.txt", "MOD=BYPASS") == 1, "Y4 log: MOD=BYPASS");
        // v1.0.16: kart bit0 = 0 (SHOB kapali) -> veri gonderilmez
        put_bypass(32'h0000B002, 32'd1, 32'd4, 8'h00);
        send_msg16;
        repeat (3000) @(negedge uclk1);
        chk(chk1.nmsg == 1 && chk2.nmsg == 1, "Y5 kapali SHOB veri gondermedi");
        chk(count_in("aurora_huzme_shob_1.txt", "HUZME_VERI_KAPALI huzme_id=0000b002") == 1, "Y6 log: HUZME_VERI_KAPALI");
        if (errors == 0) $display("[TB] *** TUM TESTLER GECTI ***");
        else             $display("[TB] *** %0d HATA ***", errors);
        $finish;
    end
endmodule
