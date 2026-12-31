# v1.0.16 değişiklikleri (v1.0.15 temel alındı): SHOB kapatma

## İstenen davranış
SHOB'lardan biri huzpar ile kapatılır. Kapalı SHOB veri göndermez. Gönderse bile SİFPGA o veriyi yok sayıp **0** kabul eder.
RSİ dağıtımı (n1/n2/n3) değişmez; SİFPGA RSİ'lere yine tam mesaj yazar.

| Mod | SHOB-1 kapalı | SHOB-2 kapalı |
|---|---|---|
| HO | hüzmeler yalnız SHOB-2 (çarpan 2) | yalnız SHOB-1 (çarpan 1) |
| Bypass | genel kanal 0..479 sıfır | genel kanal 480..959 sıfır |

## Kullanılan alanlar
- `1DEA0003` bayt 34: bit0 SHOB-1, bit1 SHOB-2 (1 = açık).
- SHOB huzparı (`0000E001`) veri indexi 32 (kart kullanım durumu) bit0: kapalı SHOB için 0.

## Vivado projesine kopyalanacak dosyalar
`src/aurora_64b66b_vip.v`, `src/rsi_pkg.sv`, `src/sim_model_rsi.sv`

## Değişiklikler
- **SHOB VIP:** gelen huzparda kart bit0 = 0 ise hüzme verisi göndermez; `aurora_huzme_shob_N.txt`'ye `HUZME_VERI_KAPALI` yazar.
  `KAPALI_SHOB_SUSAR = 0` parametresi eski davranışı (her zaman gönder) geri getirir.
- **RSİ modeli:** beklentiyi `1DEA0003` bayt 34'ten alır.
  - HO: çarpan tam olarak beklenen olmalı (ikisi açık 3, yalnız SHOB-1 1, yalnız SHOB-2 2). Önceden tek SHOB'lu veri yalnızca uyarıydı, artık **HATA**.
  - Bypass: kapalı SHOB'un kanalları sıfır olmalı (`HATA kapali SHOB'a ait N ornek sifir degil`). Sıfır kanalların numarası konumdan alınır (RSİ başına bitişik dağıtım).
  - Tur özetine `yalniz SHOB-x acik` eklenir.
- **Üreteç:** tur sonuna `:kapali1` / `:kapali2`; `-veri` eki kapalı SHOB'a yine veri gönderttirir (huzparda kart = 1, `1DEA0003`'te kapalı). Yeni `--bosluk-ns` seçeneği.
- Örnekler: `examples/input_shob_kapali.txt` (kapalı SHOB susar), `examples/input_shob_kapali_veri_gonderen.txt` (kapalı SHOB yine gönderir).

## Örnek girdilerin tur sırası (12 tur, iki dosyada aynı)
| Tur | Mod | Açık SHOB |
|---|---|---|
| 1, 2, 3, 4 | HO M=8 | ikisi, yalnız 2, ikisi, yalnız 1 |
| 5, 6, 7, 8 | Bypass N=4 | ikisi, yalnız 2, ikisi, yalnız 1 |
| 9 | Bypass N=16 | yalnız 2 |
| 10 | HO M=12 | yalnız 1 |
| 11 | Bypass N=16 | yalnız 1 |
| 12 | HO M=12 | ikisi |

HB periyodu 200 µs + 50 µs boşluk. Simülasyon süresi en az 4 ms.

## Doğrulanması gereken varsayımlar
1. Kapatma `1DEA0003` bayt 34 ile yapılır ve SHOB huzparının kart bit0'ı da 0 olur.
2. Kapalı SHOB'a huzpar yine gönderilir.
3. Bypass'ta RSİ kanal dağıtımı bitişiktir (RSİ1 0.., RSİ2 n1.., RSİ3 n1+n2..).
4. RSİ mesaj başlığındaki SHOB kart baytlarının kapalı SHOB için değeri denetlenmez, yalnız loglanır.
