# Proje: Ortaçağ açık dünya aksiyon RPG (çalışma adı)

## Oyunun özeti
- Ortaçağ Avrupası'nı andıran, büyünün de olduğu karanlık ve atmosferik bir açık dünya.
- Ana karakterin karısı ve çocuğu kaçırılmış; onları ararken yoluna çıkan düşmanlarla savaşıyor.
- Ana karakter: 2 m boyunda, iri yapılı, esmer, kısa saçlı bir adam. Kendi boyuna yakın, kalın ve dev bir kılıç (zweihander) taşıyor. Yıpranmış köylü kıyafetleri giyiyor (yün tunik, keten gömlek, deri kemer, sarılı bez çizmeler, yırtık pelerin).
- Hedef: 3 ay içinde oynanabilir bir demo. Tek bölge (köy, orman, haydut kampı, harabe), 20-40 dakikalık ana hikâye bölümü.

## Teknik temel
- Motor: Godot 4.6+, Forward+ görüntüleyici, Jolt fizik.
- Dil: GDScript, her yerde statik tipler kullan (`var hiz: float = 5.0`, `func saldir() -> void:`).
- Eklentiler (addons/): Terrain3D, LimboAI, Phantom Camera, Dialogic 2.
- 3D modeller Blender'dan glTF (.glb) olarak gelir. Animasyonlar Mixamo kaynaklı.

## Klasör yapısı
```
res://
  addons/          # üçüncü taraf eklentiler (elle değiştirme)
  assets/
    characters/    # karakter modelleri ve animasyonlar
    weapons/
    environment/   # bina, kaya, ağaç, doku
    audio/
    vfx/
  scenes/
    player/
    enemies/
    world/
    ui/
  scripts/
    components/    # can, stamina, hasar gibi tekrar kullanılabilir parçalar
    systems/       # kayıt, görev, büyü sistemleri
  autoload/        # global singleton'lar (GameState, Events vb.)
```

## Kod kuralları
- Dosya ve klasör adları snake_case, sınıf adları PascalCase (`class_name PlayerController`).
- Davranışı küçük, bileşen tabanlı node'lara böl (HealthComponent, StaminaComponent, HitboxComponent, HurtboxComponent).
- Node'lar arası iletişimde sinyal kullan; doğrudan `get_node("../../..")` zincirlerinden kaçın.
- Sabit sayıları (hasar, hız, stamina maliyeti) `@export` değişken veya Resource dosyası yap, kodun içine gömme.
- Girdiler Project Settings > Input Map'te tanımlı aksiyon adlarıyla okunur (`attack_light`, `attack_heavy`, `block`, `dodge`, `cast_spell`, `lock_on`).
- Yorumlar ve değişken adları İngilizce olabilir; oyuncuya görünen metinler Türkçe.

## Oynanış hedefleri (hissiyat)
- Kılıç ağır ve güçlü hissettirmeli: yavaş hazırlık, sert vuruş, vuruşta kısa duraksama (hit-stop), kamera sarsıntısı, düşmanı geri savurma.
- Hafif ve ağır saldırı, kombo, blok, yuvarlanma; hepsi stamina harcar.
- Büyüler mana harcar: ateş dalgası, kalkan büyüsü, kısa sıçrama.

## Çalışma kuralları
- Her seferinde tek bir özellik üzerinde çalış. Büyük işlerden önce plan çıkar ve onay bekle.
- Her değişiklikten sonra projeyi Godot MCP ile çalıştır ve hata çıktısını kontrol et; hata varsa düzelt.
- addons/ klasöründeki dosyaları değiştirme.
- `.godot/` klasörüne dokunma (otomatik üretilir).
- Bir özellik çalışınca kısa ve açıklayıcı bir mesajla git commit önerisinde bulun.
