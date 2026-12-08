# FinBiz

Aplikasi Flutter untuk mengelola keuangan bisnis dalam mode lokal.

## Menjalankan aplikasi

```powershell
flutter pub get
flutter run -d chrome
```

Data keuangan dan akun mock disimpan lokal pada perangkat. Tidak diperlukan Laravel, PHP, Composer, MySQL, atau backend.

Autentikasi lokal menyediakan daftar, masuk, ingat saya, keluar, dan reset kata sandi simulasi. Permintaan reset tidak mengirim email; gunakan tombol tautan simulasi yang ditampilkan aplikasi untuk menyelesaikan alur. `AuthService` tersedia melalui `authServiceProvider` sebagai batas integrasi autentikasi berikutnya.

## Fitur usaha adaptif

- Atur kategori dan subkategori usaha, kategori khusus, dan profil bisnis melalui menu utama **Kategori UMKM**. Template kategori menambah kategori yang belum tersedia tanpa menghapus kategori atau transaksi yang sudah ada.
- Navigasi utama responsif menampilkan Dashboard, Transaksi, Kategori UMKM, Produk & Stok, Laporan, dan Pengaturan. Layar lebar menggunakan navigation rail; ponsel menggunakan bottom navigation.
- Aktifkan manajemen stok untuk mencatat produk, bahan baku, resep, stok awal, pembelian, penjualan, retur, penyesuaian, pendapatan jasa, biaya, dan produksi.
- Pembelian persediaan memperbarui biaya rata-rata tertimbang; HPP diakui saat penjualan. Produksi memindahkan nilai bahan resep ke produk jadi. Selisih nilai retur pembelian terhadap nilai buku dicatat sebagai koreksi laba nonkas. Biaya overhead produksi belum termasuk dalam HPP produksi.
- Penyesuaian stok keluar dicatat sebagai biaya nonkas, sehingga memengaruhi laba tetapi tidak mengurangi saldo kas.
- Laporan mendukung periode harian, mingguan, bulanan, tahunan, dan rentang tanggal; tersedia ekspor CSV yang dapat dibuka di Excel serta PDF.
- Akun prototype yang sudah terdaftar dengan email `siqqidaye@gmail.com` dapat masuk menggunakan email atau username `siqqid`. Aplikasi tidak membuat akun prototype baru dan tidak mengubah kata sandinya. Setelah autentikasi akun tersebut berhasil, FinBiz memilih namespace `TEST_FINBIZ` khusus untuk ID akun dan menyimpan profil usaha simulasi Rumah Makan Minang Test secara terpisah.
- Mode simulasi juga dapat diaktifkan dari **Pengaturan → Data simulasi TEST_FINBIZ**. FinBiz menyimpan snapshot data keuangan utama sebelum beralih, memberi tag `TEST_FINBIZ`, dan mempertahankan data simulasi saat kembali ke mode utama. Data simulasi permanen per akun pada perangkat; belum disinkronkan ke backend/cloud.

Data dan operasi keuangan tetap lokal; autentikasi, pemulihan kata sandi, serta pengiriman email belum terhubung ke backend. Penyimpanan mode utama saat ini masih global pada perangkat, belum terpisah per akun. `FinanceRepository` dan `AuthService` memisahkan UI dari penyimpanan lokal untuk memudahkan integrasi layanan berikutnya.
