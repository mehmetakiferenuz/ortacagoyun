# Ortaçağ Oyunu (çalışma adı)

Godot 4.6+ ile yapılan karanlık ortaçağ açık dünya aksiyon RPG demosu. Ayrıntılı kurallar: [CLAUDE.md](CLAUDE.md).

## Açmak
1. Godot 4.6 veya üstünü aç, Proje Yöneticisi'nde **İçe Aktar**'a bas.
2. Bu klasördeki `project.godot` dosyasını seç, **İçe Aktar ve Düzenle**.
3. **F5** ile oyna.

## Kontroller (klavye/fare · gamepad)
| Eylem | Klavye/Fare | Gamepad |
|---|---|---|
| Yürü | WASD | Sol çubuk |
| Kamera | Fare | Sağ çubuk |
| Koş | Shift | L3 |
| Yuvarlan | Space | B |
| Hafif saldırı (3'lü kombo) | Sol tık | RB |
| Ağır saldırı | F | RT |
| Blok (basılı tut) | Sağ tık | LB |
| Hedef kilitle | Orta tık / Tab | R3 |
| Fareyi serbest bırak | Esc | Start |

## Dövüş değerleri
Saldırıların hasarı, stamina maliyeti, zamanlaması ve hissiyatı `scenes/player/attacks/*.tres` dosyalarında. Godot'ta dosyaya çift tıklayıp Inspector'dan değiştirebilirsin. Blok, savunma kırılması ve sersemleme ayarları Player sahnesindeki `PlayerCombat` node'unda.

## Testler
```
godot --headless --path . --script res://tests/player_smoke_test.gd
godot --headless --path . --script res://tests/combat_test.gd
```
