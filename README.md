# FinBiz

Aplikasi Flutter untuk mengelola keuangan dan operasional usaha. Aplikasi bisa
berjalan lokal untuk demo, atau memakai Supabase untuk login, profil usaha, dan
sinkronisasi stok.

## Menjalankan aplikasi

```powershell
flutter pub get
flutter run -d chrome
```

Jika konfigurasi Supabase kosong, aplikasi berjalan dalam mode lokal.

## Mengaktifkan Supabase

1. Buat project Supabase, lalu jalankan [supabase/schema.sql](./supabase/schema.sql)
   melalui **SQL Editor**. Skrip membuat tabel profil dan inventaris, trigger
   provisioning pengguna, serta kebijakan Row Level Security (RLS).
2. Isi `SUPABASE_URL` dan `SUPABASE_PUBLISHABLE_KEY` di
   [assets/config/app_config.json](./assets/config/app_config.json), atau jalankan
   Flutter dengan `--dart-define=SUPABASE_URL=...` dan
   `--dart-define=SUPABASE_PUBLISHABLE_KEY=...`.
3. Gunakan hanya publishable/anon key pada aplikasi. Jangan pernah menaruh
   `service_role` key di aplikasi Flutter.
4. Jalankan `flutter pub get`, lalu `flutter run -d chrome`.

Untuk reset kata sandi di web, tambahkan alamat yang dikonfigurasi pada
`SUPABASE_AUTH_REDIRECT_URL` ke **Redirect URLs** Supabase. Jika kosong, FinBiz
mengarahkan email reset ke halaman `/reset-password` pada origin aplikasi.

Supabase Auth menangani daftar, login, reset kata sandi, dan sesi. Jika verifikasi
email diaktifkan di Supabase, pengguna harus memverifikasi email sebelum dapat
masuk. Jika skema profil/stok sudah pernah dipasang, jalankan ulang skrip SQL
tersebut untuk menambahkan tabel sinkronisasi keuangan yang baru.

Profil usaha disimpan pada `finbiz_profiles`; daftar produk dan riwayat stok
disimpan sebagai snapshot JSON per pengguna pada `finbiz_inventory`. Kategori,
transaksi, utang/piutang, anggaran, tabungan, dan notifikasi disinkronkan sebagai
snapshot JSON pada `finbiz_finance`. RLS membatasi akses ke data milik pengguna yang sedang masuk.
Perubahan yang gagal tersinkron tetap disimpan lokal dan dicoba lagi saat data
dimuat ulang atau pengguna masuk kembali. Akun lokal yang sudah ada tidak
otomatis dipindahkan ke Supabase; buat akun Supabase untuk mengaktifkan mode cloud.

## Fitur usaha adaptif

- Atur kategori dan subkategori usaha, kategori khusus, dan profil bisnis melalui menu utama **Kategori UMKM**. Template kategori menambah kategori yang belum tersedia tanpa menghapus kategori atau transaksi yang sudah ada.
- Navigasi utama responsif menampilkan Dashboard, Transaksi, Kategori UMKM, Produk & Stok, Laporan, dan Pengaturan. Layar lebar menggunakan navigation rail; ponsel menggunakan bottom navigation.
- Aktifkan manajemen stok untuk mencatat produk, bahan baku, resep, stok awal, pembelian, penjualan, retur, penyesuaian, pendapatan jasa, biaya, dan produksi.
- Pembelian persediaan memperbarui biaya rata-rata tertimbang; HPP diakui saat penjualan. Produksi memindahkan nilai bahan resep ke produk jadi. Selisih nilai retur pembelian terhadap nilai buku dicatat sebagai koreksi laba nonkas. Biaya overhead produksi belum termasuk dalam HPP produksi.
- Penyesuaian stok keluar dicatat sebagai biaya nonkas, sehingga memengaruhi laba tetapi tidak mengurangi saldo kas.
- Laporan mendukung periode harian, mingguan, bulanan, tahunan, dan rentang tanggal; tersedia ekspor CSV yang dapat dibuka di Excel serta PDF.
- Mode simulasi `TEST_FINBIZ` tersedia pada mode lokal dan dinonaktifkan saat Supabase aktif.

## Impor data Excel

Buka **Pengaturan → Impor data Excel**, unduh template `.xlsx`, lalu isi sheet
yang diperlukan tanpa mengubah nama sheet atau header. Template mencakup profil
usaha, kategori, produk, resep, aktivitas usaha, transaksi manual, utang/piutang,
target dan setoran tabungan, serta anggaran. Setelah memilih file, periksa
preview dan pesan validasi sebelum menekan **Impor data valid**. Baris dengan
isi yang sudah pernah diimpor dilewati; histori impor tersimpan bersama data
keuangan FinBiz. Masukkan angka sebagai nilai numerik Excel, tanggal sebagai
`YYYY-MM-DD`, dan nilai boolean sebagai `TRUE` atau `FALSE`.

Saat menggunakan Supabase, jalankan ulang
[supabase/schema.sql](./supabase/schema.sql) melalui SQL Editor agar fungsi
`import_finbiz_workspace` tersedia dan cache skema PostgREST dimuat ulang.
Fungsi tersebut menyimpan profil, inventaris, dan data keuangan sebagai satu
transaksi cloud. Jangan menaruh kunci `service_role` di aplikasi.

Laravel backend pada folder `backend/` adalah jalur integrasi terpisah dan tidak
diperlukan untuk koneksi Supabase Flutter.
