"""
Agregasi olist_geolocation_dataset.csv (61,3 MB) menjadi satu baris per zip code prefix.
Cara pakai (di komputer kamu, butuh Python + pandas):
    pip install pandas
    python agregasi_geolocation.py olist_geolocation_dataset.csv
Output:
    olist_geolocation_agg.csv   -> UPLOAD file ini ke Claude (ukuran jauh lebih kecil)
    geolocation_profil.txt      -> UPLOAD juga (statistik audit file asli)
"""
import sys
import pandas as pd

src = sys.argv[1] if len(sys.argv) > 1 else "olist_geolocation_dataset.csv"
# dtype=str agar zip prefix '01046' tidak berubah menjadi 1046 (nol di depan hilang)
df = pd.read_csv(src, dtype={"geolocation_zip_code_prefix": str,
                             "geolocation_city": str, "geolocation_state": str},
                 encoding="utf-8-sig")
df["geolocation_lat"] = pd.to_numeric(df["geolocation_lat"])
df["geolocation_lng"] = pd.to_numeric(df["geolocation_lng"])

z = "geolocation_zip_code_prefix"
mode = lambda s: s.mode().iat[0]
agg = (df.groupby(z)
         .agg(lat=("geolocation_lat", "mean"),
              lng=("geolocation_lng", "mean"),
              kota=("geolocation_city", mode),
              negara_bagian=("geolocation_state", mode),
              jumlah_titik=("geolocation_lat", "size"),
              jumlah_variasi_kota=("geolocation_city", "nunique"),
              jumlah_variasi_state=("geolocation_state", "nunique"))
         .reset_index())
agg.to_csv("olist_geolocation_agg.csv", index=False)

with open("geolocation_profil.txt", "w", encoding="utf-8") as f:
    f.write(f"baris={len(df)}\nkolom={list(df.columns)}\n")
    f.write(f"null per kolom:\n{df.isna().sum().to_string()}\n")
    f.write(f"baris duplikat penuh={df.duplicated().sum()}\n")
    f.write(f"zip prefix unik={df[z].nunique()}\n")
    f.write(f"panjang zip={df[z].str.len().value_counts().to_dict()}\n")
    f.write(f"zip dengan >1 variasi kota={(agg.jumlah_variasi_kota > 1).sum()}\n")
    f.write(f"zip dengan >1 state={(agg.jumlah_variasi_state > 1).sum()}\n")
    f.write(f"lat di luar [-34,6]={((df.geolocation_lat < -34) | (df.geolocation_lat > 6)).sum()}\n")
    f.write(f"lng di luar [-74,-34]={((df.geolocation_lng < -74) | (df.geolocation_lng > -34)).sum()}\n")
print("Selesai:", len(agg), "baris di olist_geolocation_agg.csv")
