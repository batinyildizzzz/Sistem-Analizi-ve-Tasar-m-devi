-- S1 (R-01): Maç uygunluk raporu (JOIN)
SELECT o.forma_no, o.ad_soyad, o.mevki, u.katilim_orani, u.mazeretsiz,
  CASE WHEN u.saglik_engeli=1 THEN 'UYGUN DEGIL (saglik)'
       WHEN u.mazeretsiz>=2 THEN 'UYGUN DEGIL (devamsizlik)'
       WHEN u.katilim_orani<70 THEN 'YALNIZ YEDEK' ELSE 'UYGUN' END AS sonuc
FROM v_uygunluk u JOIN oyuncu o USING(oyuncu_id)
WHERE u.mac_id=1 ORDER BY sonuc DESC, o.forma_no;
-- S2 (R-02): Oyuncu katılım özeti (JOIN + GROUP BY)
SELECT o.ad_soyad, COUNT(*) AS antrenman, SUM(k.katilim_durumu IN ('KATILDI','GEC')) AS katildi,
  SUM(k.katilim_durumu='MAZERETSIZ') AS mazeretsiz,
  ROUND(100.0*SUM(k.katilim_durumu IN ('KATILDI','GEC'))/COUNT(*),1) AS oran
FROM katilim k JOIN oyuncu o USING(oyuncu_id)
GROUP BY o.oyuncu_id, o.ad_soyad ORDER BY oran, o.ad_soyad LIMIT 6;
-- S3: Onaylı maç kadrosu (JOIN)
SELECT m.rakip, m.mac_tarihi, k.kadro_rolu, o.forma_no, o.ad_soyad
FROM kadro k JOIN mac m USING(mac_id) JOIN oyuncu o USING(oyuncu_id)
WHERE m.mac_id=1 AND m.kadro_durumu='ONAYLANDI' ORDER BY k.kadro_rolu, o.forma_no;
