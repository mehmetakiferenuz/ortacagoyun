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
| Yuvarlan (yönle) / geri sıçra (yönsüz) | Space | B |
| Hafif saldırı (3'lü kombo) | Sol tık | RB |
| Geniş savuruş (birkaç düşmana) | Sol tık basılı tut, bırak | RB basılı tut, bırak |
| Koşarken saldırı | Shift + yön + Sol tık | L3 + RB |
| Ağır saldırı (basılı tut = güçlendir) | F | RT |
| Blok (basılı tut) | Sağ tık | LB |
| Karşı vuruş | Darbeden hemen önce Sağ tık, sonra Sol tık | LB, sonra RB |
| Bitirici vuruş | Düşman sersemleyince F | RT |
| Ateş dalgası (mana harcar) | Q | LT |
| Hedef kilitle | Orta tık / Tab | R3 |
| Fareyi serbest bırak | Esc | Start |

## Kılıç nasıl vurur
Hasar, görünen kılıç ağzına bağlı: kılıç düşmana değdiği anda hasar verir, değmezse vermez. Kılıç değdiği yerde durur (içinden geçmez), kısa bir an saplanır, geri seker ve yukarı çekilerek toparlanır. Düşmanın yanında dururken kılıç onun içine girmesin diye hafifçe kalkar. Ayarlar: `Visual/Hitbox` (kılıç ağzının uzunluğu, kalınlığı) ve `PlayerCombat` > Blade contact.

## Kılıcın ağırlığı
- **Dayanma:** ağır vuruş ve kombonun üçüncü vuruşu, hazırlığın yarısından sonra küçük darbelerle kesilmez (hasarı yine alırsın). Haydutun tepeden ağır darbesi yine durdurur. Ayar: saldırı dosyalarında `Armor`, `Armor Start Ratio`.
- **Denge hasarı:** düşmanı sersemletme gücü artık hasardan ayrı (`Poise Damage`). Doldurulan ağır vuruşta artar.
- **Bedel:** vuruştan hemen sonra yuvarlanamazsın, hafifte 0,12 sn, ağırda 0,30 sn beklersin (`Dodge Cancel Time`). Erken basarsan oyun hatırlar ve ilk fırsatta yuvarlanır.
- Neden böyle: [docs/dovus_analizi.md](docs/dovus_analizi.md).

## Zamanlamalı blok ve karşı vuruş
- **Tam anında blok:** darbe değmeden önceki 0,20 saniye içinde sağ tıklarsan hasar da stamina kaybı da olmaz. Haydut 1,2 saniye açık kalır ve kılıcın parlar.
- **Karşı vuruş:** kılıç parlarken (0,9 sn) sol tık, hızlı ve haydutu sersemleten bir vuruş yapar.
- **Basılı tutulan blok:** korur ama stamina yer, haydut 0,35 saniyede toparlanır.
- **Art arda basmak:** yarım saniye içinde tekrar basarsan süre her seferinde yarıya iner, en az 0,07 saniye kalır.
- Ayarlar: `PlayerCombat` > Timed block, `scenes/player/attacks/counter.tres`, haydutta `EnemyCombat` > `Recoil Time`, `Parried Recoil Time`.

## Bitirici vuruş
- Haydut sersemleyince 1,6 saniye sallanır ve başının üstünde **F: Bitir** yazar. Sersemleten vuruş onu uzağa fırlatmaz, birkaç adım geriletir. Yakınındaysan (3,6 m) ve ona dönüksen F'ye bas.
- Kahraman doğru mesafeye kendisi yürür, kamera yaklaşır ve kılıç tepeden iner: 90 hasar, stamina harcamaz. Vuruş inene kadar haydut toparlanamaz, küçük ya da ağır darbeler kahramanı durdurmaz (hasarı yine alır).
- Her sersemlemede bir bitirici yapılabilir. Yaşarsa 0,6 saniyede toparlanıp geri sıçrar.
- Ayarlar: `scenes/player/attacks/finisher.tres`, `PlayerCombat` > Finisher, `FinisherComponent` (mesafe, açı), haydutta `EnemyCombat` > `Stagger Time`.

## Kalabalığa karşı geniş savuruş
- **Sol tıkı basılı tutup bırakınca** kahraman kılıcı geriye alır ve önündeki herkesi biçen yatay bir savuruş yapar. Ne kadar beklersen o kadar güçlü: 30-45 hasar. Toplam 32 stamina harcar, yetmezse normal hafif vuruş çıkar.
- Kılıç yine kimsenin içinden geçmez: değdiği düşmana dayanır, onu yana fırlatır, yolu açılınca sıradakine devam eder. Önü sıkışıksa takılıp kalır.
- Ayarlar: `scenes/player/attacks/sweep.tres`, `PlayerCombat` > Cleaving ve Charging.

## Büyü: ateş dalgası
- **Q** ile kahraman kılıcı yana alır, elinde ateş toplar (0,55 sn) ve önüne yelpaze biçiminde 7 metre giden bir alev duvarı gönderir. Alevin değdiği herkes bir kez 30 hasar alır ve geriye itilir.
- **Mana:** ekrandaki mavi çubuk. Bir dalga 40 mana harcar, dolu çubuk iki dalgaya yeter. Mana saniyede 5 dolar. Yetmezse "Mana yetmiyor" yazar.
- **Risk:** ateş toplarken blok yapamaz ve yuvarlanamazsın. Darbe yersen büyü bozulur, ama mana harcanmaz.
- **Nişan:** kilitli düşmana, yoksa bastığın yöne, o da yoksa kameranın baktığı yöne gider.
- **Kılıçla birlikte:** ateş haydutun dengesini bozar ama tek başına sersemletmez. Hemen ardından gelen tek hafif vuruş sersemletir, sonra F ile bitirebilirsin.
- Alev duvardan ve kayadan geçmez, zemini izler. Görünen alev nereye değiyorsa orası yanar.
- Ayarlar: `scenes/player/spells/fire_wave.tres` (hasar, mana, süre, menzil, açı), Player sahnesinde `ManaComponent` (mana miktarı, dolma hızı), görüntü için `fire_wave.tscn`.
- Yeni büyü eklemek için: yeni bir `SpellData` dosyası ve kökünde `launch(...)` olan bir sahne yeterli.

## Karakter modelleri
Kahraman ve haydut artık insan modeli. Kılıçların ölçüsü ve vuruş ayarları değişmedi: hasar yine görünen kılıcın değmesine bağlı.
- **Dosyalar:** `assets/characters/hero`, `assets/characters/bandit`, `assets/weapons/zweihander`, `assets/weapons/bandit_sword`. Blender'da açılan kaynaklar `art_source/characters/*.blend`.
- **Hareketler:** hazır animasyon yok. `HumanoidRigComponent` iskeleti oyun sırasında oynatır: ayaklar gerçek hıza göre adım atar, eller kılıç nereye dönerse orayı tutar, gövde kılıca göre döner. Pelerin `SpringBoneSimulator3D` ile sallanır.
- **Ayarlar:** iskeletin altındaki `HumanoidRig` düğümünde adım uzunluğu, duruş, eğilme ve kılıcı tutma yeri.
- Kemik adları Mixamo ile aynı, ileride Mixamo animasyonları eklenebilir.
- Modelleri baştan üretmek için: `art_source/characters/build/README.md`.
- Vücut ve gözler [MakeHuman](http://www.makehumancommunity.org/) / MPFB verisinden (CC0, serbest kullanım). Kıyafetler, dokular ve kılıçlar bu proje için yapıldı.

## Haydut kampı (üç kişi)
Başlangıç noktasının sol ilerisinde, ikinci kamp ateşinde. Biri seni görürse diğerlerini uyarır.
- **Sıra:** aynı anda en fazla iki haydut saldırır, iki saldırı arasında en az 0,7 saniye olur. Sırası gelmeyen çevrende dolaşır.
- Haydutların kılıcı birbirinin içinden de geçmez.
- Ölenler 25 saniye sonra geri gelir (`main.tscn` > `CampBandit1-3` > `Respawn Delay`).
- Ayarlar: Player sahnesinde `AttackTurnsComponent` (kaç kişi saldırabilir, aralıklar), davranış ağacında `Wait for a turn`.

## Haydut (ilk düşman)
Kamp ateşinin başında bekler (başlangıç noktasının sağ ilerisinde). Seni görürse, çok yaklaşırsan ya da yakınında koşarsan fark eder, silahını kaldırıp üstüne gelir.

- **Saldırıları:** yatay kesik, iki vuruşluk kombo, yavaş ama ağır tepeden darbe. Darbe inmeden hemen önce kılıcı parlar: blok ya da yuvarlanma anı.
- **Blok** (sağ tık): silahı geri seker ama çabuk toparlanır. Tam anında bloklarsan 1,2 saniye savunmasız kalır.
- **Yuvarlanma** (Space): kılıcı içinden geçer, hasar almazsın. Vuruşa başladıktan sonra yana da kaçabilirsin.
- **Denge:** hafif vuruş onu irkiltir ama başladığı saldırıyı durdurmaz. Üst üste üçüncü hafif vuruş, basılı tutularak doldurulmuş tek ağır vuruş ya da ağır + hafif vuruş sersemletir. Sersemledikten sonra bir kez geri sıçrar.
- Ölünce yere devrilir, bir süre sonra yerine geri gelir. Sen ölürsen "Öldün" yazar ve oyun 4 saniye sonra baştan başlar.

Ayarlar: `scenes/enemies/bandit/bandit.tscn` (can, hız: en üstteki `Bandit` node'u ve `HealthComponent`; denge ve sersemleme: `EnemyCombat`; görüş: `PerceptionComponent`), saldırılar `scenes/enemies/bandit/attacks/*.tres`. Davranış ağacı `bandit_tree.tres`: çift tıklayınca LimboAI editöründe açılır. Yeniden doğma süresi `main.tscn` içindeki `Bandit` > `Respawn Delay` (0 = geri gelmez).

## Dövüş değerleri
Saldırıların hasarı, stamina maliyeti, zamanlaması ve hissiyatı `scenes/player/attacks/*.tres` dosyalarında. Godot'ta dosyaya çift tıklayıp Inspector'dan değiştirebilirsin. Blok, savunma kırılması ve sersemleme ayarları Player sahnesindeki `PlayerCombat` node'unda.

## Hareket hissi
Kahraman ağır bir adam gibi davranır: koşuya yavaş geçer, koşarken geniş döner, gövdesi ivmeyle öne/arkaya eğilir ve dönüşlerde yana yatar. Stamina sıfırlanınca kısa süre nefes nefese kalır ve yavaşlar. Ayarlar Player sahnesindeki `Player` (hareket, yuvarlanma) ve `Visual/Model` (eğilme, adım sallantısı) node'larında.

## Testler
```
godot --headless --path . --script res://tests/player_smoke_test.gd
godot --headless --path . --script res://tests/combat_test.gd
godot --headless --path . --script res://tests/feel_test.gd
godot --headless --path . --script res://tests/blade_contact_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/bandit_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/weight_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/parry_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/finisher_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/crowd_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/magic_test.gd
```

Kısa bir oyun videosu (PNG kareleri) kaydetmek için:
```
godot --path . --write-movie /tmp/kareler/f.png --fixed-fps 30 --script res://tools/record_demo.gd
godot --path . --write-movie /tmp/kareler/f.png --fixed-fps 30 --script res://tools/record_bandit_demo.gd
godot --path . --write-movie /tmp/kareler/f.png --fixed-fps 30 --script res://tools/record_magic_demo.gd
```
