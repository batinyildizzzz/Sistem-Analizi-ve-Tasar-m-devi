PRAGMA foreign_keys = ON;
CREATE TABLE oyuncu (
  oyuncu_id INTEGER PRIMARY KEY,
  ad_soyad VARCHAR(60) NOT NULL,
  dogum_tarihi DATE NOT NULL,
  mevki CHAR(2) NOT NULL CHECK (mevki IN ('KL','DF','OS','FV')),
  forma_no INTEGER NOT NULL UNIQUE CHECK (forma_no BETWEEN 1 AND 99),
  telefon VARCHAR(15),
  aktif INTEGER NOT NULL DEFAULT 1 CHECK (aktif IN (0,1))
);
CREATE TABLE antrenman (
  antrenman_id INTEGER PRIMARY KEY,
  tarih DATE NOT NULL,
  saat CHAR(5) NOT NULL,
  saha VARCHAR(40) NOT NULL,
  antrenman_turu VARCHAR(20) NOT NULL CHECK (antrenman_turu IN ('KONDISYON','TAKTIK','TEKNIK')),
  UNIQUE (tarih, saat, saha)
);
CREATE TABLE katilim (
  antrenman_id INTEGER NOT NULL REFERENCES antrenman(antrenman_id),
  oyuncu_id INTEGER NOT NULL REFERENCES oyuncu(oyuncu_id),
  katilim_durumu VARCHAR(10) NOT NULL CHECK (katilim_durumu IN ('KATILDI','GEC','MAZERETLI','MAZERETSIZ')),
  aciklama VARCHAR(100),
  PRIMARY KEY (antrenman_id, oyuncu_id)
);
CREATE TABLE saglik_kaydi (
  saglik_id INTEGER PRIMARY KEY,
  oyuncu_id INTEGER NOT NULL REFERENCES oyuncu(oyuncu_id),
  baslangic_tarihi DATE NOT NULL,
  bitis_tarihi DATE,
  tani_notu VARCHAR(100) NOT NULL,
  oynayamaz INTEGER NOT NULL CHECK (oynayamaz IN (0,1)),
  CHECK (bitis_tarihi IS NULL OR bitis_tarihi >= baslangic_tarihi)
);
CREATE TABLE mac (
  mac_id INTEGER PRIMARY KEY,
  mac_tarihi DATE NOT NULL,
  rakip VARCHAR(60) NOT NULL,
  mac_yeri VARCHAR(10) NOT NULL CHECK (mac_yeri IN ('IC SAHA','DEPLASMAN')),
  mac_turu VARCHAR(10) NOT NULL CHECK (mac_turu IN ('LIG','KUPA','HAZIRLIK')),
  kadro_durumu VARCHAR(10) NOT NULL DEFAULT 'TASLAK' CHECK (kadro_durumu IN ('TASLAK','ONAYDA','ONAYLANDI','REDDEDILDI')),
  onay_tarihi DATE,
  red_nedeni VARCHAR(100)
);
CREATE TABLE kadro (
  mac_id INTEGER NOT NULL REFERENCES mac(mac_id),
  oyuncu_id INTEGER NOT NULL REFERENCES oyuncu(oyuncu_id),
  kadro_rolu VARCHAR(5) NOT NULL CHECK (kadro_rolu IN ('ILK11','YEDEK')),
  PRIMARY KEY (mac_id, oyuncu_id)
);

-- Uygunluk: maçtan önceki 14 günün yoklaması ve maç günündeki sağlık engeli
CREATE VIEW v_uygunluk AS
SELECT m.mac_id, o.oyuncu_id,
  EXISTS(SELECT 1 FROM saglik_kaydi s WHERE s.oyuncu_id=o.oyuncu_id AND s.oynayamaz=1
     AND s.baslangic_tarihi<=m.mac_tarihi AND (s.bitis_tarihi IS NULL OR s.bitis_tarihi>=m.mac_tarihi)) AS saglik_engeli,
  (SELECT COUNT(*) FROM katilim k JOIN antrenman a USING(antrenman_id) WHERE k.oyuncu_id=o.oyuncu_id
     AND k.katilim_durumu='MAZERETSIZ' AND a.tarih>=date(m.mac_tarihi,'-14 day') AND a.tarih<m.mac_tarihi) AS mazeretsiz,
  COALESCE((SELECT ROUND(100.0*SUM(k.katilim_durumu IN ('KATILDI','GEC'))/COUNT(*),1) FROM katilim k JOIN antrenman a USING(antrenman_id)
     WHERE k.oyuncu_id=o.oyuncu_id AND a.tarih>=date(m.mac_tarihi,'-14 day') AND a.tarih<m.mac_tarihi),100.0) AS katilim_orani
FROM mac m CROSS JOIN oyuncu o WHERE o.aktif=1;

CREATE TRIGGER trg_kadro_ekle BEFORE INSERT ON kadro BEGIN
  SELECT RAISE(ABORT,'Kadro kilitli') WHERE (SELECT kadro_durumu FROM mac WHERE mac_id=NEW.mac_id) IN ('ONAYDA','ONAYLANDI');
  SELECT RAISE(ABORT,'Oyuncu aktif degil') WHERE (SELECT aktif FROM oyuncu WHERE oyuncu_id=NEW.oyuncu_id)=0;
  SELECT RAISE(ABORT,'Saglik engeli var') WHERE (SELECT saglik_engeli FROM v_uygunluk WHERE mac_id=NEW.mac_id AND oyuncu_id=NEW.oyuncu_id)=1;
  SELECT RAISE(ABORT,'2 veya daha fazla mazeretsiz devamsizlik') WHERE (SELECT mazeretsiz FROM v_uygunluk WHERE mac_id=NEW.mac_id AND oyuncu_id=NEW.oyuncu_id)>=2;
  SELECT RAISE(ABORT,'Katilim %70 altinda: yalnizca YEDEK') WHERE NEW.kadro_rolu='ILK11' AND (SELECT katilim_orani FROM v_uygunluk WHERE mac_id=NEW.mac_id AND oyuncu_id=NEW.oyuncu_id)<70;
  SELECT RAISE(ABORT,'Kadro dolu (18)') WHERE (SELECT COUNT(*) FROM kadro WHERE mac_id=NEW.mac_id)>=18;
  SELECT RAISE(ABORT,'Ilk 11 dolu') WHERE NEW.kadro_rolu='ILK11' AND (SELECT COUNT(*) FROM kadro WHERE mac_id=NEW.mac_id AND kadro_rolu='ILK11')>=11;
END;
CREATE TRIGGER trg_kadro_guncelle BEFORE UPDATE ON kadro BEGIN
  SELECT RAISE(ABORT,'Guncelleme yok: oyuncuyu cikarip yeniden ekleyin');
END;
CREATE TRIGGER trg_kadro_sil BEFORE DELETE ON kadro BEGIN
  SELECT RAISE(ABORT,'Kadro kilitli') WHERE (SELECT kadro_durumu FROM mac WHERE mac_id=OLD.mac_id) IN ('ONAYDA','ONAYLANDI');
END;
CREATE TRIGGER trg_onaya_gonder BEFORE UPDATE OF kadro_durumu ON mac WHEN NEW.kadro_durumu='ONAYDA' BEGIN
  SELECT RAISE(ABORT,'Ilk 11 tam 11 oyuncu olmali') WHERE (SELECT COUNT(*) FROM kadro WHERE mac_id=NEW.mac_id AND kadro_rolu='ILK11')<>11;
  SELECT RAISE(ABORT,'Ilk 11 icinde kaleci yok') WHERE NOT EXISTS(SELECT 1 FROM kadro k JOIN oyuncu o USING(oyuncu_id) WHERE k.mac_id=NEW.mac_id AND k.kadro_rolu='ILK11' AND o.mevki='KL');
  SELECT RAISE(ABORT,'Uygun olmayan oyuncu var') WHERE EXISTS(SELECT 1 FROM kadro k JOIN v_uygunluk u USING(mac_id,oyuncu_id)
     WHERE k.mac_id=NEW.mac_id AND (u.saglik_engeli=1 OR u.mazeretsiz>=2 OR (k.kadro_rolu='ILK11' AND u.katilim_orani<70)));
END;
CREATE TRIGGER trg_karar BEFORE UPDATE OF kadro_durumu ON mac WHEN NEW.kadro_durumu IN ('ONAYLANDI','REDDEDILDI') BEGIN
  SELECT RAISE(ABORT,'Yalnizca onaydaki kadro karara baglanir') WHERE OLD.kadro_durumu<>'ONAYDA';
  SELECT RAISE(ABORT,'Red nedeni zorunlu') WHERE NEW.kadro_durumu='REDDEDILDI' AND COALESCE(NEW.red_nedeni,'')='';
END;
