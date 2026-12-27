# Kılıç dövüşü analizi ve öneriler

27 Aralık 2026

Dövüşümüzün temeli sağlam, ama kahraman henüz dev kılıç taşıyan biri gibi davranmıyor: en ufak darbede saldırısı kesiliyor ve ağır vuruşu doldurmanın kazancı az. İlk adım olarak bu ağırlık hissini düzeltmeyi, sonra zamanlamalı blok ve karşı vuruşu eklemeyi öneriyorum.

## Oyunumuz bugün nerede

İyi çalışan taraflar: hasar kılıcın gerçekten değdiği anda çıkıyor, her saldırı stamina harcıyor ve haydutun üç saldırısı da vurmadan önce en az yarım saniye hazırlanıyor. Bunlara dokunmuyoruz.

Koddaki değerlere bakınca altı eksik çıkıyor:

1. **Kahraman her darbede sersemliyor.** Bloklanmayan en küçük vuruş bile ağır saldırıyı yarıda kesiyor.
2. **Ağır vuruşu doldurmanın kazancı az.** Hafif kombo ve düz ağır vuruş saniyede yaklaşık 41 hasar veriyor, tam dolu ağır vuruş 38. Haydutu sersemletmek için düz ağır vuruş zaten yetiyor. Doldurmanın artısı, aynı staminayla daha çok hasar vermesi ve düşmanı daha uzağa itmesi.
3. **Blokta zamanlamanın önemi yok.** Sağ tığı basılı tutmak, her bloktan sonra 0,85 saniyelik bedava bir saldırı fırsatı veriyor.
4. **Saldırının bedelinden kaçılabiliyor.** Vuruş biter bitmez yuvarlanarak toparlanma süresi tamamen atlanıyor.
5. **Haydutun kılıcındaki parlama geç geliyor.** Darbeden 0,22 saniye önce başlıyor. İnsanın görüp karar verip tuşa basması yaklaşık 0,24 saniye sürüyor.
6. **Kılıç ilk düşmanda duruyor.** Tek haydutta doğru görünüyor, ama grup dövüşünde dev kılıç aynı savuruşta iki kişiye vuramaz.

## Benzer oyunlardan dersler

| Oyun | Kılıç dövüşünde ne yapıyor | Bizim oyuna dersi |
| --- | --- | --- |
| [Dark Souls 3](https://darksouls3.wiki.fextralife.com/Ultra+Greatswords) | Dev kılıçlar çok yavaş, ama bazı saldırılar sırasında darbe yesen de saldırın kesilmiyor. Yatay savuran türler gruplara karşı güçlü. | Ağır vuruş sırasında kahraman küçük darbelere dayansın. |
| [Elden Ring](https://eldenring.wiki.fextralife.com/Stance) | Düşmanın dengesini bozma gücü hasardan ayrı. Dev kılıçta normal vuruş 15, dolu ağır vuruş ve blok sonrası karşı vuruş 36 puan. | Denge hasarını ayır, doldurmayı ve karşı vuruşu ödüllendir. |
| [Sekiro](https://sekiroshadowsdietwice.wiki.fextralife.com/Deflection) | Tam zamanında savuşturma penceresi yaklaşık 0,2 saniye. Tuşa art arda basarsan pencere daralıyor. | Zamanlamalı blok için iyi bir başlangıç değeri. |
| [Kingdom Come](https://kingdomcomedeliverance.wiki.gg/wiki/Basic_Combat) | Sürekli blok çok stamina yiyor ve üstünlüğü düşmana veriyor. Mükemmel blok stamina harcamıyor ve karşı vuruş açıyor. | Basılı tutulan blok güvenli ama pahalı, zamanlamalı blok kazançlı olsun. |
| [Witcher 3](https://giantbomb.com/forums/the-witcher-3-wild-hunt-9137/why-does-the-combat-of-witcher-3-get-a-lot-of-flak-1871090/) | Bir oyuncu eleştirisine göre stamina çok hızlı doluyor ve hatalı saldırı iptal edilebiliyor, yani hatanın bedeli yok. | Vuruştan hemen sonra yuvarlanıp kaçmayı biraz geciktir. |
| [Monster Hunter](https://www.gamesradar.com/games/monster-hunter/monster-hunter-wilds-great-sword) | Büyük kılıç üç kademede doluyor ve renkle gösteriyor. Betada vuruş duraksaması azalınca [oyuncular darbeleri etkisiz buldu](https://pcgamer.com/games/rpg/capcom-if-youre-listening-monster-hunter-wilds-needs-its-hitstop-back). | Duraksamayı cömert tut, dolum kademesini göster. |
| [God of War](https://videohighlight.com/v/hE5tWF-Ou2k) | Aynı anda en fazla iki düşman saldırıyor, diğerleri çevrede bekliyor. | İkinci haydut gelmeden saldırı sırası sistemi kur. |
| [Lies of P](https://gameskinny.com/tips/lies-of-p-how-to-stagger-enemies-effectively) | Dengesi bozulan düşmana dolu ağır vuruş, ardından bitirici darbe. | Sersemleyen düşmana özel bir bitirici ekle. |

Gerçek savaş zweihander’i [en az 140 cm boyunda ve yaklaşık 2 kg’dı](https://en.wikipedia.org/wiki/Zweihander). Eski ustalar birden çok rakibe karşı [saplama yerine geniş kesik](https://myarmoury.com/talk/viewtopic.php?p=209132) öneriyor, çünkü tek savuruş birden çok kişiyi tehdit ediyor. Kahramanın kalabalığa karşı güçlü olması bu yüzden hem gerçekçi hem eğlenceli.

**Almamayı önerdiklerim:** Kingdom Come’ın yön seçerek saldırma sistemi ve silah aşınması. İlki kontrolleri zorlaştırır, ikincisi 20-40 dakikalık bir demoya fazla gelir.

## Önerilen dört adım

Her adım tek başına oynanıp denenebilir. Bir adım onaylanmadan sonrakine geçilmez.

1. **Ağırlık.** Ağır vuruş ve kombonun son vuruşu inerken kahraman küçük darbelerde sersemlemez, ama hasarı yine alır. Haydutun ağır darbesi onu yine durdurur. Doldurulan vuruş gerçekten daha değerli olur.
2. **Zamanlamalı blok ve karşı vuruş.** Darbe gelmeden hemen önce sağ tıklarsan hasar ve stamina kaybı olmaz, düşman uzun süre açık kalır ve sol tık hızlı bir karşı vuruşa dönüşür. Sadece basılı tutulan blok yine korur, ama daha kısa bir fırsat verir.
3. **Bitirici darbe.** Sersemleyen düşmana yakından ağır saldırı, özel ve çok güçlü bir vuruş yapar.
4. **Kalabalığa karşı dev kılıç.** Dolu yatay savuruş, ilk düşmanı yana fırlatıp ikinciye devam eder. Kılıç yine kimsenin içinden geçmez, çünkü önündeki düşman savrulur. Aynı anda en fazla iki haydut saldırır.

Daha sonraya kalabilecek fikirler: düşmanın darbesini kendi ağır vuruşunla karşılamak, yakında omuz atmak ve zırhlı düşmana kılıcı ortasından tutup saplamak.

## Birinci adımın değerleri

Bu sayılar başlangıç tahminidir. Son karar oynayınca verilir.

| Ayar | Şimdi | Öneri |
| --- | --- | --- |
| Ağır vuruşta ve kombonun son vuruşunda darbeye dayanma | Yok | Hazırlığın ikinci yarısından vuruşun sonuna kadar, 20 hasara kadar olan darbelere |
| Denge hasarı: hafif 1, 2, 3 | 18, 20, 28 | 12, 12, 16 |
| Denge hasarı: düz ağır, dolu ağır | 45, 72 | 28, 45 |
| Vuruş duraksaması: hafif 1 ve 2, hafif 3 | 0,06 sn, 0,09 sn | 0,07 sn, 0,11 sn |
| Vuruş duraksaması: düz ağır, dolu ağır | 0,14 sn, 0,18 sn | 0,17 sn, 0,22 sn |
| Vuruştan sonra yuvarlanabilme: hafif, ağır | Hemen | 0,12 sn, 0,30 sn sonra |
| Haydutun kılıç parlaması | Darbeden 0,22 sn önce | Darbeden 0,40 sn önce |

Haydutun dengesi 40 puan kalır. Üç hafif vuruş ya da tek dolu ağır vuruş onu sersemletir. Düz ağır vuruş artık tek başına yetmez, yanına bir hafif vuruş ister.

Karşılaştırma için: Street Fighter V’te duraksama hafif, orta ve ağır vuruşta 8, 12 ve 15 kare, yani saniyede 60 karede yaklaşık 0,13, 0,20 ve 0,25 saniye ([kaynak](https://threadreaderapp.com/thread/1385104062157254660.html)).

## Kaynaklar ve sınırlar

Tablolardaki bağlantılara ek olarak:

- [Dark Souls 3’te bir düşman saldırısının anatomisi](https://www.gamedeveloper.com/game-platforms/anatomy-of-an-enemy-attack-in-dark-souls-3): tepki süresi ve düşman uyarıları
- [Geliştiriciler God of War dövüşünü anlatıyor](https://blog.playstation.com/2022/10/04/game-developers-explain-what-makes-god-of-war-2018s-combat-tick/): duraksama ve düşman tepkileri
- [Kingdom Come 2’de stamina](https://sportskeeda.com/esports/managing-stamina-kingdom-come-deliverance-2-explained)
- [Monster Hunter Wilds’ta karşılama saldırıları](https://www.destructoid.com/monster-hunter-wilds-offset-attacks-explained/)

Bilgiler yazılı kaynaklardan geliyor, oyunlar oynanarak ölçülmedi. Bir kısmı oyuncu wiki’si ve forum yazısı. Dark Souls’taki dev kılıçların saldırı süreleri için güvenilir bir sayı bulunamadı. Bizim oyunun değerleri, haydutun da olduğu [PR 2](https://github.com/mehmetakiferenuz/ortacagoyun/pull/2) kodundan okundu.
