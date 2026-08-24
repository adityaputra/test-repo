# Kotak Dunia v0.2

Prototype sandbox blok 3D yang tenang dan ramah anak, dibuat dengan Godot 4.7.2.

## Yang sudah bekerja

- Dunia deterministik berbasis chunk yang berkembang saat pemain menjelajah.
- Chunk jauh dibongkar dari memori agar tetap ringan di Android.
- Auto-respawn saat jatuh dan tombol kembali ke tempat aman.
- Menu utama, lanjutkan, pause, simpan, dan kembali ke menu.
- Autosave tiap 30 detik serta save saat aplikasi masuk background.
- Perubahan blok, posisi, pilihan blok, dan progres misi tersimpan offline.
- Empat misi singkat yang opsional dan bisa dilewati.
- Creative mode tanpa iklan, login, chat, monster, timer, atau reward loop.

## Kontrol

- Joystick kiri: bergerak.
- Geser area kanan: melihat sekitar.
- Tombol LOMPAT, BONGKAR, dan PASANG.
- Tombol angka: memilih jenis blok.
- Tombol menu di kanan atas: pause, save, atau pulang ke tempat aman.

APK ARM64 dibangun otomatis oleh GitHub Actions dan tersedia sebagai artifact `KotakDunia-Android-v0.2`.
