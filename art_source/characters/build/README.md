# Karakterleri yeniden üretmek

Bu betikler Blender 5.3'ü Python modülü olarak kullanır (`pip install bpy numpy pillow`) ve
[MPFB 2](https://github.com/makehumancommunity/mpfb2) eklentisini ister
(`~/.config/blender/5.3/extensions/user_default/mpfb`). Eklenti yalnızca araç olarak kullanılır, oyuna girmez.

```
python3 hero_shape.py hero_shape.blend         # vücut ve kıyafet
python3 hero_finish.py hero_shape.blend cikti  # yüz, saç, dokular, kemikler, hero.glb
python3 bandit_shape.py bandit_shape.blend
python3 bandit_finish.py bandit_shape.blend cikti
python3 weapons.py cikti                       # iki kılıç
```

Çıkan `.glb` ve doku dosyaları `assets/` altındaki klasörlerine kopyalanır.

- `common.py` insan vücudu ve ışık, `garments.py` kıyafet araçları, `paint.py` malzemeler ve doku pişirme, `finish.py` yüz, saç, kemik ve dışa aktarma.
- Kılıçların tutma yeri başlangıç noktasıdır, ağzı +Y yönündedir. Ağzın başladığı ve bittiği yer
  (`0.22-1.82` ve `0.16-1.06` metre) sahnelerdeki `Hitbox` ölçüleriyle aynı kalmalıdır.

Gözler için MakeHuman deposundaki `makehuman/data/eyes` klasörü gerekir; yeri `MAKEHUMAN_EYES` ortam değişkeniyle verilir.
