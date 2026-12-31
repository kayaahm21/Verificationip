`timescale 1ns / 1ps

// =====================================================================
// tb_rsi_bypass_check (v1.0.15): BYPASS modunda RSI modelleri (x3) ve rsi_pkg birlesim kontrolu
//
// SIFPGA'yi taklit eder: 1DEA0003 (byte 35 = 1 -> Bypass, M=960, n1/n2/n3 = 100/100/0 -> kalan 760 kanal RSI3'e) ve her RSI'ye
// ID=3 mesaji (88 B header, durum 0, kanal-ana float32, kod = ((global_kanal+1)<<14)|n, Q = -I).
//   Tur 1: N=4, RSI1 kanal 0..99, RSI2 100..199, RSI3 200..959 -> hepsi DOGRU, birlesim 960 kanal eksiksiz
//   Tur 2: N=16, ayni dagitim -> hepsi DOGRU
//   Tur 3: RSI3 kanal 201..960'i degil 200..958 + tekrar (kanal 5) yollar -> birlesim YANLIS (eksik/cift)
// =====================================================================
module tb_rsi_bypass_check;
    import cpu_pkg::*;
    import rsi_pkg::*;

    logic         sys_clk = 1'b0;
    logic         uclk       [1:3];
    logic         ureset     [1:3];
    logic [255:0] rq_tdata   [1:3];
    logic [7:0]   rq_tkeep   [1:3];
    logic         rq_tlast   [1:3];
    logic [61:0]  rq_tuser   [1:3];
    logic         rq_tvalid  [1:3];
    logic [3:0]   rq_tready  [1:3];
    logic [31:0]  msi_int    [1:3];

    initial begin
        for (int k = 1; k <= 3; k++) begin
            rq_tdata[k] = '0; rq_tkeep[k] = '0; rq_tlast[k] = 1'b0; rq_tuser[k] = '0;
            rq_tvalid[k] = 1'b0; msi_int[k] = '0;
        end
    end

    genvar g;
    generate
        for (g = 1; g <= 3; g++) begin : u
            logic [255:0] cq_tdata; logic [7:0] cq_tkeep; logic cq_tlast, cq_tvalid; logic [87:0] cq_tuser;
            logic msi_sent, msi_fail, hb_gen;
            sim_model_rsi #(.RSI_ID(g), .OUT_PREFIX("rsi_out")) m (
                .sys_clk(sys_clk), .user_clk(uclk[g]), .user_reset(ureset[g]),
                .m_axis_cq_tdata(cq_tdata), .m_axis_cq_tkeep(cq_tkeep), .m_axis_cq_tlast(cq_tlast),
                .m_axis_cq_tready(1'b1), .m_axis_cq_tuser(cq_tuser), .m_axis_cq_tvalid(cq_tvalid),
                .s_axis_rq_tdata(rq_tdata[g]), .s_axis_rq_tkeep(rq_tkeep[g]), .s_axis_rq_tlast(rq_tlast[g]),
                .s_axis_rq_tready(rq_tready[g]), .s_axis_rq_tuser(rq_tuser[g]), .s_axis_rq_tvalid(rq_tvalid[g]),
                .cfg_interrupt_msi_int(msi_int[g]), .cfg_interrupt_msi_sent(msi_sent), .cfg_interrupt_msi_fail(msi_fail),
                .huzme_basi_obs(1'b0), .huzme_basi_gen(hb_gen)
            );
        end
    endgenerate

    int errors = 0;
    task automatic chk(bit cond, string msg);
        if (!cond) begin $display("[TB] HATA: %s", msg); errors++; end
        else       $display("[TB] tamam: %s", msg);
    endtask

    // ---- int -> float32 (|v| < 2^24 icin tam) ----
    function automatic bit [31:0] fl(int v);
        bit [31:0] mag, r;
        int        e;
        if (v == 0) return 32'd0;
        mag = (v < 0) ? 32'(-v) : 32'(v);
        e = 31;
        while (!mag[e]) e--;
        // mantis: mag'in en anlamli biti disindaki bitler 23 bite hizalanir
        if (e <= 23) r = (mag << (23 - e)) & 32'h007FFFFF;
        else         r = (mag >> (e - 23)) & 32'h007FFFFF;
        return {(v < 0) ? 1'b1 : 1'b0, 8'(127 + e), r[22:0]};
    endfunction

    function automatic int code_of(int m, int n);
        return ((m + 1) << 15) | (n & 32'h7FFF);
    endfunction

    // ---- RQ: bir MemWr TLP'si (payload DWORD'un kati) ----
    task automatic send_rq(int k, bit [63:0] addr, bit [7:0] payload[$]);
        bit [7:0]   pkt[$];
        int         dw = payload.size() / 4;
        bit [31:0]  dw0, dw1, dw2, dw3;
        int         off, n;
        bit [255:0] word;
        bit [7:0]   keep;
        bit         first;
        pkt.delete();
        dw0 = {addr[31:2], 2'b00};
        dw1 = addr[63:32];
        dw2 = {16'h0000, 1'b0, REQ_TYPE_MEMWR, 11'(dw)};
        dw3 = 32'h0;
        for (int i = 0; i < 4; i++) pkt.push_back(dw0[8*i +: 8]);
        for (int i = 0; i < 4; i++) pkt.push_back(dw1[8*i +: 8]);
        for (int i = 0; i < 4; i++) pkt.push_back(dw2[8*i +: 8]);
        for (int i = 0; i < 4; i++) pkt.push_back(dw3[8*i +: 8]);
        foreach (payload[i]) pkt.push_back(payload[i]);
        off = 0; first = 1'b1;
        @(posedge uclk[k]);
        while (off < pkt.size()) begin
            n = ((pkt.size() - off) < 32) ? (pkt.size() - off) : 32;
            word = '0; keep = '0;
            for (int b = 0; b < n; b++) begin
                word[8*b +: 8] = pkt[off + b];
                keep[b / 4]    = 1'b1;
            end
            rq_tvalid[k] <= 1'b1;
            rq_tdata[k]  <= word;
            rq_tkeep[k]  <= keep;
            rq_tlast[k]  <= (off + n >= pkt.size());
            rq_tuser[k]  <= first ? {54'b0, ((dw > 1) ? 4'hF : 4'h0), 4'hF} : 62'b0;
            @(posedge uclk[k]);
            if (rq_tready[k][0]) begin off += n; first = 1'b0; end
        end
        rq_tvalid[k] <= 1'b0;
        rq_tlast[k]  <= 1'b0;
    endtask

    // ---- SIFPGA yapilandirma mesajlarini (CPU VIP surucusunun yerine) paylasilan duruma verir ----
    task automatic push32(ref bit [7:0] q[$], input bit [31:0] v);
        for (int i = 0; i < 4; i++) q.push_back(v[8*i +: 8]);
    endtask
    task automatic push64(ref bit [7:0] q[$], input bit [63:0] v);
        for (int i = 0; i < 8; i++) q.push_back(v[8*i +: 8]);
    endtask
    task automatic push16(ref bit [7:0] q[$], input bit [15:0] v);
        for (int i = 0; i < 2; i++) q.push_back(v[8*i +: 8]);
    endtask


    bit [31:0] tb_hid = 0;
    int        tb_darbe = 0, tb_ornek = 0;

    // Bypass mesaji: first_ch'den baslayan nch kanal; dup_ch >= 0 ise son kanalin yerine o kanal yazilir (hata turu)
    task automatic write_bypass(int k, bit [63:0] start, int first_ch, int nch, int nsamp, int dup_ch, int zmask = 3);
        bit [7:0]  pl[$];
        bit [7:0]  msg[$];
        bit [63:0] a;
        int        len, ch;
        pl.delete(); msg.delete();
        len = 88 + nch * nsamp * 8 + 1920 + 16 + 16 + 16 + 16;
        push32(msg, 32'h00000003);                 // ID (bypass)
        push32(msg, 32'(len));
        push32(msg, tb_hid);
        push16(msg, 16'd0); push16(msg, 16'd960);  // 4: durum (Bypass = 0), 6: alma = 960
        push32(msg, 32'(tb_darbe)); push32(msg, 32'(tb_ornek));
        push64(msg, 64'd0);
        for (int g = 0; g < 8; g++) push32(msg, 32'h3FFFFFFF);
        msg.push_back(8'h01); msg.push_back(8'h01);
        for (int r = 0; r < 30; r++) msg.push_back(8'h00);
        for (int c = 0; c < nch; c++) begin
            ch = (dup_ch >= 0 && c == nch - 1) ? dup_ch : first_ch + c;
            for (int n = 0; n < nsamp; n++) push32(msg, zmask[ch >= 480] ? fl(((ch + 1) << 14) | n) : 32'd0);
            for (int n = 0; n < nsamp; n++) push32(msg, zmask[ch >= 480] ? fl(-(((ch + 1) << 14) | n)) : 32'd0);
        end
        for (int r = 0; r < 1920 + 16 + 16 + 16; r++) msg.push_back(8'h00);
        push32(msg, 32'hAAAAAAAA); push32(msg, 32'hBBBBBBBB); push32(msg, 32'hCCCCCCCC); push32(msg, 32'hDDDDDDDD);
        a = start;
        foreach (msg[i]) begin
            pl.push_back(msg[i]);
            if (pl.size() == 128) begin send_rq(k, a, pl); a += 128; pl.delete(); end
        end
        if (pl.size() != 0) send_rq(k, a, pl);
    endtask

    task automatic msi(int k, int bitno);
        @(posedge uclk[k]);
        msi_int[k][bitno] <= 1'b1;
        repeat (4) @(posedge uclk[k]);
        msi_int[k][bitno] <= 1'b0;
        repeat (50) @(posedge uclk[k]);
    endtask

    task automatic cfg_adres(bit [63:0] a1, bit [63:0] a2, bit [63:0] a3);
        bit [7:0] q[$];
        bit [7:0] pkt[];
        q.delete();
        for (int i = 0; i < 16; i++) q.push_back(8'h00);
        push32(q, 32'h1DEA0001); push32(q, 32'd124);
        for (int i = 0; i < 96; i++) q.push_back(8'h00);
        push64(q, a1); push64(q, a2); push64(q, a3);
        q.push_back(8'd3); q.push_back(8'h10); q.push_back(8'h00); q.push_back(8'h00);
        pkt = new[q.size()];
        foreach (q[i]) pkt[i] = q[i];
        track_cfg_msgs(pkt, 1'b0);
    endtask

    task automatic cfg_bypass(bit [63:0] o1, bit [63:0] o2, bit [63:0] o3, bit [31:0] hid, int darbe, int ornek, int n1, int n2, int n3, int shob = 3);
        bit [7:0] q[$];
        bit [7:0] pkt[];
        q.delete();
        for (int i = 0; i < 16; i++) q.push_back(8'h00);
        push32(q, 32'h1DEA0003); push32(q, 32'd56);
        push64(q, o1); push64(q, o2); push64(q, o3);
        push32(q, hid);
        push16(q, 16'd960); push16(q, 16'(darbe)); push16(q, 16'(ornek));
        q.push_back(8'(shob)); q.push_back(8'h01);               // 34 SHOB kullanimi, 35 mod = 1 (Bypass)
        push16(q, 16'(n1)); push16(q, 16'(n2)); push16(q, 16'(n3));   // 36..41 (u16)
        for (int i = 0; i < 14; i++) q.push_back(8'h00);   // 42..55
        pkt = new[q.size()];
        foreach (q[i]) pkt[i] = q[i];
        track_cfg_msgs(pkt, 1'b0);
        tb_hid = hid; tb_darbe = darbe; tb_ornek = ornek;
    endtask

    function automatic int count_in(string fname, string pat);
        int    fd, cnt;
        string line;
        cnt = 0;
        fd = $fopen(fname, "r");
        while (fd != 0 && !$feof(fd)) begin
            line = "";
            if ($fgets(line, fd) == 0) break;
            for (int i = 0; i + pat.len() <= line.len(); i++)
                if (line.substr(i, i + pat.len() - 1) == pat) begin cnt++; break; end
        end
        if (fd != 0) $fclose(fd);
        return cnt;
    endfunction

    localparam bit [63:0] SA1 = 64'h0000_0001_0000_0000;
    localparam bit [63:0] SA2 = 64'h0000_0002_0000_0000;
    localparam bit [63:0] SA3 = 64'h0000_0003_0000_0000;

    initial begin
        $timeformat(-9, 0, " ns", 0);
        repeat (40) @(posedge uclk[1]);
        cfg_adres(SA1, SA2, SA3);

        // ---------------- Tur 1 ----------------
        cfg_bypass(64'h0, 64'h0, 64'h0, 32'h0000B001, 1, 4, 100, 100, 0);
        chk(t_count == 1 && t_bypass[0] && t_m[0] == 960 && t_nk[1][0] == 100 && t_nk[2][0] == 100 && t_nk[3][0] == 760,
            "B0 1DEA0003: Bypass, M=960, n_k = 100/100/760 (kalan RSI3'e)");
        fork
            begin write_bypass(1, SA1, 0,   100, 4, -1); msi(1, 0); end
            begin write_bypass(2, SA2, 100, 100, 4, -1); msi(2, 0); end
            begin write_bypass(3, SA3, 200, 760, 4, -1); msi(3, 0); end
        join
        repeat (100) @(posedge uclk[1]);
        chk(r_printed[0], "B1 tur 1: uc RSI raporladi");
        chk(r_dogru[1][0] && r_dogru[2][0] && r_dogru[3][0], "B1 tur 1: uc RSI DOGRU");
        chk(count_in("rsi_out_rsi3.txt", "MESAJ: ID=00000003") >= 1, "B1 RSI3 mesaj ID=3");
        chk(count_in("rsi_out_rsi3.txt", "KANAL SAYISI K=760") >= 1, "B1 RSI3 kanal sayisi 760");
        chk(count_in("rsi_out_rsi1.txt", "BIRLESTIRME KURALI: BYPASS (toplama yok) (carpan=1)") >= 1, "B1 RSI1 kurali: Bypass, carpan 1");
        chk(count_in("rsi_out_rsi1.txt", "durum=0 (Bypass) alma_huzme=960") >= 1, "B1 RSI1 header: durum 0 Bypass, alma 960");
        chk(count_in("rsi_out_rsi2.txt", "UYARI bypass") == 0, "B1 RSI2: kanal dagitimi bitisik, uyari yok");
        chk(count_in("rsi_tur_ozeti.txt", "MOD=BYPASS") >= 1, "B1 ozet satirinda MOD=BYPASS");
        chk(count_in("rsi_tur_ozeti.txt", "birlesim: 960 kanal bekleniyor, eksik=0, birden cok RSI'de=0") >= 1, "B1 birlesim: 960 kanal eksiksiz, cakisma yok");

        // ---------------- Tur 2 ----------------
        cfg_bypass(64'h1000, 64'h1000, 64'h1000, 32'h0000B002, 2, 8, 100, 100, 0);
        fork
            begin write_bypass(1, SA1 + 64'h1000, 0,   100, 16, -1); msi(1, 0); end
            begin write_bypass(2, SA2 + 64'h1000, 100, 100, 16, -1); msi(2, 0); end
            begin write_bypass(3, SA3 + 64'h1000, 200, 760, 16, -1); msi(3, 0); end
        join
        repeat (100) @(posedge uclk[1]);
        chk(r_printed[1] && r_dogru[1][1] && r_dogru[2][1] && r_dogru[3][1], "B2 tur 2 (N=16): uc RSI DOGRU");

        // ---------------- Tur 3: hata: RSI3'un son kanali yerine kanal 5 (tekrar) ----------------
        cfg_bypass(64'h2000, 64'h2000, 64'h2000, 32'h0000B003, 1, 4, 100, 100, 0);
        fork
            begin write_bypass(1, SA1 + 64'h2000, 0,   100, 4, -1); msi(1, 0); end
            begin write_bypass(2, SA2 + 64'h2000, 100, 100, 4, -1); msi(2, 0); end
            begin write_bypass(3, SA3 + 64'h2000, 200, 760, 4, 5);  msi(3, 0); end
        join
        repeat (100) @(posedge uclk[1]);
        chk(r_printed[2], "B3 tur 3 raporlandi");
        chk(count_in("rsi_tur_ozeti.txt", "birlesim: 960 kanal bekleniyor, eksik=1, birden cok RSI'de=1") >= 1, "B3 birlesim hatasi yakalandi (1 eksik, 1 cift)");
        chk(count_in("rsi_tur_ozeti.txt", "-> YANLIS") >= 1, "B3 birlesim YANLIS");

        // ---------------- v1.0.16: SHOB kapatma (bypass) ----------------
        // Tur 4: SHOB-1 kapali, veri dogru sifirlanmis (RSI1/RSI2 tamamen sifir)
        cfg_bypass(64'h3000, 64'h3000, 64'h3000, 32'h0000B004, 1, 4, 100, 100, 0, 2);
        fork
            begin write_bypass(1, SA1 + 64'h3000, 0,   100, 4, -1, 2); msi(1, 0); end
            begin write_bypass(2, SA2 + 64'h3000, 100, 100, 4, -1, 2); msi(2, 0); end
            begin write_bypass(3, SA3 + 64'h3000, 200, 760, 4, -1, 2); msi(3, 0); end
        join
        repeat (100) @(posedge uclk[1]);
        chk(r_dogru[1][3] && r_dogru[2][3] && r_dogru[3][3], "B4 SHOB-1 kapali: sifirlanmis veri DOGRU");
        chk(count_in("rsi_tur_ozeti.txt", "yalniz SHOB-2 acik") >= 1, "B4 ozette SHOB kullanimi");
        // Tur 5: SHOB-2 kapali ama SIFPGA sifirlamamis
        cfg_bypass(64'h4000, 64'h4000, 64'h4000, 32'h0000B005, 1, 4, 100, 100, 0, 1);
        fork
            begin write_bypass(1, SA1 + 64'h4000, 0,   100, 4, -1); msi(1, 0); end
            begin write_bypass(2, SA2 + 64'h4000, 100, 100, 4, -1); msi(2, 0); end
            begin write_bypass(3, SA3 + 64'h4000, 200, 760, 4, -1); msi(3, 0); end
        join
        repeat (100) @(posedge uclk[1]);
        chk(r_dogru[1][4] && r_dogru[2][4] && !r_dogru[3][4], "B5 SHOB-2 kapali iken sifirlanmamis kanallar YAKALANDI");
        chk(count_in("rsi_out_rsi3.txt", "HATA kapali SHOB'a ait") >= 1, "B5 RSI3 kapali SHOB hata satiri");
        // ---------------- v1.0.17: iki SHOB da kapali (bypass) ----------------
        cfg_bypass(64'h5000, 64'h5000, 64'h5000, 32'h0000B006, 1, 4, 100, 100, 0, 0);
        fork
            begin write_bypass(1, SA1 + 64'h5000, 0,   100, 4, -1, 0); msi(1, 0); end
            begin write_bypass(2, SA2 + 64'h5000, 100, 100, 4, -1, 0); msi(2, 0); end
            begin write_bypass(3, SA3 + 64'h5000, 200, 760, 4, -1, 0); msi(3, 0); end
        join
        repeat (100) @(posedge uclk[1]);
        chk(r_dogru[1][5] && r_dogru[2][5] && r_dogru[3][5], "B6 iki SHOB kapali: komple 0 DOGRU");
        chk(count_in("rsi_tur_ozeti.txt", "iki SHOB da kapali") >= 1, "B6 ozette iki SHOB kapali");
        cfg_bypass(64'h6000, 64'h6000, 64'h6000, 32'h0000B007, 1, 4, 100, 100, 0, 0);
        fork
            begin write_bypass(1, SA1 + 64'h6000, 0,   100, 4, -1, 0); msi(1, 0); end
            begin write_bypass(2, SA2 + 64'h6000, 100, 100, 4, -1, 0); msi(2, 0); end
            begin write_bypass(3, SA3 + 64'h6000, 200, 760, 4, -1, 2); msi(3, 0); end
        join
        repeat (100) @(posedge uclk[1]);
        chk(r_dogru[1][6] && r_dogru[2][6] && !r_dogru[3][6], "B7 iki SHOB kapali iken sifir olmayan kanallar YAKALANDI");

        if (errors == 0) $display("[TB] *** TUM TESTLER GECTI ***");
        else             $display("[TB] *** %0d HATA ***", errors);
        $finish;
    end
endmodule
