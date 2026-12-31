# v1.0.15 - BYPASS modu (SHOB -> SIFPGA -> RSI)

v1.0.14 tabanli. HO (hüzme oluşturma) davranışı değişmedi; mod her turda seçilir.

## Mod seçimi
| Yer | Alan | Bypass | HO |
|---|---|---|---|
| SHOB HUZPAR `0000E001` | veri index 4 (2 B), SHOB sinyal işleme durumu | 0x00 (alma=960, LEN=56, katsayı yok) | 0x01 |
| SHOB / RSİ mesaj başlığı | offset 4 (u16) durum | 0 | 1 |
| SİFPGA `1DEA0003` | byte 35 çalışma modu | **1** | **0** (polarite ters!) |

## SHOB VIP (`aurora_64b66b_vip.v`)
- durum=0 ise mesaj ID `00000003`, LEN = 1048 + 3840·N (N = darbe·örnek ≤ 16384), 56 B başlık (alma=960), int32, örnek-ana: n → kanal(GAÇ·4+kanal) → I,Q.
- Desen: `kod = ((global_kanal+1)<<14) | n`, I = +kod, Q = −kod. SHOB-1 global kanal 0..479, SHOB-2 480..959.
- Kuyruk: GAÇ SCİT 960 B + SHOB SCİT 16 B + reserved 16 B (sıfır). Log satırına `MOD=BYPASS|HO` eklendi.

## RSİ modeli (`sim_model_rsi.sv`, `rsi_pkg.sv`)
- `1DEA0003` byte 35 = 1 → bypass turu; M=960; n1,n2 verilen, **RSİ3 = 960 − n1 − n2** (varsayılan üretici girdisi 320/320/320; 100/100/0 verilirse kalan 760 kanal RSİ3'e atanır).
- ID 3, header durum 0, alma 960 kontrol edilir; kod çözümü `<<14`, toplama yok (çarpan 1), 960 kanalın birleşimi her kanal bir kez (rsi_tur_ozeti.txt: `birlesim: 960 kanal ...`, satır sonu `| MOD=BYPASS`).
- Kanalların RSİ1: 0.., RSİ2: n1.., RSİ3: n1+n2.. bitişik dağıtımı varsayımdır; farklıysa yalnız **UYARI** (hata değil). Birleşim kontrolü yine eksik/çift kanalı yakalar.
- Doğru/yanlış raporu bypass'ta da `rsi_tur_ozeti.txt` ve `rsiN_out.txt` içine yazılır.

## `1DEA0003` yeni yerleşim (tasarım dokümanı güncellemesi)
RSİ başına indirilecek kanal sayısı 960'ı sığdırmak için **u16** oldu: RSİ1 36-37, RSİ2 38-39, RSİ3 40-41; reserved 42..55 (14 B). Toplam 56 B değişmedi.
Üretici, `rsi_pkg.sv`, testler ve `examples/*.txt` içindeki tüm `1DEA0003` satırları bu yerleşime çevrildi. Eski (u8) yerleşimle üretilmiş dosyalar yeni modelde yanlış okunur.

## Araçlar
- `tools/gen_huzme_rounds.py`: `--round B,DARBE,ORNEK[,n1,n2,n3]` (varsayılan 320,320,320). HO ve bypass turları karışık verilebilir. Örnek: `examples/input_bypass_turlari.txt` (`--round B,1,4 --round 8,2,4 --round B,2,8 --period-ns 200000`).
- HB periyodunu bypass için büyük tutun (≥200 µs; mesaj 2080+7680·N bayt).

## Testler (`test/run_verilator.sh`, 11 test)
Yeni: `tb_shob_bypass_check` (SHOB bypass mesajı), `tb_rsi_bypass_check` (3 RSİ, 960 kanal, hata turu).

## Açık varsayımlar (tasarımcıya sorulacak)
IUB hüzpar bypass'ta aynı mı; SİFPGA'nın bypass'ta desteklediği en büyük N; kanalların RSİ'lere dağılım sırası.
