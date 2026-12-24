# Ekstre doğrulama planı

Bu dalda yeni banka adları yalnızca tek sayfa, tek maskeli kart, metin katmanı ve TL toplamı içeren sınırlı tablo düzenini seçer. Banka logosu veya kart ürünü tek başına yeterli değildir. Üretim desteği iddiası için anonimleştirilmiş gerçek düzen ve cihaz testi gerekir.

| Sentetik başlık | Borç etiketi |
| --- | --- |
| Akbank Axess | Dönem Borcu |
| Türkiye İş Bankası Maximum | Hesap Özeti Borcu |
| Yapı Kredi World | Toplam Dönem Borcu |
| QNB Finansbank | Ekstre Borcu |

1. Flutter testlerinde pick ve unlock kanal yanıtlarını taklit et. Aynı kart, banka ve kesim tarihi için tekrar kaydı engelle. Ödeme, iade, önceki borç, faiz, taksit ve dönem toplamını kuruş cinsinden denetle.
2. iOS RunnerTests ile oluşturulan PDF'leri oku. Garanti sütun, döviz, bonus, devir ve uyumsuz toplam testlerini koru. Yeni dört başlığın tablo satırlarına yönlendirildiğini doğrula.
3. Yayın öncesinde her banka için orijinal düzeni koruyan anonim bir örnekle Ana sayfa ve Bankalar üzerinden Ekstre yükle akışlarını dene. Kartı ve tüm satırları kaynakla karşılaştır. Şifreli örnekleri yalnız cihazda aç. İptal ve hatada kayıt oluşmadığını, tekrar seçimde mükerrer kaydı ve eski kartla yanlış eşleşmeyi engellediğini doğrula.
4. Bir kuruş farkta yalnız önizleme bekle. Eksik sayfa, çelişen başlık, yabancı para, ek kolon, okunamayan tarih, görsel tarama ve tanınmayan satırda uyarı bekle. Yeni düzenleri banka bazında ayrı anonim testle ekle.
