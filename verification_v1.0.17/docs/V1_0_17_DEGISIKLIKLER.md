# v1.0.17 — İki SHOB da kapalı

v1.0.16 üzerine. `1DEA0003` byte 34 = `00` (iki SHOB da kapalı) durumunda SİFPGA'nın RSİ'ye
**SHOB verisi yerine komple 0** yazması beklenir.

## RSİ modelinin beklentisi

| Alan | Beklenen |
|---|---|
| Mesaj boyutu / LEN / ID | Açık turla aynı (HO: ID 2, Bypass: ID 3; kanal sayısı ve N değişmez) |
| Hüzme / kanal verisi | Her örnekte I = 0 ve Q = 0 (+0.0 ya da -0.0) |
| FOOTER, adres, hüzme ID, darbe, örnek | Açık turla aynı denetlenir |
| MSI | MSI1 (yazıldı) |

Sıfır olmayan tek örnek bile turu YANLIŞ yapar:
`HATA iki SHOB da kapali: N ornek sifir degil`.

Veri komple 0 olduğu için hüzme numarası veriden okunamaz; konumdan (RSİ başına bitişik dağıtım) alınır.
Bu turlarda birleşim kontrolü yalnız hüzme sayısını doğrular, hüzmelerin sırasını doğrulamaz.

Önceki sürümde `00` değeri uyarı verip "ikisi de açık" sayılıyordu.

## Özet satırındaki etiketler

- İki SHOB kapalı tur: `| iki SHOB da kapali`, birleşim kuralı `RSI1=SIFIR ...`
- Bypass turları: birleşim kuralı artık `BYPASS` yazar (v1.0.16'da yanlışlıkla `SHOB-1` yazıyordu).

## Vivado projesine kopyalanacak dosyalar

v1.0.16'ya göre yalnız ikisi değişti:

- `src/rsi_pkg.sv`
- `src/sim_model_rsi.sv`

SHOB VIP (`aurora_64b66b_vip.v`) aynı: HUZPAR'da kart baytı 0 olan SHOB zaten veri göndermez.

## Girdi dosyaları

| Dosya | Kapalı turlarda SHOB VIP'leri |
|---|---|
| `examples/input_shob_iki_kapali.txt` | İkisi de susar (gerçek durum) |
| `examples/input_shob_iki_kapali_veri_gonderen.txt` | İkisi de yine gönderir; SİFPGA yok saymalı |

| Tur | Mod | SHOB |
|---|---|---|
| 1 | HO, M=8, N=8 | ikisi açık (referans) |
| 2 | HO, M=8, N=8 | **ikisi kapalı** |
| 3 | HO, M=8, N=8 | ikisi açık (toparlanma) |
| 4 | Bypass, N=4 | **ikisi kapalı** |
| 5 | Bypass, N=4 | ikisi açık (toparlanma) |
| 6 | Bypass, N=16 | **ikisi kapalı** |
| 7 | HO, M=12, N=8 | **ikisi kapalı** (art arda kapalı tur) |
| 8 | HO, M=12, N=8 | ikisi açık (toparlanma) |

Üreteçte yeni tur seçeneği: `:kapali12` ve `:kapali12-veri`.

## Varsayımlar (tasarımcıya teyit ettirin)

1. İki SHOB kapalıyken de mesaj tam boyutlu yazılır ve MSI1 gelir.
2. SİFPGA, SHOB'lardan veri gelmesini beklemez. Beklerse tur `VERI GELMEDI` olarak görünür.
3. Header'daki GAÇ maskesi ve SHOB kart baytları denetlenmez.
