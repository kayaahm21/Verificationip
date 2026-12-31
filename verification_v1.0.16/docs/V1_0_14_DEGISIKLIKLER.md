# v1.0.14 değişiklikleri

v1.0.9'un üzerine, kullanıcının kendi Vivado projesindeki güncel haliyle oluşturuldu. Bu sürüm **hüzme oluşturma (HO) modunda** çalışır. Bypass modu sonraki sürümde eklenecek.

## Değişenler (v1.0.9'a göre)

| Dosya | Parametre | v1.0.9 | v1.0.14 |
| --- | --- | --- | --- |
| `src/sim_model_cpu.sv` | `BEAM_PULSE_CLKS` (üretilen HB darbesinin genişliği, clock) | 1 | 125 |

Diğer kaynak dosyalar (`cpu_pkg.sv`, `scn_pkg.sv`, `rsi_pkg.sv`, `sim_model_rsi.sv`, `axis_tx_if.sv`, `beam_if.sv`, `aurora_8b10b_vip.v`) kullanıcının yapıştırdığı sürümle karşılaştırıldı; başka fark görülmedi.
`aurora_64b66b_vip.v` yapıştırılmadığı için v1.0.9'dakiyle aynı bırakıldı.
